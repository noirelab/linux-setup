#!/bin/bash
# save_profile.sh - Backs up your CURRENT system config into this repo

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG="$REPO_DIR/configs"

echo "Saving configuration to $REPO_DIR..."

# Excludes shared by every rsync call: build output, virtualenvs, vendored
# browsers and git metadata are all reinstallable and would bloat the repo.
EXCLUDES=(
    --exclude=node_modules/
    --exclude=.venv/
    --exclude=venv/
    --exclude=ms-playwright/
    --exclude=__pycache__/
    --exclude=.git/
    --exclude=.cache/
    --exclude='*.pyc'
    --exclude='*.log'
)

# sync <source-dir> <dest-dir> [extra rsync args...]
sync() {
    local src="$1" dest="$2"; shift 2
    [ -d "$src" ] || return 0
    mkdir -p "$dest"
    rsync -a --delete "${EXCLUDES[@]}" "$@" "$src/" "$dest/"
}

# --- 1. COMMON CONFIGS ---
echo "[+] Backing up Common Configs..."

sync ~/.config/kitty        "$CFG/common/kitty"        && echo "    - Kitty saved."
sync ~/.config/nvim         "$CFG/common/nvim"         && echo "    - Neovim saved."
# Local LLM functions are optional in setup.sh, so they live in common/local-llm.
LLM_FISH=(basalt-up basalt-vigia ccl claude-local)
LLM_EXCLUDES=("${LLM_FISH[@]/#/--exclude=}")
sync ~/.config/fish         "$CFG/common/fish" \
    "${LLM_EXCLUDES[@]/%/.fish}" --exclude='*.bak*' --exclude=completions/ \
    --exclude=printcli.fish --exclude=cc-intelligent-ui.fish --exclude=he.fish --exclude=tosend.fish \
    && echo "    - Fish (config, functions, conf.d, variables) saved."
for f in "${LLM_FISH[@]}"; do
    [ -f ~/.config/fish/functions/$f.fish ] && cp ~/.config/fish/functions/$f.fish "$CFG/common/local-llm/fish/"
done
[ -f ~/.bashrc ]     && cp ~/.bashrc     "$CFG/common/.bashrc"          && echo "    - .bashrc saved."
[ -f ~/.tmux.conf ]  && mkdir -p "$CFG/common/tmux" && cp ~/.tmux.conf "$CFG/common/tmux/tmux.conf" && echo "    - Tmux saved."
[ -f ~/Pictures/wallpaper.jpg ] && mkdir -p "$CFG/common/wallpapers" && cp ~/Pictures/wallpaper.jpg "$CFG/common/wallpapers/wallpaper.jpg" && echo "    - Wallpaper saved."
[ -f ~/Pictures/wallpaper-pb.jpg ] && cp ~/Pictures/wallpaper-pb.jpg "$CFG/common/wallpapers/wallpaper-pb.jpg" && echo "    - Wallpaper (preto e branco) saved."

# --- 2. CLAUDE CODE ---
echo "[+] Backing up Claude Code..."
CLAUDE_DST="$CFG/common/claude"
mkdir -p "$CLAUDE_DST/plugins"

# Global agent rules: ~/.agents holds AGENTS.md for Claude, Codex and
# Antigravity; ~/.claude/CLAUDE.md and ~/.gemini/config/AGENTS.md link to it.
# web-standards and security-standards live as skills in ~/.claude/skills/.
# memory/ is never saved: it is personal and this repo is public.
sync ~/.agents "$CFG/common/agents" --exclude=memory --exclude=skills \
    && echo "    - ~/.agents rules saved (memory excluded)."
rm -f "$CLAUDE_DST/CLAUDE.md"
# settings.local.json is intentionally NOT saved: machine-local and may hold secrets.
[ -f ~/.claude/settings.json ] && cp ~/.claude/settings.json "$CLAUDE_DST/settings.json"
sync ~/.claude/hooks    "$CLAUDE_DST/hooks"
sync ~/.claude/agents   "$CLAUDE_DST/agents"
sync ~/.claude/commands "$CLAUDE_DST/commands"
echo "    - settings.json, hooks, agents, commands saved."

# Skills: gstack and seo are huge upstream installs restored by their own
# installers (see external-skills.json), not vendored.
# synced/ is managed by Claude Code and is named after account ids: never saved.
sync ~/.claude/skills "$CLAUDE_DST/skills" --exclude=gstack/ --exclude=seo/ --exclude=synced/
echo "    - Claude skills saved ($(ls "$CLAUDE_DST/skills" 2>/dev/null | wc -l) skills, gstack/seo excluded)."
# Parked skills: kept out of ~/.claude/skills so they don't cost context every
# turn. Move one back to ~/.claude/skills to use it. Dangling links are skipped.
sync ~/.claude/skills-off "$CLAUDE_DST/skills-off" --safe-links --exclude=synced/
echo "    - Parked skills saved ($(ls "$CLAUDE_DST/skills-off" 2>/dev/null | wc -l) in skills-off)."

# Plugins: only the manifests. The 700M+ plugin cache is re-downloaded by
# `claude plugin install` on restore.
for f in installed_plugins.json known_marketplaces.json; do
    [ -f ~/.claude/plugins/$f ] && cp ~/.claude/plugins/$f "$CLAUDE_DST/plugins/$f"
done
echo "    - Claude plugin manifests saved ($(jq -r '.plugins | length' "$CLAUDE_DST/plugins/installed_plugins.json" 2>/dev/null) plugins)."

# Pin the externally-installed skills so setup.sh can clone the same revision.
if [ -d ~/.claude/skills/gstack/.git ]; then
    jq -n \
        --arg repo "$(git -C ~/.claude/skills/gstack remote get-url origin)" \
        --arg commit "$(git -C ~/.claude/skills/gstack rev-parse HEAD)" \
        --arg version "$(jq -r .version ~/.claude/skills/gstack/package.json 2>/dev/null)" \
        '{gstack: {repo: $repo, commit: $commit, version: $version, install: "git clone + bun install"}}' \
        > "$CLAUDE_DST/external-skills.json"
    echo "    - gstack pinned in external-skills.json."
fi

# --- 3. ANTIGRAVITY (agy) ---
echo "[+] Backing up Antigravity..."
# Rules and skills are symlinks to ~/.agents and ~/.claude/skills that
# setup.sh recreates; only the converted subagents and hooks.json are saved.
sync ~/.gemini/config/agents "$CFG/common/antigravity/agents" && echo "    - Antigravity subagents saved."
[ -f ~/.gemini/config/hooks.json ] && mkdir -p "$CFG/common/antigravity" && cp ~/.gemini/config/hooks.json "$CFG/common/antigravity/hooks.json" && echo "    - Antigravity hooks.json saved."

# --- 4. SYSTEMD USER UNITS ---
sync ~/.config/systemd/user "$CFG/common/systemd" --exclude='*.wants/'
echo "    - systemd user units saved."

# Acesso remoto: so o codigo. IPs, MAC e usuarios ficam em ~/.config/longe/config,
# que nunca e salvo (este repo e publico).
sync ~/longe "$CFG/arch/longe" && echo "    - longe (remote access) saved."

# --- 5. CUSTOM SCRIPTS (~/.local/bin, text only) ---
# The directory also holds ~200M of installed binaries (gh, uv, herdr...) and
# symlinks into other install roots. Only the scripts already in the repo are
# updated: to version a new one, copy it to configs/common/scripts by hand.
mkdir -p "$CFG/common/scripts"
for f in "$CFG/common/scripts"/*; do
    src=~/.local/bin/$(basename "$f")
    [ -f "$f" ] && [ -f "$src" ] && [ ! -L "$src" ] && cp "$src" "$f"
done
sync ~/.local/bin/services "$CFG/common/scripts/services"
echo "    - Custom scripts saved ($(ls "$CFG/common/scripts" | wc -l) entries)."

# --- 6. EXTRA APP CONFIGS (hand-tuned) ---
echo "[+] Backing up extra app configs..."

[ -f ~/.gitconfig ] && cp ~/.gitconfig "$CFG/common/.gitconfig" && echo "    - .gitconfig saved."
[ -f ~/.config/mimeapps.list ] && cp ~/.config/mimeapps.list "$CFG/common/mimeapps.list" && echo "    - Default-app MIME associations saved."
sync ~/.config/btop      "$CFG/common/btop"      && echo "    - btop saved."
sync ~/.config/alacritty "$CFG/common/alacritty" && echo "    - Alacritty saved."
# settings/ holds plugin credentials (the Spotify one has tokens): never saved.
sync ~/.config/opendeck  "$CFG/common/opendeck" --exclude=plugins/ --exclude=settings/ && echo "    - OpenDeck profiles saved."
# Audio: WirePlumber rules (Redragon headset soft-mixer + dither), EasyEffects
# input presets and settings (mic RNNoise), yt-dlp defaults (node runtime, mp4).
sync ~/.config/wireplumber/wireplumber.conf.d "$CFG/common/wireplumber/wireplumber.conf.d" && echo "    - WirePlumber rules saved."
sync ~/.local/share/easyeffects/input "$CFG/common/easyeffects/input" && echo "    - EasyEffects input presets saved."
[ -f ~/.config/easyeffects/db/easyeffectsrc ] && mkdir -p "$CFG/common/easyeffects/db" \
    && cp ~/.config/easyeffects/db/easyeffectsrc "$CFG/common/easyeffects/db/easyeffectsrc" && echo "    - EasyEffects settings saved."
# yt-dlp config is where credentials usually go; never copy it to the public repo if it has any
if [ -f ~/.config/yt-dlp/config ]; then
    if grep -qiE -- '^\s*(-u|-p|--username|--password|--video-password|--ap-username|--ap-password|--netrc|--cookies|--proxy|--add-header)\b' ~/.config/yt-dlp/config; then
        echo "    - yt-dlp config SKIPPED: it holds credentials."
    else
        mkdir -p "$CFG/common/yt-dlp" && cp ~/.config/yt-dlp/config "$CFG/common/yt-dlp/config" && echo "    - yt-dlp config saved."
    fi
fi
[ -f ~/.codex/config.toml ] && mkdir -p "$CFG/common/codex" && cp ~/.codex/config.toml "$CFG/common/codex/config.toml" && echo "    - Codex config saved."

# VS Code: only the hand-edited files. The rest of User/ is machine state
# (globalStorage, workspaceStorage, History) and would be huge.
mkdir -p "$CFG/common/vscode/User/snippets"
for f in settings.json keybindings.json mcp.json; do
    [ -f ~/.config/Code/User/$f ] && cp ~/.config/Code/User/$f "$CFG/common/vscode/User/$f"
done
[ -d ~/.config/Code/User/snippets ] && cp ~/.config/Code/User/snippets/*.json "$CFG/common/vscode/User/snippets/" 2>/dev/null
echo "    - VS Code (settings, keybindings, mcp, snippets) saved."

# Deliberately NOT saved (machine-local secrets): ~/.config/rclone/rclone.conf
# (cloud credentials), ~/.config/gcloud, ~/.config/kdeconnect, ~/.codex/auth.json,
# browser profiles.

# --- 7. OS SPECIFIC ---
if [ -f /etc/arch-release ] || [ -f /etc/cachyos-release ]; then
    echo "[+] Arch/CachyOS Detected - Saving desktop specific files..."

    # hyprland.conf + source/*.conf are the dead .conf provider (hyprctl
    # systeminfo reports configProvider: lua). Only the Lua tree is live.
    sync ~/.config/hypr     "$CFG/arch/hypr" --exclude=source/ --exclude=hyprland.conf \
        && echo "    - Hyprland (Lua config) saved."
    sync ~/.config/noctalia "$CFG/arch/noctalia" --exclude=agy-oauth.json --exclude='gcal.urls*' && echo "    - Noctalia (config + plugins) saved."
    sync ~/.config/rofi     "$CFG/arch/rofi"     && echo "    - Rofi saved."
    sync ~/.config/walker   "$CFG/arch/walker"   && echo "    - Walker (theme nava) saved."
    sync ~/.config/dunst    "$CFG/arch/dunst"    && echo "    - Dunst saved."
    sync ~/.config/gtk-3.0  "$CFG/arch/gtk-3.0"  && echo "    - GTK config saved."
    sync ~/.config/uwsm     "$CFG/arch/uwsm"     && echo "    - UWSM env saved."
    sync ~/.config/xkb      "$CFG/arch/xkb"      && echo "    - XKB layouts saved."
    [ -f /etc/systemd/system/teclado-cor.service ] && mkdir -p "$CFG/arch/teclado-cor" && cp /etc/systemd/system/teclado-cor.service "$CFG/arch/teclado-cor/" && echo "    - Keyboard backlight unit saved."
    [ -f /etc/systemd/system/placa-luz.service ] && mkdir -p "$CFG/arch/placa-luz" && cp /etc/systemd/system/placa-luz.service "$CFG/arch/placa-luz/" && echo "    - Motherboard LED unit saved."

    if [ -d /usr/share/sddm/themes/custom ]; then
        mkdir -p "$CFG/arch/sddm"
        sudo cp -r /usr/share/sddm/themes/custom/* "$CFG/arch/sddm/" 2>/dev/null
        sudo chown -R "$USER:$USER" "$CFG/arch/sddm" 2>/dev/null
        echo "    - SDDM theme saved."
    fi
fi

echo "-------------------------------------------"
echo "Backup complete! Review 'git status' before pushing."
