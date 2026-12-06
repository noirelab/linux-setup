---
name: fechamento-de-task
description: Fecha uma task de desenvolvimento depois que o código está pronto e revisado. Entrega overview da task, lista de arquivos novos, alterados e removidos com as mudanças, mensagem do PR, mensagem do canal de validação, um PDF para leigos com fluxogramas e diagramas, e um .pptx curto para a reunião. Use quando o usuário disser que terminou a task, pedir "fechamento", "resumo da task", "material da reunião", "pdf da task", "slides da task", "mensagem da PR" ou "mensagem de validação".
---

# Fechamento de task

Transforma uma task terminada em cinco entregas: overview com lista de arquivos, mensagem do PR, mensagem do canal de
validação, PDF para leigos e deck curto para a reunião. Não faz commit, push nem abre PR: prepara o material, mostra e
entrega o comando único que o usuário roda para commit, push e abertura do PR.

## Onde fica cada entrega

Tudo da task numa pasta própria em `~/Downloads/<CARD>_<Tema>/` (ex.: `~/Downloads/78_Dependabot/`), nada solto em
`~/Downloads/` (crie com `mkdir -p` antes de gerar o PDF: o Chromium não cria a pasta):

```
~/Downloads/<CARD>_<Tema>/
├── <CARD>_<Tema>.pptx
├── <CARD>_<Tema>_Resumo.pdf
├── mensagem PR #<card>.md
└── mensagem validação #<card>.md
```

`<CARD>` é o número do card sem `#` (ou o código da fase, como `F4`); `<Tema>` é curto, em palavras com `_`. Arquivo
intermediário (HTML, script do deck, imagens de QA) fica na scratchpad.

## Antes de começar

1. **O código precisa estar pronto.** Rode os testes e linters do projeto (no ABIGS IA: `ruff format`, `ruff check`,
   `mypy`, `pytest`) e veja a saída. Se algo falhar, pare e mostre: material de fechamento sobre código quebrado é
   pior que nenhum.
2. **Revisão feita.** Se a revisão de código e a de segurança (regra de pré-push do CLAUDE.md) ainda não rodaram
   sobre o diff final, rode antes. O que for bug real se corrige; o que for decisão vai para "pendências".
3. **Números conferidos.** Toda contagem que entra no material (testes da task, testes do projeto, bugs corrigidos)
   sai de um comando rodado agora, nunca da memória da conversa. Ex.: `uv run pytest -q <arquivos da task> | tail -1`.

## 1. Overview e arquivos

Base: a branch de destino do PR (normalmente `develop`). Arquivos novos não rastreados entram no diff com
`git add -N <arquivo>` (não cria commit).

```bash
git diff --name-status develop...HEAD; git diff --name-status   # commitado e não commitado
git status --short
```

Entregue no chat, em PT-BR:
- **Overview**: o que a task pedia, o que foi feito, como foi testado, o que ficou de fora. Curto.
- **Tabela de arquivos** em três grupos (novos, alterados, removidos), uma linha por arquivo com a mudança em
  linguagem direta. Arquivo removido aparece mesmo que seja só teste.

## 2. Mensagem do PR

Salve em `~/Downloads/<CARD>_<Tema>/mensagem PR #<card>.md` e mostre no chat. É o `--body-file` do comando da
seção 7. Estrutura:

```
## [<card>] <título da task>
<2 a 3 frases: o que faz e o limite principal>
### O que muda
### Limitações conhecidas      (problemas anotados, com a pergunta aberta em negrito)
### Dúvidas para a reunião
### Como testar               (comando exato)
### Verificação               (comandos que passaram, revisão feita, pré-existentes fora da task)
```

Regras: sem menção a IA, sem coautoria, sem "gerado por". Sem travessão (—) nem en dash (–). Sem emoji. Sem `@nome`
solto (o GitHub notifica): pessoa e pacote com `@` vão entre crases.

## 3. Mensagem do canal de validação

Destino: `~/Downloads/<CARD>_<Tema>/mensagem validação #<card>.md`. Mostre também no chat. Público: o
canal de validação do time, então a linguagem é de resultado, não de código.

Padrão fixo, nesta ordem e com estes títulos:

```
# [<card>] <Título da Task em Title Case>
<parágrafo: o que foi implementado, de onde veio a decisão (reunião, PRD) e como era antes>

<frase de abertura da lista>:
1. <Regra ou critério>: <explicação curta>.
2. ...

<parágrafo opcional: o que já existia e o que de fato mudou>

### Resultados
- <número medido ou cenário testado, com o resultado>
- <testes da task e da suíte, cobertura quando houver>
- Revisada em <n> rodadas (revisão de código e revisão de segurança). <o que encontraram>

### Dificuldades Encontradas
- <Problema>: <o que aconteceu e como foi resolvido, ou por que ficou assim>.

### Conclusão a respeito da Atividade Sendo Validada
- <a atividade entrega o que o card pede? em que condição?>

### Pontos de melhoria e próximos passos
- Decisões para a reunião:
  - <pergunta aberta>;
- <pendência>: <o que fazer>.

## Resultados e Evidências
```

Regras:
- Sem negrito (`**`). Rótulo de item é "Rótulo: texto", sem marcação.
- "Resultados e Evidências" fica vazio: o usuário cola as evidências. No chat, sugira o que usar (PR, página da
  tarefa em `docs/tarefas/`, PDF do fechamento).
- Números saem dos comandos rodados no passo "Antes de começar", como no resto do material.
- Sem menção a IA, sem nome de ferramenta ou plugin ("revisão de código", "revisão de segurança"), sem travessão,
  sem emoji.

## 4. PDF para leigos

Destino: `~/Downloads/<CARD>_<Tema>/<CARD>_<Tema>_Resumo.pdf`. Público: quem não programa (coordenação, cliente).

**Como gerar:** HTML com SVG inline, convertido por um Chromium headless. Use `modelos/modelo-pdf.html` (desta
skill) como base de estilo: tokens de cor no `:root`, A4, cards, fluxogramas em SVG. Troque todo o conteúdo.

```bash
# primeiro que existir: chromium, google-chrome, ou o headless do Playwright
B=$(command -v chromium || command -v google-chrome || ls ~/.cache/ms-playwright/chromium_headless_shell-*/chrome-linux/headless_shell | head -1)
"$B" --headless --no-sandbox --disable-gpu --no-pdf-header-footer --print-to-pdf="$HOME/Downloads/<CARD>_<Tema>/<CARD>_<Tema>_Resumo.pdf" "file://<scratchpad>/pdf/<task>.html"
```

**Estrutura** (uma ideia por bloco, frases curtas, termo técnico só com explicação):
1. Capa: título, "em uma frase" do que mudou.
2. Onde a task entra no fluxo maior (diagrama de caixas e setas, a task em destaque).
3. Antes e agora (dois cards).
4. Fluxograma das decisões principais (losangos sim/não, saídas coloridas por tipo).
5. Diagrama de ambiente ou arquitetura, quando houver (o que fala com o quê, o que está bloqueado).
6. O que foi testado: 3 números grandes + tabela "situação, o que o sistema faz, resultado".
7. Cuidados que o sistema segue (cards).
8. Limitações conhecidas, com diagrama quando o problema é de sequência (linha do tempo).
9. O que depende de decisão (perguntas numeradas).
10. Glossário rápido.

**QA obrigatório:** `pdftoppm -r 60 -png <pdf> <scratchpad>/pdf/pg` e olhar cada página. Procurar texto vazando de
caixa, seção órfã numa página quase vazia (mover para onde há espaço), referência "abaixo/acima" errada depois de
reordenar, e travessões (`grep -c "—\|–" <html>` tem que dar 0).

## 5. Deck para a reunião

Destino: `~/Downloads/<CARD>_<Tema>/<CARD>_<Tema>.pptx`. Carregue a skill `anthropic-skills:pptx` e siga as regras dela
(pptxgenjs, tema, layouts, `validate.py`). Use `modelos/modelo-deck.js` desta skill como base: funções `box`,
`arrow` e `label`, tema verde, layouts DARK e CONTENT.

Princípios do deck (pedido do usuário: direto ao ponto, sem enxurrada de informação):
- **6 a 8 slides, uma mensagem por slide.** Capa, onde entra, fluxo de decisão, ambiente, resultado em números,
  limitação, decisões para a reunião.
- **Visual primeiro:** fluxogramas, diagramas, números grandes. No máximo uma frase de apoio por slide.
- **A fala vai nas notas** (`slide.addNotes`), não no slide.
- Sem lista de arquivos, sem código, sem tabela longa: isso fica no PDF e no PR.

Se o `pptxgenjs` não estiver instalado: `npm install pptxgenjs@3.12.0` numa pasta da scratchpad (nunca no projeto) e
rode com `NODE_PATH=<pasta>/node_modules` para o `apply_theme.js` achar o jszip. Validar com
`uv run --no-project --with lxml --with defusedxml python <pptx>/scripts/office/validate.py <deck>`. Conferir o
texto com `uv run --no-project --with "markitdown[pptx]" markitdown <deck>`. Sem LibreOffice, a conferência visual
não roda: diga isso ao usuário e peça para abrir o deck.

## 6. Registro no Obsidian (só no ABIGS IA)

Sempre que o fechamento for de task do ABIGS IA, atualizar `~/Documents/Obsidian Vault/LAMIA/ABIGIS/`:

1. `Tarefas/<Fase> - <Título curto>.md`: criar, ou atualizar se já existe. Seguir o formato das notas vizinhas:
   frontmatter (`tags: [abigs/tarefa]`, `fase`, `card`, `prs`, `status`, `inicio`, `fim`), links para `[[ABIGS IA]]`,
   semanas e conceitos, "O que me foi pedido", "O que fiz", "Minhas anotações" e a mensagem do PR. Sem PR aberto
   ainda: `prs: []` e `status: aguardando PR`. No fechamento seguinte, completar o número e o status das pendentes.
2. `Semanas/<AAAA-Wnn>.md` (semana ISO, `date +%G-W%V`): criar se faltar, ligando com a anterior; acrescentar a
   tarefa, os marcos e os commits da semana (`git log --author`).
3. `Conceitos/`: reaproveitar os existentes; criar um só para assunto realmente novo.
4. `ABIGS IA.md`: linha na tabela de tarefas, semana e conceito novos, pendências.

Editar sem reescrever o arquivo inteiro: o que está em "Minhas anotações" é do usuário e não muda. Sem segredo, host
do ERP, CNPJ ou CPF real nas notas.

## 7. Resposta final

No chat, nesta ordem: overview, tabela de arquivos, mensagem do PR (texto pronto para colar), a árvore da pasta
`~/Downloads/<CARD>_<Tema>/`, as notas do Obsidian criadas ou alteradas, o que não foi verificado (ex.: conferência visual do deck sem LibreOffice) e, por último,
o comando único abaixo. Commit, push e abertura do PR esperam autorização: o agente não roda o comando, entrega para o
usuário rodar (no ABIGS IA o guardrail bloqueia commit e push pelo agente).

### Comando único: commit, push e PR

Uma linha, encadeada com `&&`, que o usuário cola no terminal:

```bash
cd <worktree ou repo> && git add <só os arquivos da task> && git commit -m "<tipo>(<escopo>): <descrição>" && git push -u origin "<branch>" && gh pr create --base <develop ou main> --head "<branch>" --title "<tipo>(<escopo>): <título> (#<card>)" --body-file "$HOME/Downloads/<CARD>_<Tema>/mensagem PR #<card>.md" --assignee "@me" --reviewer jorgeaikesjr
```

- `git add` lista os arquivos da task um por um, nunca `git add .` ou `-A`.
- Commit em Conventional Commits, sem coautoria nem menção a IA.
- `--assignee "@me"` atribui o PR ao usuário; `--reviewer jorgeaikesjr` pede a revisão do Jorge (code owner do ABIGS
  IA). Em outro repositório, confirmar o revisor antes.
- Branch com `#` vai entre aspas. Avisar que, se um hook do pre-commit alterar arquivo, o commit para e basta repetir o
  comando.
