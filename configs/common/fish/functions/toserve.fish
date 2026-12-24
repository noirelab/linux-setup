function toserve --description 'Serve a pasta atual via HTTP na IP Tailscale (abrir no navegador do tablet)'
    # Sem senha na rede Tailscale: na home (ou acima dela) exporia chaves e .env
    set -l pasta (pwd -P)
    if string match -q -- (string trim -r -c / $pasta)'/*' (realpath $HOME)/
        echo "toserve: recusado em $pasta, exporia suas chaves. Entre numa pasta como ~/Downloads." >&2
        return 1
    end
    set -l ip (tailscale ip -4)
    set -l port 8000
    test (count $argv) -gt 0; and set port $argv[1]
    echo "No tablet, abra: http://$ip:$port"
    echo "Ctrl+C para parar."
    python3 -m http.server $port --bind $ip
end
