function ead --description 'ssh noirelab@maegor-dev via tailscale, with optional port-forward shortcut'
    # Host, user and address live in ~/.ssh/config (Host maegor-dev), not here.
    set -l target maegor-dev
    set -l ssh_opts -o StrictHostKeyChecking=accept-new

    if test (count $argv) -eq 1
        if string match -qr '^[^:]+:[0-9]+$' -- $argv[1]
            set -l parts (string split ':' -- $argv[1])
            set -l remote_host $parts[1]
            set -l port $parts[2]
            echo "ead: encaminhando localhost:$port -> $remote_host:$port em maegor-dev"
            ssh $ssh_opts -L $port:$remote_host:$port $target
            return
        else if string match -qr '^[0-9]+$' -- $argv[1]
            set -l port $argv[1]
            echo "ead: encaminhando localhost:$port -> localhost:$port em maegor-dev"
            ssh $ssh_opts -L $port:localhost:$port $target
            return
        end
    end

    ssh $ssh_opts $target $argv
end
