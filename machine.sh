#!/bin/bash
# Which machine this is (desktop, notebook) and the config that only it gets.
#   configs/machines/<machine>/config/  mirrors ~/.config
#   configs/machines/<machine>/bin/     mirrors ~/.local/bin
#   configs/machines/<machine>/theme    nava-tema argument
#
#   ./machine.sh          show the machine
#   ./machine.sh choose   ask and remember it (~/.config/linux-setup/machine)
#   ./machine.sh apply    back up, then deploy the shared Hyprland, UWSM and Noctalia
#                         config plus this machine's files (no packages, no sudo)
# setup.sh and save_profile.sh source this file for the functions.

MACHINE_REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
MACHINES=$MACHINE_REPO/configs/machines
MACHINE_FILE=~/.config/linux-setup/machine

# Prints the machine name, fails when it is not set or unknown.
machine_name() {
    local m
    m=$(cat "$MACHINE_FILE" 2>/dev/null) && [[ $m =~ ^[a-z0-9_-]+$ ]] && [ -d "$MACHINES/$m" ] && echo "$m"
}

machine_choose() {
    local guess=desktop m
    # chassis types of portable computers (SMBIOS)
    case $(cat /sys/class/dmi/id/chassis_type 2>/dev/null) in 8|9|10|11|14|30|31|32) guess=notebook ;; esac
    while true; do
        read -rp "Which machine is this: $(ls "$MACHINES" | paste -sd' ')? [$guess] " m || return 1
        m=${m:-$guess}
        [[ $m =~ ^[a-z0-9_-]+$ ]] && [ -d "$MACHINES/$m" ] && break
        echo "Unknown machine: $m"
    done
    mkdir -p "$(dirname "$MACHINE_FILE")"
    echo "$m" >"$MACHINE_FILE"
}

# deploy <from> <to> <backup>: copies files over a live folder, keeping what it replaces.
# rsync swaps each file in at once, so a symlink there is replaced, never written through,
# and the permissions of existing folders stay as they are.
deploy() {
    mkdir -p "$2" "$3" || return 1
    rsync -rlE --checksum --backup --backup-dir="$3" "$1/" "$2/"
}

machine_apply() {
    local m backup d
    command -v rsync >/dev/null || { echo "machine.sh: install rsync first" >&2; return 1; }
    machine_name >/dev/null || machine_choose || return 1
    m=$(machine_name) || return 1
    for d in hypr uwsm noctalia systemd systemd/user; do
        [ ! -L ~/.config/$d ] || { echo "machine.sh: ~/.config/$d is a symlink, not supported. Nothing was changed." >&2; return 1; }
    done
    mkdir -p ~/.local/state/linux-setup-backup
    backup=$(mktemp -d ~/.local/state/linux-setup-backup/"$(date +%Y-%m-%d-%H%M%S)"-XXXX) || return 1
    # --backup-dir would record the shared version of a file the overlay also has, so
    # the whole folders are kept first
    for d in hypr uwsm noctalia; do
        mkdir -p ~/.config/$d "$backup/config/$d" && cp -a ~/.config/$d/. "$backup/config/$d/" || return 1
    done
    for d in hypr uwsm noctalia; do
        deploy "$MACHINE_REPO/configs/arch/$d" ~/.config/$d "$backup/replaced/$d" || return 1
    done
    deploy "$MACHINES/$m/config" ~/.config "$backup/replaced" || return 1
    if [ -d "$MACHINES/$m/bin" ]; then
        deploy "$MACHINES/$m/bin" ~/.local/bin "$backup/bin" || return 1
    fi
    systemctl --user daemon-reload 2>/dev/null || true
    echo "    - Config of the $m deployed. What it replaced is in $backup"
}

# The repo keeps one theme color; each machine has its own. Runs last: nava-tema edits
# the deployed files of Walker, Noctalia, Hyprlock and kitty.
machine_theme() {
    local theme
    theme=$(cat "$MACHINES/$(machine_name)/theme") || return 1
    if pgrep -x noctalia >/dev/null && command -v nava-tema >/dev/null; then
        nava-tema "$theme"
    else
        echo "    - After logging in, run: nava-tema $theme"
    fi
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    case ${1:-} in
        "") machine_name || { echo "not set, run ./machine.sh choose" >&2; exit 1; } ;;
        choose) machine_choose ;;
        apply) machine_apply && machine_theme ;;
        *) sed -n '2,12p' "$0"; exit 1 ;;
    esac
fi
