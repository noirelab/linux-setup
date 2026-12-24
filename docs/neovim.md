# Neovim

Config em `configs/common/nvim`, instalada pelo `setup.sh` (só Arch, Neovim 0.12 ou mais novo).
Os plugins são baixados na primeira abertura. Atualizar: `:lua vim.pack.update()`.

## Atalhos (modo Normal; leader é a barra de espaço)

| Atalho | O que faz |
|---|---|
| `Espaço e` | mostra ou esconde a árvore |
| `Shift+h` / `Shift+l` | aba anterior ou próxima |
| `Espaço x` | fecha a aba |
| `Espaço v` | divide a tela |
| `Ctrl+h/j/k/l` | muda de painel |
| `Espaço t` | fundo transparente ou sólido |
| `Espaço c` | abre ou fecha o Claude Code |
| `Espaço s` (Visual) | envia a seleção ao Claude Code |
| `Espaço y` / `Espaço n` | aceita ou recusa uma alteração |
| `Espaço m` | limpa os grifos e balões |

No modo terminal, `Ctrl+q` volta ao Normal e `Ctrl+h` vai para o código.
Ao digitar, `Ctrl+Backspace` apaga a palavra. Selecionar com o mouse copia.

## Integração com o Claude Code (rodando dentro do Neovim)

- `claude-segue.py`: hook `PostToolUse` (em `configs/common/claude/settings.json`) que mostra
  no painel de código o arquivo recém-editado.
- `claude-marca.py ARQUIVO INICIO FIM "comentário"`: grifa as linhas e mostra um balão.
  `claude-marca.py --limpar` remove tudo.

Para o agent usar os balões por conta própria em uma máquina nova, é preciso pedir a ele
(a preferência fica na memória local, que não é versionada).
