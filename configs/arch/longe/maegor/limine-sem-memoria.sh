#!/bin/sh
# Faz o Limine entrar sempre no default_entry. Uso: sudo sh limine-sem-memoria.sh [arquivo]
set -eu
C=${1:-/boot/limine.conf}
# Se o hash da config estiver gravado no Limine, editar o arquivo impede o boot.
if grep -hsiE '^ *ENABLE_ENROLL_LIMINE_CONFIG *= *"?yes' /etc/default/limine /etc/limine-entry-tool.conf; then
  echo "A config do Limine tem hash gravado. Não mexi em nada." >&2; exit 1
fi
grep -q '^remember_last_entry:' "$C" || { echo "Não achei remember_last_entry. Não mexi em nada." >&2; exit 1; }
T=$(mktemp); trap 'rm -f "$T"' EXIT
sed 's/^remember_last_entry:.*/remember_last_entry: no/' "$C" > "$T"
[ "$(wc -l < "$T")" -eq "$(wc -l < "$C")" ]
cp "$C" "$C.antes-da-memoria"
cp "$T" "$C"
sync "$C"
cmp "$T" "$C"
echo "== mudança"; diff "$C.antes-da-memoria" "$C" || true
echo "== menu"; grep -nE '^ *(/|interface_rotation|timeout|default_entry|remember)' "$C"
echo "== pronto, vale no próximo boot"
