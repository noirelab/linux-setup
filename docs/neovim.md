# Neovim

Config em `configs/common/nvim`, instalada pelo `setup.sh` (só Arch, Neovim 0.13 ou mais novo).
Os plugins são baixados na primeira abertura. Atualizar: `:lua vim.pack.update()`.

Folha de atalhos para imprimir: [neovim-atalhos.pdf](neovim-atalhos.pdf), gerada de `neovim-atalhos.html`:
`chromium --headless --no-pdf-header-footer --print-to-pdf=docs/neovim-atalhos.pdf docs/neovim-atalhos.html`

`nvimcc` abre só o Claude Code, em tela cheia; `nvimcc arquivo` abre o código com o Claude ao lado.
As cores vêm da paleta do kitty (`~/.config/kitty/themes/noctalia.conf`); sem ela, ficam as do Kanagawa.

## Atalhos (modo Normal; leader é a barra de espaço)

| Atalho | O que faz |
|---|---|
| `Ctrl+e` ou `Espaço e` | mostra ou esconde a árvore |
| `Alt+h` / `Alt+l` | aba anterior ou próxima (`Shift+h` / `Shift+l` também, fora da árvore) |
| `Alt+1` a `Alt+9` | vai direto para a aba |
| `Espaço x` | fecha a aba, perguntando se há algo não salvo |
| `Espaço v` | divide a tela |
| `Ctrl+h/j/k/l` | muda de painel |
| `Espaço t` | fundo transparente ou sólido |
| `Espaço c` | abre ou fecha o Claude Code |
| `Espaço s` (Visual) | envia a seleção ao Claude Code |
| `Espaço y` / `Espaço n` | aceita ou recusa uma alteração |
| `Espaço m` | limpa os grifos e balões |

No modo terminal, `Ctrl+q` volta ao Normal e `Ctrl+h` vai para o código.
`Ctrl+e` e os atalhos com `Alt` funcionam também dentro do Claude.
Ao digitar, `Ctrl+Backspace` apaga a palavra. Selecionar com o mouse copia.

## PDF dentro do Neovim

`plugin/pdf.lua` mostra PDFs no kitty (usa o `poppler`), só para leitura.

| Atalho | O que faz |
|---|---|
| `j` / `k` ou roda do mouse | rola |
| `J` / `K` ou `PageDown` / `PageUp` | próxima página ou anterior |
| `gg` / `G` / `12G` | primeira, última ou página 12 |
| `+` / `-` / `=` | aumenta, diminui ou volta o zoom |
| `h` / `l` | move para os lados, com zoom |

## Integração com o Claude Code (rodando dentro do Neovim)

- `claude-segue.py`: hook `PostToolUse` (em `configs/common/claude/settings.json`) que mostra
  no painel de código o arquivo recém-editado.
- `claude-marca.py ARQUIVO INICIO FIM "comentário"`: grifa as linhas e mostra um balão.
  `claude-marca.py --limpar` remove tudo.

Para o agent usar os balões por conta própria em uma máquina nova, é preciso pedir a ele
(a preferência fica na memória local, que não é versionada).
