function basalt-up --description 'Sobe o servidor Basalt local em 127.0.0.1:8080, Ctrl+C encerra'
    # Um argumento por linha: o caminho do modelo e as flags dele. Quem escreve é o
    # configs/common/local-llm/install.sh do linux-setup; rode de novo para trocar de modelo.
    set -l conf $HOME/.config/basalt/args
    if not test -s $conf
        echo "basalt-up: nenhum modelo configurado em $conf" >&2
        return 1
    end
    set -l args (cat $conf)
    $HOME/ai/basalt/bin/basalt serve $args --alias basalt-local --host 127.0.0.1 --port 8080 $argv
end
