function ccl --description 'Claude Code no modelo local: sobe o servidor se preciso, abre em modo manual e desliga ao sair'
    set -l unit basalt-local
    set -l health http://127.0.0.1:8080/health
    # Durante a carga o /health já responde, mas com max_context 0.
    set -l pronto '"max_context": ?[1-9]'

    if not curl -sf --max-time 5 $health | string match -rq $pronto
        if not systemctl --user is-active -q $unit
            systemd-run --user --quiet --collect --unit=$unit fish -c basalt-vigia
            or systemctl --user is-active -q $unit # outro ccl pode ter subido no mesmo instante
            or return 1
        end
        echo 'ccl: carregando o modelo local (cerca de 15 segundos)...'
        set -l limite (math (date +%s) + 120)
        while not curl -sf --max-time 5 $health | string match -rq $pronto
            if not systemctl --user is-active -q $unit; or test (date +%s) -ge $limite
                echo 'ccl: o servidor local não subiu. Últimas linhas do log:' >&2
                journalctl --user -u $unit -n 15 --no-pager -o cat >&2
                systemctl --user stop $unit 2>/dev/null
                return 1
            end
            sleep 0.5
        end
    end

    # Texto solto vira um prompt só, como no cc.
    if set -q argv[1]; and not string match -q -- '-*' $argv[1]
        claude-local --permission-mode manual "$argv"
    else
        claude-local --permission-mode manual $argv
    end
    set -l resultado $status

    # Só desliga o servidor que o ccl subiu, e só se nenhuma outra sessão local estiver usando.
    if systemctl --user is-active -q $unit; and not pgrep -f -- '--model basalt-local' >/dev/null
        systemctl --user stop $unit
        echo 'ccl: servidor local desligado, placa de vídeo liberada.'
    end
    return $resultado
end
