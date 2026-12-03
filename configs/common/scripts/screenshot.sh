#!/usr/bin/env bash
# shoot: seleciona região, salva e copia. choose: seleciona região e abre no satty para editar.
set -euo pipefail

dir="$(xdg-user-dir PICTURES)/Screenshots"
mkdir -p "$dir"
file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"

region="$(slurp)" || exit 0  # Esc cancela

case "${1:-shoot}" in
  shoot)
    grim -g "$region" "$file"
    wl-copy < "$file"
    notify-send -i "$file" "Screenshot" "Salvo e copiado: $file"
    ;;
  choose)
    grim -g "$region" - | satty --filename - --output-filename "$file" --copy-command wl-copy
    ;;
  *) echo "uso: $0 shoot|choose" >&2; exit 1 ;;
esac
