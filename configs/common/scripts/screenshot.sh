#!/usr/bin/env bash
# Salva e copia a captura. shoot: seleciona a região. full: monitor em foco inteiro.
set -euo pipefail

dir="$(xdg-user-dir PICTURES)/Screenshots"
mkdir -p "$dir"
file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"

case "${1:-shoot}" in
  shoot)
    region="$(slurp)" || exit 0  # Esc cancela
    grim -g "$region" "$file"
    ;;
  full)
    grim -o "$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')" "$file"
    ;;
  *) echo "uso: $0 shoot|full" >&2; exit 1 ;;
esac
wl-copy < "$file"
notify-send -i "$file" "Screenshot" "Salvo e copiado: $file"
