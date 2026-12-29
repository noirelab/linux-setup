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

## PDF e imagem dentro do Neovim

`plugin/pdf.lua` mostra no kitty PDFs (com o `poppler`) e imagens (com o `imagemagick`: png, jpg, webp,
gif, bmp, ico, avif, heic, tiff), só para leitura. SVG continua abrindo como texto.

| Atalho | O que faz |
|---|---|
| `j` / `k` ou roda do mouse | rola |
| `J` / `K` ou `PageDown` / `PageUp` | próxima página ou anterior |
| `gg` / `G` / `12G` | primeira, última ou página 12 |
| `+` / `-` / `=` | aumenta, diminui ou volta o zoom |
| `h` / `l` | move para os lados, com zoom |

## Navegador dentro do Neovim

`plugin/navegador.lua` roda um Chromium sem janela e mostra a página no kitty, com mouse e teclado.
`:Navegar 3000` abre `http://localhost:3000`; aceita também endereço, arquivo e `%` (o HTML aberto).
`Tab` depois de `:Navegar ` completa com os servidores que estão rodando. `nvim http://localhost:3000` também abre.
O perfil fica em `~/.local/state/nvim/navegador`, separado do Chromium normal, e guarda logins.

| Atalho | O que faz |
|---|---|
| `Espaço b` | digita `:Navegar ` |
| clique, arrastar, roda | como em um navegador; clicar em um campo já entra digitando |
| `i` / `Esc` | digita na página ou volta ao Normal |
| `h` `j` `k` `l`, `Ctrl+d` / `Ctrl+u`, `gg` / `G` | rola |
| `Backspace` ou `Ctrl+o` / `Ctrl+i` | volta ou avança no histórico |
| `r` / `o` | recarrega ou troca o endereço |
| `+` / `-` / `=` | zoom |
| `y` | copia a seleção |
| `gx` | abre no navegador do sistema |

Limites: a lista de um `<select>` não aparece (as setas do teclado trocam a opção), login por popup não
funciona, passar o mouse sem clicar não conta e não há download.

## Integração com o Claude Code (rodando dentro do Neovim)

- `claude-segue.py`: mostra no painel de código o arquivo recém-editado. Desligado desde 2026-12-29;
  para religar, chamar em um hook `PostToolUse` com o matcher `Edit|Write|MultiEdit|NotebookEdit`.
- `claude-abre.py ALVO`: mostra ao lado do Claude uma página (`3000`, URL), imagem, PDF ou arquivo, sem tirar
  o cursor do chat. É para o agent usar só quando você pedir.
- `claude-marca.py ARQUIVO INICIO FIM "comentário"`: grifa as linhas e mostra um balão.
  `claude-marca.py --limpar` remove tudo.

Para o agent usar os balões e o `claude-abre.py` em uma máquina nova, é preciso pedir a ele
(a preferência fica na memória local, que não é versionada).
