function cc --description 'claude sem pedir permissão; texto solto vira um prompt só'
    if string match -q -- '-*' $argv[1]
        command claude --dangerously-skip-permissions $argv
    else if set -q argv[1]
        command claude --dangerously-skip-permissions "$argv"
    else
        command claude --dangerously-skip-permissions
    end
end
