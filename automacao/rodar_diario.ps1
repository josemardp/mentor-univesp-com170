<#
Uso manual. Os disparos antigos do Windows levam -Agendada e saem
antes de abrir arquivos, acessar o AVA ou enviar qualquer aviso.

  Sem modo: le o AVA e tenta mandar o resumo se o e-mail estiver configurado.
  -Modo alerta: verifica prazos novos proximos.
  -Modo vigia: verifica a idade do painel local.
  -Modo revisao: monta a revisao das semanas encerradas.
  -SemColeta: usa os dados locais para montar o painel.

Uma coleta por vez, garantida por trava de arquivo em tmp\log\rodada.lock.
Rodada que chega e encontra a trava tomada sai com 0 e diz isso no log: o AVA
so aguenta uma sessao de cada vez, e duas leituras juntas derrubam as duas.

#>
[CmdletBinding()]
param(
    [ValidateSet('diario', 'alerta', 'vigia', 'revisao')]
    [string]$Modo = 'diario',
    [switch]$SemColeta,
    [switch]$Agendada
)

if ($Agendada) {
    Write-Host '[Mentor UNIVESP] Disparo agendado ignorado. Modo manual.'
    exit 0
}

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$env:PYTHONUTF8 = '1'
# Sob conhost --headless o console nasce em cp850, e o UTF-8 do Python chega
# ao log como "├®". Sob o Windows Terminal nao acontecia, porque ele ja abre
# em UTF-8; e por isso que o defeito so apareceu depois da troca.
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
# Sem isto, falta de SMTP derruba a rodada inteira e o painel nao e gerado. O
# painel local vale por si: o e-mail e um canal, nao o produto.
$env:EMAIL_OPCIONAL = '1'

$logDir = Join-Path $repo 'tmp\log'
if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
$log = Join-Path $logDir 'rodar_diario.log'

# Gravacao crua no log, com posse exclusiva do arquivo e repeticao enquanto ele
# estiver tomado. "Add-Content" foi o que estava aqui e nao serve: com duas
# rodadas ao mesmo tempo ele nao reclama e nao para, ele PERDE linha calado.
# Medido em 19/09/2026 nesta maquina: tres processos gravando 400 linhas cada
# deixaram 649 das 1200 no arquivo, sem um unico erro. Foi assim que a rodada
# 'alerta' daquele dia sumiu do log inteira, sem deixar nem o "comecou".
function EscreveBruto($linha) {
    for ($tentativa = 0; $tentativa -lt 50; $tentativa++) {
        try {
            $fs = [System.IO.File]::Open($log, 'Append', 'Write', 'None')
            try {
                $sw = New-Object System.IO.StreamWriter($fs, (New-Object System.Text.UTF8Encoding($false)))
                $sw.WriteLine($linha)
                $sw.Flush()
                $sw.Dispose()
            } finally { $fs.Dispose() }
            return
        } catch {
            Start-Sleep -Milliseconds 60
        }
    }
}

# Write-Host, e nao Write-Output: o que vai para o pipeline vira valor de
# retorno da funcao que chamou, e "Invoca" passaria a devolver um array em vez
# do codigo de saida. Foi o que fez a primeira rodada de teste acusar falha num
# render que tinha terminado com 0.
function Escreve($texto) {
    $linha = "[{0:yyyy-MM-dd HH:mm:ss}] {1}" -f (Get-Date), $texto
    EscreveBruto $linha
    Write-Host $linha
}

function Invoca($titulo, $argumentos) {
    Escreve "-> $titulo"
    # Python escreve aviso em stderr e isso nao e erro; com 'Stop' o 2>&1
    # derrubaria a funcao antes de ler o codigo de saida.
    $ErrorActionPreference = 'Continue'
    # A saida vai para o log linha a linha, conforme sai. Antes ela era juntada
    # numa variavel e so gravada depois que o python voltava, entao rodada
    # morta no meio (o Agendador mata no limite de tempo) nao deixava rastro
    # nenhum: em 19/09/2026 o log ficou com um "-> gerar_guia" que nunca
    # fechou, e o que a coleta tinha lido em 40 minutos se perdeu junto.
    # "-u" no python porque senao o proprio python segura a saida no buffer e
    # a transmissao aqui nao adianta nada.
    & python -u @argumentos 2>&1 | ForEach-Object { EscreveBruto ("    " + $_) }
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    Escreve "<- $titulo terminou com codigo $codigo"
    return [int]$codigo
}

# Notificacao do Windows. Vale so em sessao interativa, que e o caso: a tarefa
# roda como o usuario logado, com a janela oculta. Balloon do NotifyIcon em vez
# de modulo externo, para nao criar dependencia de instalacao.
function Avisa($titulo, $texto) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $icone = New-Object System.Windows.Forms.NotifyIcon
        $icone.Icon = [System.Drawing.SystemIcons]::Information
        $icone.BalloonTipTitle = $titulo
        $icone.BalloonTipText = $texto
        $icone.Visible = $true
        $icone.ShowBalloonTip(20000)
        Start-Sleep -Seconds 12
        $icone.Dispose()
        Escreve "Notificacao mostrada: $titulo"
    } catch {
        Escreve "Nao consegui notificar na tela: $($_.Exception.Message)"
    }
}

# O que vence hoje ou amanha, lido do painel recem-gerado. O painel e a fonte:
# repetir aqui a regra de urgencia seria uma segunda versao dela para divergir
# da primeira.
function ResumoUrgente {
    $py = @'
import json, sys
from datetime import datetime, timedelta, timezone
from pathlib import Path
BR = timezone(timedelta(hours=-3))
p = Path(sys.argv[1]) / "docs" / "data.json"
if not p.exists():
    sys.exit(0)
d = json.loads(p.read_text(encoding="utf-8"))
hoje = datetime.now(BR).date()
urgentes = []
for a in d.get("acoes") or []:
    if a.get("urgencia") in ("hoje", "amanha"):
        urgentes.append("{}: {}".format(a.get("curso", "?"), (a.get("o_que") or "")[:70]))
if urgentes:
    print("\n".join(urgentes[:5]))
'@
    $arquivo = Join-Path $env:TEMP 'univesp_urgente.py'
    Set-Content -Path $arquivo -Value $py -Encoding UTF8
    $texto = & python $arquivo $repo 2>&1
    Remove-Item $arquivo -Force -ErrorAction SilentlyContinue
    if ($LASTEXITCODE -ne 0) { return $null }
    return ($texto -join "`n").Trim()
}

# Leituras simultaneas podem invalidar a sessao uma da outra.
# A trava de arquivo vale nesta maquina e o Windows a solta ao sair.
$travaCaminho = Join-Path $logDir 'rodada.lock'
$trava = $null
function PegaTrava {
    try {
        $script:trava = [System.IO.File]::Open($travaCaminho, 'OpenOrCreate', 'ReadWrite', 'None')
        return $true
    } catch {
        return $false
    }
}

Push-Location $repo
try {
    Escreve "=== rodada '$Modo' comecou ==="

    if ($Modo -eq 'vigia') {
        # O vigia e a unica coisa que pega a rodada que NAO aconteceu, por isso
        # fica fora dela: se morasse dentro do diario, sumiria junto com ele.
        # Exit 0 e painel em dia, e o vigia nao fala nada; vigia que fala todo
        # dia deixa de ser lido.
        #
        # Coleta em andamento e o unico caso em que painel velho nao e defeito:
        # o retrato novo ainda esta sendo escrito. Gritar aqui seria alarme
        # falso, e alarme falso e como se mata um vigia.
        if (-not (PegaTrava)) {
            Escreve '=== vigia: tem coleta rodando agora, nao e painel congelado ==='
            exit 0
        }
        $codigo = Invoca 'vigia' @('automacao/vigia.py')
        if ($codigo -ne 0) {
            Invoca 'vigia --avisar' @('automacao/vigia.py', '--avisar') | Out-Null
            Avisa 'Univesp: confira a data do guia' 'Atualizacao automatica pausada. Confira os prazos no AVA.'
            Escreve '=== vigia: guia CONGELADO ==='
            exit 1
        }
        Escreve '=== vigia: guia em dia ==='
        exit 0
    }

    if ($Modo -eq 'revisao') {
        # A revisao precisa de uma coleta de hoje. Espera a leitura em curso.
        $pegou = $false
        for ($i = 0; $i -lt 40; $i++) {
            if (PegaTrava) { $pegou = $true; break }
            if ($i -eq 0) { Escreve 'revisao: outra rodada lendo o AVA; espero ela terminar' }
            Start-Sleep -Seconds 60
        }
        if (-not $pegou) {
            Escreve '=== revisao: trava nao soltou em 40 min; tente novamente mais tarde ==='
            exit 0
        }
        $resumoArq = Join-Path $logDir 'revisao_resumo.txt'
        # 23/09/2026: erro antes da escrita do resumo (retrato velho/login)
        # deixava a notificação da semana passada parecer resultado novo.
        Remove-Item -LiteralPath $resumoArq -ErrorAction SilentlyContinue
        $codigo = Invoca 'revisao_semanal' @('automacao/revisao_semanal.py')
        if ($codigo -eq 4) {
            Escreve '=== revisao: atualize o guia de hoje antes de revisar ==='
            exit 4
        }
        $resumo = if (Test-Path $resumoArq) { (Get-Content $resumoArq -Raw -Encoding UTF8) } else { '' }
        if ($resumo -and $resumo.Trim()) {
            Avisa 'Univesp: revisao da semana' $resumo.Trim()
        }
        if ($codigo -ne 0) {
            Avisa 'Univesp: revisao semanal com problema' 'Veja tmp\log\rodar_diario.log.'
            Escreve "=== revisao terminou com codigo $codigo ==="
            exit 1
        }
        Escreve '=== revisao terminou ==='
        exit 0
    }

    if (-not (PegaTrava)) {
        # Sair com 0 de proposito: nao aconteceu falha nenhuma, a leitura ja
        # esta sendo feita pela outra rodada. Exit 1 aqui encheria o historico
        # do Agendador de erro que nao e erro.
        Escreve '=== ja tem outra rodada coletando; saio sem ler o AVA ==='
        exit 0
    }

    # Rodada atrasada que cai em cima de outra nao precisa reler o AVA: o
    # retrato acabou de ser feito. O limite vai para 1,5h e quem responde e o
    # proprio vigia, que ja sabe medir idade de painel; escrever a conta de
    # novo aqui seria criar uma segunda versao dela para divergir da primeira.
    # Exit 0 do vigia = painel mais novo que o limite.
    if ($Modo -eq 'alerta' -and -not $SemColeta) {
        $env:LIMITE_HORAS = '1.5'
        $recente = (Invoca 'vigia (painel ja esta fresco?)' @('automacao/vigia.py')) -eq 0
        Remove-Item Env:\LIMITE_HORAS -ErrorAction SilentlyContinue
        if ($recente) {
            Escreve '=== painel lido ha menos de 1,5h; alerta nao rele o AVA ==='
            exit 0
        }
    }

    $falhou = $null
    if (-not $SemColeta) {
        $codigo = Invoca 'gerar_guia' @('automacao/gerar_guia.py')
        if ($codigo -in 2, 3) {
            $motivo = if ($codigo -eq 3) { 'Sessao do AVA expirada' } else { 'Leitura parcial ou incompleta' }
            Escreve "=== $motivo. Confira a data e os avisos no painel. ==="
            Avisa "Univesp: $motivo" 'Confira os prazos diretamente no AVA.'
            exit $codigo
        }
        if ($codigo -ne 0) { $falhou = 'gerar_guia' }
    } else {
        if ((Invoca 'render' @('automacao/gerar_guia.py', '--render-only')) -ne 0) { $falhou = 'render' }
    }

    if ($falhou) {
        # Rodada que morre calada e o defeito que o vigia existe para pegar.
        # Aqui da para avisar na hora, sem esperar o vigia do dia seguinte.
        $env:PASSO_FALHOU = $falhou
        Invoca 'aviso de falha' @('automacao/enviar_email.py', '--falha') | Out-Null
        Avisa 'Univesp: o robo nao terminou' "Falhou em $falhou. Veja tmp\log\rodar_diario.log."
        Escreve "=== rodada terminou COM FALHA em $falhou ==="
        exit 1
    }

    $argsEmail = @('automacao/enviar_email.py')
    if ($Modo -eq 'alerta') { $argsEmail += '--alerta' }
    Invoca "e-mail ($Modo)" $argsEmail | Out-Null

    $urgente = ResumoUrgente
    if ($urgente) {
        Avisa 'Univesp: vence hoje ou amanha' $urgente
    } else {
        Escreve 'Nada para hoje ou amanha; nao notifico na tela.'
    }

    Escreve '=== rodada terminou ==='
    exit 0
} finally {
    if ($trava) { $trava.Dispose() }
    Pop-Location
}
