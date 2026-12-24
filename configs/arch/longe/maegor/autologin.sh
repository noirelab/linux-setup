#!/bin/sh
# Rodar no maegor: sudo sh autologin.sh. Desfazer: sudo sh autologin.sh desfazer
set -eu
conf=/etc/sddm.conf
: "${SUDO_USER:?rode com sudo}"
casa=$(getent passwd "$SUDO_USER" | cut -d: -f6)
if [ "${1:-}" = desfazer ]; then
  sed -i "/^User=$SUDO_USER\$/d" "$conf"
  echo "== Login automático desligado"; exit 0
fi
# Sem o bloqueio instalado, não liga o login automático.
[ -x "$casa/.local/bin/longe-bloquear" ] || { echo "falta o longe-bloquear" >&2; exit 1; }
grep -qE '^[^-]*exec_cmd.*longe-bloquear' "$casa/.config/hypr/config/autostart.lua" || { echo "o Hyprland não chama o longe-bloquear" >&2; exit 1; }
grep -q '^\[Autologin\]$' "$conf" || { echo "não achei [Autologin] em $conf" >&2; exit 1; }
# O bloqueio só existe no Hyprland deste usuário: outra sessão ou outro usuário abriria destravado.
grep -qE '^Session=hyprland(\.desktop)?$' "$conf" || { echo "Session não é hyprland em $conf" >&2; exit 1; }
if grep '^User=.' "$conf" | grep -qvx "User=$SUDO_USER"; then echo "já há outro usuário no login automático" >&2; exit 1; fi
if ! grep -qx "User=$SUDO_USER" "$conf"; then
  cp -p "$conf" "$conf.antes-do-longe"
  sed -i '/^User=$/d' "$conf"
  sed -i "/^\[Autologin\]\$/a User=$SUDO_USER" "$conf"
fi
cat "$conf"
echo "== Pronto"
