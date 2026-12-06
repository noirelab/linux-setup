#!/bin/sh
# Esconde todas as janelas do workspace ativo; rodar de novo restaura.
d="${XDG_RUNTIME_DIR:-/tmp}"
# o bind chegava a disparar 2x seguidas: ignora repetição em menos de 1,5 s
now=$(date +%s%N); last=$(cat "$d/show-desktop-last" 2>/dev/null || echo 0)
[ $((now - last)) -lt 1500000000 ] && exit 0
echo "$now" > "$d/show-desktop-last"
ws=$(hyprctl activeworkspace -j | jq -r .id)
f="$d/show-desktop-$ws"
mv_() { hyprctl dispatch "hl.dsp.window.move({ workspace = \"$1\", window = \"address:$2\", silent = true })" >/dev/null; }
if [ -s "$f" ]; then
    while read -r a; do mv_ "$ws" "$a"; done < "$f"
    rm -f "$f"
else
    hyprctl clients -j | jq -r ".[] | select(.workspace.id==$ws) | .address" > "$f"
    while read -r a; do mv_ special:desktop "$a"; done < "$f"
    # mover para um special o abre por cima: fecha para as janelas sumirem
    [ "$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .specialWorkspace.name')" = special:desktop ] &&
        hyprctl dispatch 'hl.dsp.workspace.toggle_special("desktop")' >/dev/null
fi
