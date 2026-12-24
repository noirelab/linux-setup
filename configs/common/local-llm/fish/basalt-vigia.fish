function basalt-vigia --description 'Usado pelo ccl: roda o basalt-up e o encerra quando nenhuma sessão local estiver aberta'
    # Ao terminar esta função, o systemd encerra o servidor junto (mesma unit).
    fish -c basalt-up &
    set -l servidor $last_pid
    set -l ocioso 0
    while kill -0 $servidor 2>/dev/null
        sleep 2
        if pgrep -f -- '--model basalt-local' >/dev/null
            set ocioso 0
        else if curl -sf --max-time 2 http://127.0.0.1:8080/health | string match -rq '"max_context": ?[1-9]'
            # Só conta depois da carga; a folga cobre o instante em que o Claude Code está abrindo.
            set ocioso (math $ocioso + 1)
            if test $ocioso -ge 3
                echo 'basalt-vigia: nenhuma sessão local aberta, desligando.'
                return 0
            end
        end
    end
    echo 'basalt-vigia: o servidor encerrou sozinho.' >&2
    return 1
end
