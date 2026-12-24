#!/bin/sh
# Gira o menu do Limine para o monitor vertical. Uso: sudo sh girar-limine.sh [arquivo]
set -eu
C=${1:-/boot/limine.conf}
# Se o hash da config estiver gravado no Limine, editar o arquivo impede o boot.
if grep -hsiE '^ *ENABLE_ENROLL_LIMINE_CONFIG *= *"?yes' /etc/default/limine /etc/limine-entry-tool.conf; then
  echo "A config do Limine tem hash gravado. Não mexi em nada." >&2; exit 1
fi
[ -s "$C" ]
cp "$C" "$C.antes-de-girar"   # parte sempre da config atual: a atualização de kernel a reescreve
T=$(mktemp); trap 'rm -f "$T"' EXIT
# Opções globais precisam vir antes da primeira entrada, por isso vai na linha 1.
{ echo "interface_rotation: 270"; grep -viE '^ *interface_rotation *:' "$C.antes-de-girar"; } > "$T"
[ "$(wc -l < "$T")" -ge "$(wc -l < "$C.antes-de-girar")" ]
cp "$T" "$C"
sync "$C"
cmp "$T" "$C"
echo "== mudança"; diff "$C.antes-de-girar" "$C" || true
echo "== menu"; grep -nE '^ *(/|timeout|default_entry|remember)' "$C"
echo "== pronto, vale no próximo boot"
