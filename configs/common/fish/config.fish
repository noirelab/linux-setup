source /usr/share/cachyos-fish-config/cachyos-config.fish

# overwrite greeting
# desativa o banner do fastfetch vindo de cachyos-config.fish
function fish_greeting
end

# opencode
fish_add_path /home/noirelab/.opencode/bin

# >>> conda initialize >>>
# !! Contents within this block are managed by 'conda init' !!
if test -f /home/noirelab/miniconda3/bin/conda
    eval /home/noirelab/miniconda3/bin/conda "shell.fish" "hook" $argv | source
else
    if test -f "/home/noirelab/miniconda3/etc/fish/conf.d/conda.fish"
        . "/home/noirelab/miniconda3/etc/fish/conf.d/conda.fish"
    else
        set -x PATH "/home/noirelab/miniconda3/bin" $PATH
    end
end
# <<< conda initialize <<<


# zoxide: cd com memoria (comando `z`, e `zi` para escolher via fzf)
if command -q zoxide
    zoxide init fish | source
end

# AI CLIs
abbr -a op "opencode --auto"
abbr -a cc "claude --dangerously-skip-permissions"
abbr -a cod "codex --sandbox workspace-write --ask-for-approval never"


# Added by Antigravity CLI installer
set -gx PATH "/home/noirelab/.local/bin" $PATH
