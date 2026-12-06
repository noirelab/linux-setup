#!/bin/bash
# Super+\: liga o chico se estiver desligado (modelo carrega na hora) e dispara a escuta.
SOCK="$XDG_RUNTIME_DIR/chico-trigger.sock"
trigger() { curl -fsS --max-time 1 --unix-socket "$SOCK" -X POST http://localhost/trigger >/dev/null 2>&1; }

trigger && exit 0
systemctl --user start chico.service
for _ in $(seq 1 120); do
    sleep 0.5
    trigger && exit 0
done
notify-send "chico" "não subiu em 60 s; veja ~/.local/state/chico/api.log"
