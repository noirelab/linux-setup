source /usr/share/cachyos-fish-config/cachyos-config.fish

# overwrite greeting
# desativa o banner do fastfetch vindo de cachyos-config.fish
function fish_greeting
end

# node (nvm); fish_add_path ignora pasta que nao existe
fish_add_path /home/noirelab/.nvm/versions/node/v22.23.1/bin

# opencode
fish_add_path /home/noirelab/.opencode/bin

# conda sob demanda: o hook custava ~1,4 s em cada terminal aberto.
# Inicializa na primeira chamada de `conda`; base não é ativado sozinho.
function conda
    functions -e conda
    /home/noirelab/miniconda3/bin/conda shell.fish hook | source
    conda $argv
end


# zoxide: cd com memoria (comando `z`, e `zi` para escolher via fzf)
if command -q zoxide
    zoxide init fish | source
end

# bun
if test -d "$HOME/.bun/bin"
    set -gx BUN_INSTALL "$HOME/.bun"
    set -gx PATH "$BUN_INSTALL/bin" $PATH
end

# CUDA toolkit (Arch instala em /opt/cuda, fora do PATH padrao)
if test -d /opt/cuda/bin
    set -gx CUDA_HOME /opt/cuda
    fish_add_path /opt/cuda/bin
end

# grok
fish_add_path $HOME/.grok/bin

# AI CLIs (o cc e uma funcao: functions/cc.fish)
abbr -a op "opencode --auto"
abbr -a cod "codex --sandbox workspace-write --ask-for-approval never"


# Added by Antigravity CLI installer
set -gx PATH "/home/noirelab/.local/bin" $PATH
