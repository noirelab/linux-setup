#!/bin/bash
# Optional local LLM: Basalt server plus the fish functions ccl, claude-local,
# basalt-up and basalt-vigia. Called by setup.sh; run it again to switch models.
#   install.sh          choose a model, install what is missing
#   install.sh --list   only show which models run on this machine
set -euo pipefail

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
VERSION=0.10.0
SHA256=9770620da927d1cb6e6d3e0a5235f04f3cd12d49457ae837060ded0833251392
BASALT=~/ai/basalt
MODELS=~/ai/models
CONF=~/.config/basalt/args

die() { echo "local-llm: $*" >&2; exit 1; }

# --- What this machine has ---
[ "$(uname -m)" = x86_64 ] || die "only x86-64 is automated here."
command -v nvidia-smi >/dev/null || die "no NVIDIA driver found. Basalt needs an NVIDIA Blackwell card (RTX 50 series)."
gpu=$(nvidia-smi --query-gpu=name,compute_cap,driver_version,memory.total --format=csv,noheader,nounits | head -1) \
    || die "nvidia-smi failed: $gpu"
IFS=, read -r gpu_name cap driver vram <<<"$gpu"
cap=${cap// /} driver=${driver// /} vram=${vram// /}
ram=$(awk '/^MemTotal/ {print int($2 / 1024)}' /proc/meminfo)
echo "Machine: $gpu_name, $((vram / 1024 + 1)) GB VRAM, $((ram / 1024 + 1)) GB RAM"
[ "${cap%%.*}" -ge 12 ] || die "$gpu_name is not Blackwell (compute capability $cap, needs 12.0). Basalt does not run on it."
[ "${driver%%.*}" -ge 580 ] || die "driver $driver is too old, Basalt needs 580 or newer."

# --- Models that fit ---
fits=() misses=()
while IFS='|' read -r name repo file size min_vram min_ram note flags; do
    [[ -z $name || $name == \#* ]] && continue
    if [ "$vram" -ge "$min_vram" ] && [ "$ram" -ge "$min_ram" ]; then
        fits+=("$name|$repo|$file|$size|$note|$flags")
    else
        misses+=("$name (needs $((min_vram / 1000 + 1)) GB VRAM and $((min_ram / 1000 + 1)) GB RAM)")
    fi
done <"$HERE/models.psv"

[ ${#fits[@]} -eq 0 ] || echo "Models that run here:"
for i in "${!fits[@]}"; do
    IFS='|' read -r name repo file size note flags <<<"${fits[i]}"
    have=""
    [ ! -f "$MODELS/$file" ] || have=" [already downloaded]"
    printf '  %2d) %-24s %5s GB  %s%s\n' $((i + 1)) "$name" "$size" "$note" "$have"
done
[ ${#misses[@]} -eq 0 ] || { echo "Do not fit this machine:"; printf '   -  %s\n' "${misses[@]}"; }
echo "Larger models (Qwen3.8-Flash-Next, DeepSeek-V4.1-Flash, Hy4-flash...): https://github.com/jesdga95/basalt#models"
[ ${#fits[@]} -gt 0 ] || die "no model of the list fits this machine."
[ "${1:-}" != --list ] || exit 0

while true; do
    read -rp "Model number (Enter to cancel): " n || exit 0
    [ -n "$n" ] || { echo "Cancelled, nothing changed."; exit 0; }
    [[ $n =~ ^[1-9][0-9]?$ ]] && [ "$n" -le ${#fits[@]} ] && break
    echo "Type a number from 1 to ${#fits[@]}."
done
IFS='|' read -r name repo file size note flags <<<"${fits[n - 1]}"

# --- Dependencies ---
command -v fish >/dev/null || die "the commands are fish functions: install fish first."
if ! command -v uv >/dev/null; then
    command -v pacman >/dev/null || die "install uv first: https://docs.astral.sh/uv/"
    sudo pacman -S --needed --noconfirm uv
fi
libs=$(ldconfig -p) # captured first: grep -q on the pipe trips pipefail
if [[ $libs != *libcublas.so.13* ]] && [ ! -e /opt/cuda/lib64/libcublas.so.13 ]; then
    command -v pacman >/dev/null || die "install the CUDA 13 toolkit first."
    echo "Installing the CUDA toolkit (about 6 GB on disk)..."
    sudo pacman -S --needed --noconfirm cuda
fi

# --- Basalt ---
if [ "$("$BASALT/bin/basalt" --version 2>/dev/null)" != "v$VERSION" ]; then
    pkg=basalt-v$VERSION-linux-x64
    mkdir -p "$(dirname "$BASALT")"
    tmp=$(mktemp -d "$BASALT.XXXXXX") # same disk: a finished install is moved into place at once
    trap 'rm -rf "$tmp"' EXIT
    curl -fL --progress-bar -o "$tmp/$pkg.tar.gz" \
        "https://github.com/jesdga95/basalt/releases/download/v$VERSION/$pkg.tar.gz"
    echo "$SHA256  $tmp/$pkg.tar.gz" | sha256sum -c --quiet || die "checksum mismatch, nothing installed."
    tar -xzf "$tmp/$pkg.tar.gz" -C "$tmp"
    if [ -e "$BASALT" ]; then
        old=$BASALT.old-$(date +%Y%m%d-%H%M%S)
        mv "$BASALT" "$old"
        echo "Previous Basalt kept in $old"
    fi
    mv "$tmp/$pkg" "$BASALT"
fi
(cd "$BASALT" && uv sync --frozen --quiet)

# --- Model ---
mkdir -p "$MODELS"
if [ ! -f "$MODELS/$file" ]; then
    free=$(df --output=avail -BG "$MODELS" | tail -1 | tr -dc 0-9)
    [ "$free" -gt $((${size%.*} + 5)) ] || die "$name needs $size GB and only $free GB are free."
    uv tool run --from huggingface-hub hf download "$repo" "$file" --local-dir "$MODELS"
fi

# --- Commands ---
# Written only after the download, so a failed run keeps the previous model working.
mkdir -p "$(dirname "$CONF")" ~/.config/fish/functions
read -ra flag_list <<<"$flags"
printf '%s\n' "$MODELS/$file" "${flag_list[@]}" >"$CONF"
cp "$HERE/fish/"*.fish ~/.config/fish/functions/

"$BASALT/bin/basalt" doctor "$MODELS/$file" || die "basalt doctor found the problem above."
echo "Local LLM ready: $name. Run ccl in fish to open Claude Code on it."
