<#
  Chamado por "Atualizar todos os projetos". Mantem os atalhos independentes
  do agendamento. Nao cria nem reativa tarefas, mesmo na volta das aulas.
#>
$ErrorActionPreference = 'Continue'
$repo = Split-Path -Parent $PSScriptRoot
$ps1Abrir = Join-Path $repo "automacao\abrir_painel.ps1"

# Pausa reversivel. Somente os quatro nomes antigos, na raiz do Agendador,
# com a acao deste projeto. O repo tambem pode ser uma junction de C: para D:.
function Suspend-MentorUnivespTasks {
    $nomes = @('Univesp - guia diario', 'Univesp - guia alerta',
               'Univesp - vigia', 'Univesp - revisao semanal')
    $pasta = Get-Item -LiteralPath $repo -ErrorAction Stop
    $rotinas = @($repo, $pasta.Target) | ForEach-Object {
        if ($_) { Join-Path $_ 'automacao\rodar_diario.ps1' }
    }
    $pausadas = 0
    $pendentes = 0
    $tarefas = Get-ScheduledTask -TaskPath '\' -TaskName 'Univesp -*' -ErrorAction Stop
    foreach ($tarefa in $tarefas) {
        if ($nomes -notcontains $tarefa.TaskName) { continue }
        try {
            if (@($tarefa.Actions).Count -ne 1 -or
                $tarefa.Actions[0].Arguments -notmatch '(?i)(?:^|\s)-File\s+"([^"]+)"(?:\s|$)' -or
                $rotinas -notcontains $Matches[1]) {
                throw 'acao diferente da esperada, mantida sem alteracao'
            }
            if ($tarefa.State -ne 'Disabled') {
                Disable-ScheduledTask -TaskPath '\' -TaskName $tarefa.TaskName -ErrorAction Stop | Out-Null
                $atual = Get-ScheduledTask -TaskPath '\' -TaskName $tarefa.TaskName -ErrorAction Stop
                if ($atual.State -ne 'Disabled') { throw 'nao foi possivel confirmar a pausa' }
            }
            $pausadas++
        } catch {
            $pendentes++
            Write-Warning "[Mentor UNIVESP] $($tarefa.TaskName) - $($_.Exception.Message)"
        }
    }
    if ($pendentes) {
        Write-Warning "[Mentor UNIVESP] $pausadas desativadas, $pendentes sem confirmacao."
    } else {
        Write-Host "  [Mentor UNIVESP] Modo manual. $pausadas tarefas desativadas. Sem reativacao automatica." -ForegroundColor DarkGray
    }
}

try {
    Suspend-MentorUnivespTasks
} catch {
    Write-Warning "[Mentor UNIVESP] Nao consegui conferir o Agendador. $($_.Exception.Message)"
}

# 2. Atalho na Area de Trabalho
try {
    $desktops = @(
        [Environment]::GetFolderPath("Desktop"),
        "C:\Users\$env:USERNAME\Desktop",
        "C:\Users\$env:USERNAME\OneDrive\Desktop"
    ) | Select-Object -Unique | Where-Object { $_ -and (Test-Path $_) }

    $chromePaths = @(
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
        "$env:LocalAppData\Google\Chrome\Application\chrome.exe"
    )
    $chrome = $chromePaths | Where-Object { Test-Path $_ } | Select-Object -First 1

    $wsh = New-Object -ComObject WScript.Shell
    $criou = $false
    foreach ($d in $desktops) {
        $lnkPath = Join-Path $d "Mentor UNIVESP.lnk"
        if (-not (Test-Path -LiteralPath $lnkPath)) {
            $s = $wsh.CreateShortcut($lnkPath)
            $s.TargetPath = "powershell.exe"
            $s.Arguments = "-WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ps1Abrir`""
            $s.WorkingDirectory = $repo
            if ($chrome) { $s.IconLocation = "$chrome,0" }
            $s.Description = "Mentor UNIVESP - Painel Diario"
            $s.Save()
            $criou = $true
        }
    }
    if ($criou) {
        Write-Host "  [Mentor UNIVESP] Atalho do Chrome criado na Area de Trabalho." -ForegroundColor Green
    }
} catch {
    Write-Host "  [Mentor UNIVESP] Aviso ao verificar atalhos: $($_.Exception.Message)" -ForegroundColor Yellow
}

# 3. Atalho privado/ para o acervo no Google Drive
#
# O repositorio e publico (vitrine do LinkedIn). Coleta do AVA, gabarito e a
# prova diagnostica da formacao complementar ficam no Drive, que tem o mesmo
# caminho nas duas maquinas; so a letra da unidade pode mudar. A pasta
# privado/ esta no .gitignore.
try {
    $relPrivado = "Meu Drive\10_JOSEMAR_PESSOAL\02_PROJETOS_ATIVOS\02_TECNOLOGIA_E_IA\mentor-univesp-privado"
    $alvoPrivado = Get-PSDrive -PSProvider FileSystem |
        ForEach-Object { Join-Path $_.Root $relPrivado } |
        Where-Object { Test-Path -LiteralPath $_ } |
        Select-Object -First 1
    $linkPrivado = Join-Path $repo "privado"

    if (-not $alvoPrivado) {
        Write-Host "  [Mentor UNIVESP] Google Drive nao montado: privado/ nao foi criado." -ForegroundColor Yellow
    } elseif ((Get-Item -LiteralPath $linkPrivado -Force -ErrorAction SilentlyContinue).LinkType -eq 'Junction' -and
              (Get-Item -LiteralPath $linkPrivado -Force).Target -ne $alvoPrivado) {
        # A pasta do Drive mudou de lugar (renumeracao de 25/09/2026): refaz o atalho.
        # Apagar uma junction remove so o atalho, nunca o conteudo do Drive.
        [IO.Directory]::Delete($linkPrivado)
        New-Item -ItemType Junction -Path $linkPrivado -Target $alvoPrivado | Out-Null
        Write-Host "  [Mentor UNIVESP] privado/ refeito, apontando para $alvoPrivado" -ForegroundColor Green
    } elseif (-not (Test-Path -LiteralPath $linkPrivado)) {
        New-Item -ItemType Junction -Path $linkPrivado -Target $alvoPrivado | Out-Null
        Write-Host "  [Mentor UNIVESP] privado/ criado, apontando para $alvoPrivado" -ForegroundColor Green
    }
} catch {
    Write-Host "  [Mentor UNIVESP] Aviso ao criar privado/: $($_.Exception.Message)" -ForegroundColor Yellow
}
