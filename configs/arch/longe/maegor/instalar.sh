#!/bin/sh
# Rodar uma vez no maegor: sudo sh instalar.sh
set -eu
cd "$(dirname "$0")"
: "${SUDO_USER:?rode com sudo}"
placa=$(ip -o route show default | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n1)
conexao=$(nmcli -g GENERAL.CONNECTION device show "$placa")
install -o root -g root -m 755 longe-energia /usr/local/bin/longe-energia
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
A=/usr/local/bin/longe-energia
echo "$SUDO_USER ALL=(root) NOPASSWD: $A desligar, $A reiniciar, $A windows" > "$tmp"
visudo -cqf "$tmp"
install -o root -g root -m 440 "$tmp" /etc/sudoers.d/zz-longe
nmcli connection modify "$conexao" 802-3-ethernet.wake-on-lan magic
ethtool -s "$placa" wol g
echo "== Wake on LAN (esperado: Wake-on: g)"
ethtool "$placa" | grep -i wake
echo "== Limine"
grep -nE '^ *(/|timeout|default_entry|remember)' /boot/limine.conf || true
echo "== Pronto"
