function nvimcc --description 'nvim na pasta atual com o cc no painel da direita'
    # Sem arquivo para abrir, o Claude ocupa a tela toda (sem o [No Name] ao lado)
    set -l sozinho
    set -q argv[1]; or set sozinho -c 'only | bwipeout 1'
    nvim -c 'ClaudeCode --dangerously-skip-permissions' $sozinho $argv
end
