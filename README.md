# Mentor UNIVESP

Automação de processos educacionais e consolidação de rotina acadêmica via Playwright para ambientes virtuais de aprendizagem sem API pública.

> **Painel: só local.** As URLs antigas `esdraaline.github.io/mentor-univesp-com170/` e
> `josemardp.github.io/mentor-univesp-com170/` respondem 404 desde 11/09/2026 e não devem ser
> religadas: o painel traz dados reais do aluno e `docs/` é ignorado pelo git. Em cada máquina,
> gerar com `python automacao/gerar_guia.py` e abrir com
> `.\ferramentas\abrir-painel.ps1 univesp` (a partir de `C:\projetos\skills-pessoais`), em
> `http://127.0.0.1:8790/`. Estado atual e última coleta: [STATUS.md](STATUS.md).

---

## Visão Geral

O **Mentor UNIVESP** é um projeto de automação desenvolvido para apoiar a gestão do tempo e o acompanhamento de prazos de um estudante universitário em curso de graduação a distância.

Ambientes Virtuais de Aprendizagem (AVAs baseados em Moodle), sistemas acadêmicos satélites e e-mails institucionais costumam manter informações dispersas, sem alertas proativos consolidados e sem APIs públicas de integração. Este projeto utiliza **Playwright** para navegar de forma resiliente por esses sistemas, extrair dados operacionais (prazos, fóruns, avaliações, materiais), validar a integridade dessas leituras e gerar um **briefing diário unificado** na máquina local do estudante.

---

## O Problema que Resolve

- **Informação dispersa em múltiplos sistemas:** o estudante precisava navegar manualmente entre o Moodle (AVA), o Portal do Aluno e o webmail institucional (Outlook) para descobrir tarefas pendentes.
- **Ausência de APIs:** as plataformas institucionais não fornecem endpoints públicos ou documentados para consulta de tarefas e notas.
- **Risco de perda de prazos:** atividades com janelas curtas de submissão ou regras específicas (como revisão entre pares em fóruns) podiam passar despercebidas.
- **Complexidade de autenticação:** fluxo protegido por SSO federado corporativo (Microsoft/Office 365), com telas anti-robô e expiração de sessão.

---

## Arquitetura da Automação

O pipeline opera por meio de etapas bem definidas, garantindo isolamento de falhas e proteção estrita da privacidade:

```mermaid
flowchart TD
    A["Moodle / AVA / Portal Institucional / Webmail"] --> B["Autenticação SSO Federada (Microsoft / MSAL)"]
    B --> C["Motor de Automação de Navegador (Playwright)"]
    C --> D["Fontes Isoladas (Boletim, Calendário, Fóruns, Prazos)"]
    D --> E["Validação e Golden Tests (Fixtures Sanitizadas)"]
    E --> F["Sanitização de Dados e Políticas de Privacidade"]
    F --> G["Briefing Acadêmico Local (HTML / Notificação)"]
```

---

## Como a Automação Funciona

1. **Navegação com Playwright:** o motor acessa os sistemas web simulando a navegação do usuário autenticado. Ele trata explicitamente situações de transição, como carregamento assíncrono de componentes, avisos de tela cheia e sessões expiradas.
2. **Fontes Isoladas (*Fault Isolation*):** cada subsistema (boletim de notas, calendário de eventos, tópicos de fóruns, avisos gerais) é extraído por um módulo independente em `automacao/fontes/`. Se o portal de notas estiver temporariamente indisponível ou passar por manutenção, as outras fontes (fórum, prazos da semana) continuam funcionando normalmente. O sistema marca a fonte indisponível como `não confirmada` ou `falhou`, sem derrubar a execução e sem inventar dados.
3. **Resiliência e Recuperação:** retentativas defensivas para falhas transitórias de rede, sem insistir em requisições quando a sessão foi efetivamente encerrada pelo servidor.

---

## Privacidade e Proteção de Dados de Terceiros

A privacidade é uma restrição arquitetural essencial deste projeto:

- **Código versus Dados:** o repositório no GitHub armazena estritamente o código-fonte do motor e fixtures de teste sintéticas.
- **Bloqueio de Dados Reais no Git:** arquivos como `docs/data.json`, `docs/index.html` e `docs/estado.json` estão expressamente incluídos no `.gitignore`.
- **Proteção de Colegas e Docentes:** mensagens de fórum e interações com colegas contêm nomes e dados pessoais de terceiros. Nenhum desses dados é versionado, publicado ou enviado para servidores externos.
- **Credenciais Seguras:** credenciais de acesso nunca são gravadas em arquivos de código ou histórico.
- **Execução Local:** o briefing é gerado e consumido localmente na estação de trabalho do estudante.

---

## Demonstração Visual (Dados Sintéticos)

O painel abaixo foi gerado agora, na máquina, rodando o motor sobre a fixture
`testes/fixtures/snapshot_dourado_sanitizado.json` — a mesma que o *golden test* usa.
Para reproduzir esta imagem, veja "Rodar na sua máquina", logo abaixo.

![Painel diário gerado a partir da fixture sintética](docs/screenshots/briefing-academico.png)

O que a tela mostra, e que é o ponto do projeto:

- **Fila ordenada por urgência real**, não pela ordem do Moodle: duas coisas para amanhã,
  uma mais pra frente.
- **A dependência entre atividades aparece.** O quiz do Módulo 1 não tem prazo próprio,
  mas é ele que destrava o Módulo 4, que vence amanhã. Sem isso, o aluno deixa para
  depois a única tarefa que precisa ser feita primeiro.
- **Toda data traz a origem** (`prazo do calendário do AVA`, `prazo do aviso de ...`).
  Prazo sem fonte não entra: o guia diz que não sabe em vez de chutar.
- **A idade do retrato é declarada em cima.** Aqui a fixture é de julho, então o aviso
  avisa que o dado está velho — que é exatamente o comportamento correto.

*Todos os nomes na imagem são sintéticos e vêm da fixture: "REG100", "Atividade avaliativa
sanitizada", "M1 - Quiz sanitizado", "Equipe institucional". Nenhum dado real de curso,
de colega ou de aluno é usado para gerar esta imagem.*

---

## Qualidade e Testes Automatizados

O repositório conta com **14 suítes de testes automatizados**, responsáveis por garantir que as heurísticas de extração e os cálculos de prazo permaneçam íntegros mesmo após mudanças de layout nos sistemas de origem:

| Suíte | Foco da Validação |
|---|---|
| `test_golden.py` | *Golden test* comparando a extração ponta a ponta contra snapshot de referência sanitizado. |
| `test_isolamento_fontes.py` | Garante que a falha de uma fonte não compromete os dados das demais. |
| `test_prazos.py` | Valida heurísticas de parsing de datas, carências e fusos horários. |
| `test_revisao_entre_pares.py` | Regras complexas de workshops e avaliações mútuas de estudantes. |
| `test_quadro.py` | Montagem da grade semanal e quinzenal de tarefas. |
| `test_operacao.py` | Políticas de publicação local, integridade de logging e guardrails de segurança. |
| `test_apostila.py` | Apostila de prova: ficha ruim não quebra a apostila, texto da IA não vira HTML, PDF leva o gabarito e a tela esconde a resposta. |
| `test_revisao_semanal.py` | Revisão semanal: só semana encerrada entra, vídeo não é transcrito em triplicata, navegação do AVA não vira fonte, gabarito sai só do que o AVA mostrou, fonte com falha volta a ser tentada. |
| Outras 6 suítes | Login simulado, workshop enviado, portal, fórum e webmail institucional. |

---

## Como Executar Localmente

### Pré-requisitos
- Python 3.10 ou superior.
- Chromium do Playwright ou Chrome instalado. Se o executável do Chromium estiver ausente, o guia e a revisão usam o Chrome em um perfil temporário.

### Instalação
```bash
git clone https://github.com/josemardp/mentor-univesp-com170.git
cd mentor-univesp-com170
pip install -r automacao/requirements.txt
python -m playwright install chromium
```

### Executar os Testes
As suítes são scripts independentes: cada uma roda sozinha e devolve código 0 se passou.
Nenhuma toca o AVA real — `test_login.py` sobe um servidor HTTP local com usuário e senha
fictícios para testar o fluxo de autenticação.

```bash
# uma suíte
python testes/test_golden.py

# as catorze, com o placar no fim
for /f %f in ('dir /b testes\test_*.py') do @python testes\%f >nul 2>&1 && echo OK %f || echo FALHOU %f
```

No Git Bash ou Linux:

```bash
for t in testes/test_*.py; do python "$t" >/dev/null 2>&1 && echo "OK $t" || echo "FALHOU $t"; done
```

As **14 suítes passaram** em 02/01/2027 com Python 3.14 no Windows.

### Reproduzir a imagem da demonstração
O painel mostrado acima sai da fixture do *golden test*, sem tocar em nenhum sistema:

```bash
python - <<'EOF'
import json, sys, datetime, pathlib
sys.path.insert(0, 'automacao')
fx = json.load(open('testes/fixtures/snapshot_dourado_sanitizado.json', encoding='utf-8'))
dados, hoje = dict(fx['dados']), datetime.date.fromisoformat(fx['hoje'][:10])
from dominio import acoes as C
dados['acoes'], _, dados['higiene'], dados['confirmar'] = C.montar_acoes(dados, hoje)
dados['snapshot_at'] = dados['checked_at'] = fx['hoje']
pathlib.Path('docs').mkdir(exist_ok=True)
pathlib.Path('docs/data.json').write_text(json.dumps(dados, ensure_ascii=False), encoding='utf-8')
import render; render.main()
EOF
# abre docs/index.html no navegador
```

`docs/` está no `.gitignore`: o painel gerado fica na sua máquina e não volta para o repositório.

### Uso manual no computador

**As quatro tarefas do Windows estão em pausa, sem data de reativação.**
Não há execução agendada no GitHub deste repositório público. O guia diário por e-mail roda em um repositório privado separado nos períodos letivos de 2027. A agenda privada não atualiza o painel local.
O atalho da Área de Trabalho abre a última versão local. Confira a data no painel.

```powershell
# Atualizar o guia sem enviar e-mail
python automacao\gerar_guia.py

# Abrir o painel local já gerado
powershell -ExecutionPolicy Bypass -File automacao\abrir_painel.ps1

# Depois de atualizar o guia, preparar as revisões pendentes no PC responsável
python automacao\revisao_semanal.py
```

O gerador retorna 0 para leitura normal, 2 para leitura parcial ou incompleta e
3 para sessão expirada. O painel pode abrir com dados anteriores mesmo com erro.
A opção `--render-only` apenas refaz o HTML com dados locais.

O atualizador de projetos chama `automacao/configurar_local.ps1`. Ele mantém os
atalhos e desativa as tarefas antigas deste projeto, sem excluir ou criar tarefas.
`rodar_diario.ps1` ignora chamadas com `-Agendada` antes de abrir arquivos ou
iniciar o navegador. Os modos manuais do script continuam disponíveis e podem
enviar avisos quando o e-mail estiver configurado.

### O que cada tarefa do Windows fazia

| Horário anterior | Função | Acesso ao AVA |
|---|---|---|
| 07h30 | Gerava o painel e tentava enviar o resumo do dia. | Sim |
| 10h | Preparava a revisão semanal. Voltava a tentar quando havia pendências. | Só quando havia material a buscar |
| 13h | Procurava prazos novos para as próximas 48 horas. Pulava a coleta se o painel tinha menos de 90 minutos. | Em geral, sim |
| 20h | Conferia se o painel tinha mais de 16 horas e tentava avisar em caso de falha. | Não |

O diário, a revisão e o alerta também podiam iniciar ao entrar no Windows ou
desbloquear a tela para recuperar rodadas perdidas. A trava `tmp/log/rodada.lock`
continua evitando que dois comandos manuais simultâneos disputem a sessão.

### Revisão e apostila

**Revisão semanal** (`automacao/revisao_semanal.py`). Para cada semana
encerrada, lê no AVA as páginas, os
slides em PDF, o trecho indicado do texto-base (pelo leitor que o próprio AVA
abre), a legenda das videoaulas
(a revisada pela Univesp antes da automática) e a revisão de todas as tentativas
do questionário, com a alternativa marcada, a resposta oficial e o comentário do
AVA. Com isso o robô monta sem IA o `GABARITO.md` da semana e chama o
Claude Code sem janela (`claude -p`, só com ferramentas de arquivo e preso à
pasta da semana) para escrever a `REVISAO.md` a partir dessas fontes; resposta
de questão só vale se vier do gabarito. Tudo vai
para `privado/estudo/<bimestre>/`, fora do git, porque é conteúdo do curso e
gabarito. Questionário ainda não feito fica pendente e a semana é remontada
quando ele entra. A revisão depende do guia atualizado no dia, do Drive
montado e das ferramentas instaladas no computador responsável.

**Apostila de prova** (`automacao/apostila.py`). Depois da `REVISAO.md`, o Claude
destila a semana numa ficha curta de formato fixo (`apostila.json`: ideia central,
conceitos, autores, comparações, exemplos, o que o questionário cobrou, pegadinhas,
4 questões de treino inéditas e o que ler por conta própria), com limite de itens e de
palavras e sabendo o que as semanas anteriores já definiram, para não repetir. O
desenho não é da IA: `apostila.py` valida as fichas e monta sempre igual um
`APOSTILA.html` do bimestre (arquivo único, sem internet, tema claro e escuro,
sumário, busca, questões clicáveis, "semana revisada" com progresso) e, por
disciplina, o resumo `APOSTILA_<COD>.pdf` (A4 em duas colunas, meta de uma página
por semana, sem questões) e o caderno `TREINO_<COD>.pdf` (as questões reais do
questionário do AVA, com o gabarito do próprio AVA, e depois as inéditas;
gabarito no fim). O PDF é o que abre no celular pelo Google Drive.
`python automacao/apostila.py --bimestre 2026-4bim` remonta à mão.

---

## Outras frentes deste repositório

| Pasta | O que é |
|---|---|
| [`estudo/`](estudo/) | Revisão para as provas presenciais, uma pasta por bimestre. Guias para o NotebookLM, plano de estudo, apostila interativa de Scratch e a matriz de assimilação: `python estudo/ferramentas/assimilar.py status` mostra a prontidão por disciplina (IPP). |
| [`formacao-complementar/`](formacao-complementar/) | Trilha técnica pessoal em IA e automação, estudada em paralelo ao curso: 30 módulos, de fundamentos e Python até RAG, agentes e MCP. |

Material com conteúdo do AVA, gabaritos e autoavaliação fica fora do repositório, em
`privado/` (atalho local para o Google Drive, criado por `automacao/configurar_local.ps1`
e ignorado pelo git).

---

## Sobre o Desenvolvimento

Este projeto foi concebido como uma iniciativa pessoal e laboratório de aprendizagem em **automação de processos, integração de sistemas legados e resiliência de software**, buscando resolver um problema real de sobrecarga cognitiva e organização de estudos.

O desenvolvimento foi realizado com **apoio intensivo de ferramentas de Inteligência Artificial** para acelerar a escrita de scripts, geração de expressões regulares e estruturação das suítes de teste. O mapeamento dos fluxos de navegação, a modelagem dos estados de exceção, a política estrita de privacidade e a garantia de qualidade foram concebidos e guiados diretamente pelo autor.

---

## Status do Projeto

- **Fase:** Funcional em execução local assistida.
- **Segurança:** 100% livre de credenciais, cookies ou dados de terceiros no repositório.
- **Suítes de Teste:** 14 suítes de teste verdes.
