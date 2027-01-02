#!/bin/bash

# --- COLORS & VARS ---
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
DISTRO=""

# --- HELPER FUNCTIONS ---

confirm() {
    while true; do
        read -p "$(echo -e ${YELLOW}"$1 (y/n): "${NC})" yn
        case $yn in
            [Yy]* ) return 0;;
            [Nn]* ) return 1;;
            * ) echo "Please answer yes or no.";;
        esac
    done
}

detect_os() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        # DEBUG: Uncomment the next line if it still fails to see what your system reports
        # echo "DEBUG: ID=$ID, ID_LIKE=$ID_LIKE"

        # Added explicit check for "cachyos"
        if [[ "$ID" == "arch" || "$ID" == "cachyos" || "$ID_LIKE" == *"arch"* ]]; then
            DISTRO="arch"
        elif [[ "$ID" == "debian" || "$ID" == "linuxmint" || "$ID_LIKE" == *"debian"* || "$ID_LIKE" == *"ubuntu"* ]]; then
            DISTRO="debian"
        fi
    fi

    if [ -z "$DISTRO" ]; then
        echo -e "${RED}Error: Unsupported OS. Detected ID: $ID${NC}"
        exit 1
    fi
    echo -e "${BLUE}=== Detected OS: $DISTRO ($ID) ===${NC}"
}

install_aur() {
    # Arch Helper Function
    if command -v paru &> /dev/null; then
        paru -S --noconfirm "$1"
    elif command -v yay &> /dev/null; then
        yay -S --noconfirm "$1"
    else
        echo -e "${YELLOW}No AUR helper found. Installing yay...${NC}"
        sudo pacman -S --needed --noconfirm git base-devel
        git clone https://aur.archlinux.org/yay.git /tmp/yay
        cd /tmp/yay && makepkg -si --noconfirm
        cd "$SCRIPT_DIR"
        yay -S --noconfirm "$1"
    fi
}

# --- SHORTCUT HELPER (DEBIAN/MINT ONLY) ---
set_gnome_shortcut() {
    local name="$1"
    local command="$2"
    local binding="$3"
    local index="$4"

    if gsettings list-schemas | grep -q "org.cinnamon.desktop.keybindings"; then
        SCHEMA="org.cinnamon.desktop.keybindings.custom-keybinding"
        PATH_PREFIX="/org/cinnamon/desktop/keybindings/custom-keybindings/custom${index}/"
    else
        SCHEMA="org.gnome.settings-daemon.plugins.media-keys.custom-keybinding"
        PATH_PREFIX="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom${index}/"
    fi

    gsettings set "$SCHEMA:$PATH_PREFIX" name "$name"
    gsettings set "$SCHEMA:$PATH_PREFIX" command "$command"
    gsettings set "$SCHEMA:$PATH_PREFIX" binding "['$binding']"
    echo "    -> Set '$name' to '$binding'"
}

update_shortcut_list() {
    local count="$1"
    local list_string="["
    for ((i=0; i<count; i++)); do
        if [ "$i" -gt 0 ]; then list_string+=", "; fi
        if gsettings list-schemas | grep -q "org.cinnamon.desktop.keybindings"; then
             list_string+="'custom${i}'"
        else
             list_string+="'/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom${i}/'"
        fi
    done
    list_string+="]"

    if gsettings list-schemas | grep -q "org.cinnamon.desktop.keybindings"; then
        gsettings set org.cinnamon.desktop.keybindings custom-list "$list_string"
    else
        gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "$list_string"
    fi
}

# ==============================================================================
# --- MAIN LOGIC ---
# ==============================================================================

detect_os

# Desktop or notebook: decides which files of configs/machines are deployed
source "$SCRIPT_DIR/machine.sh"
if [ "$DISTRO" == "arch" ] && ! machine_name >/dev/null; then
    machine_choose
fi

# --- 1. SYSTEM UPDATE & TOOLS ---
if confirm "Update System & Install Build Tools?"; then
    echo -e "${GREEN}[+] Updating System...${NC}"
    if [ "$DISTRO" == "arch" ]; then
        sudo pacman -Syu --noconfirm
        sudo pacman -S --needed --noconfirm base-devel git wget curl rsync
        sudo pacman -S --needed --noconfirm grim slurp wl-clipboard tesseract tesseract-data-por brightnessctl playerctl
    else
        sudo apt update && sudo apt upgrade -y
        sudo apt install -y curl wget git build-essential
    fi
fi

if confirm "Install gaming packages and optimizations?"; then
    echo -e "${GREEN}[+] Installing Gaming Packages...${NC}"
    if [ "$DISTRO" == "arch" ]; then
        sudo pacman -S cachyos-gaming-meta cachyos-gaming-applications
    else
        sudo apt install -y steam lutris mangohud
    fi
fi

# --- 2. TERMINAL & SHELL (Common) ---
if confirm "Install Kitty & Nerd Fonts?"; then
    echo -e "${GREEN}[+] Installing Terminal Essentials...${NC}"

    # Install Packages
    if [ "$DISTRO" == "arch" ]; then
        sudo pacman -S --noconfirm kitty ttf-firacode-nerd ttf-jetbrains-mono-nerd
    else
        sudo apt install -y kitty
        # Fonts manual install for Debian
        mkdir -p ~/.local/share/fonts
        if [ ! -f ~/.local/share/fonts/FiraCodeNerdFont-Regular.ttf ]; then
            wget -qO /tmp/FiraCode.zip https://github.com/ryanoasis/nerd-fonts/releases/download/v3.1.1/FiraCode.zip
            unzip -o /tmp/FiraCode.zip -d ~/.local/share/fonts
            fc-cache -fv
        fi
    fi

    # Configs (Shared)
    echo -e "${GREEN}[+] Deploying Kitty Config...${NC}"
    mkdir -p ~/.config/kitty
    cp -r "$SCRIPT_DIR/configs/common/kitty/"* ~/.config/kitty/ 2>/dev/null

    # Deploy Fish (config, functions, conf.d, variables)
    if [ -d "$SCRIPT_DIR/configs/common/fish" ]; then
        mkdir -p ~/.config/fish
        cp -r "$SCRIPT_DIR/configs/common/fish/"* ~/.config/fish/ 2>/dev/null
        echo "    - Fish config, functions and conf.d deployed."
    fi

    # Deploy custom scripts (~/.local/bin)
    if [ -d "$SCRIPT_DIR/configs/common/scripts" ]; then
        mkdir -p ~/.local/bin
        cp -r "$SCRIPT_DIR/configs/common/scripts/"* ~/.local/bin/ 2>/dev/null
        chmod +x ~/.local/bin/* 2>/dev/null
        echo "    - Custom scripts deployed."
    fi

    # Notification sound used by nava-notifyd
    if [ -d "$SCRIPT_DIR/configs/common/sounds" ]; then
        mkdir -p ~/.local/share/sounds
        cp -r "$SCRIPT_DIR/configs/common/sounds/"* ~/.local/share/sounds/
        echo "    - Notification sounds deployed."
    fi

    # yt-dlp: [default] brings yt-dlp-ejs, which solves YouTube's JS challenge
    # with node (see configs/common/yt-dlp/config; it defaults to mp4 in ~/Downloads)
    if command -v uv >/dev/null; then
        # the config uses options only recent yt-dlp knows: copy it only after the install works
        if uv tool install --force "yt-dlp[default]" >/dev/null; then
            mkdir -p ~/.config/yt-dlp
            cp "$SCRIPT_DIR/configs/common/yt-dlp/config" ~/.config/yt-dlp/config
            echo "    - yt-dlp installed."
        else
            echo -e "${YELLOW}yt-dlp install failed, config not copied${NC}"
        fi
    fi

    # Deploy wallpaper (awww, Hyprlock and SDDM all read ~/Pictures/wallpaper.jpg)
    if [ -f "$SCRIPT_DIR/configs/common/wallpapers/wallpaper.jpg" ]; then
        mkdir -p ~/Pictures
        cp "$SCRIPT_DIR/configs/common/wallpapers/wallpaper.jpg" ~/Pictures/wallpaper.jpg
        echo "    - Wallpaper deployed to ~/Pictures/wallpaper.jpg"
    fi
    # Black and white wallpaper shared by both Nava themes (azul, brasa)
    if [ -f "$SCRIPT_DIR/configs/common/wallpapers/wallpaper-pb.jpg" ]; then
        mkdir -p ~/Pictures
        cp "$SCRIPT_DIR/configs/common/wallpapers/wallpaper-pb.jpg" ~/Pictures/wallpaper-pb.jpg
        echo "    - B&W wallpaper deployed to ~/Pictures/wallpaper-pb.jpg"
    fi

    # Deploy tmux
    if [ -f "$SCRIPT_DIR/configs/common/tmux/tmux.conf" ]; then
        cp "$SCRIPT_DIR/configs/common/tmux/tmux.conf" ~/.tmux.conf
        echo "    - Tmux config deployed."
    fi
fi

# --- 2.4 EDITOR (Neovim) ---
# The config uses the built-in plugin manager (vim.pack) and vim.ui.img (Neovim 0.13+), so only
# Arch gets it: the apt package is too old.
if [ "$DISTRO" == "arch" ] && confirm "Install Neovim (config, plugins and Java highlighting)?"; then
    echo -e "${GREEN}[+] Installing Neovim...${NC}"
    sudo pacman -S --needed --noconfirm neovim poppler imagemagick chromium file tree-sitter-cli base-devel git wl-clipboard python jdk21-openjdk
    mkdir -p ~/.config/nvim
    cp -r "$SCRIPT_DIR/configs/common/nvim/." ~/.config/nvim/
    echo "    - Config deployed. Plugins are downloaded on the first run of nvim."
fi

# --- 2.5 TERMINAL TOOLS (Tmux) ---
if confirm "Install Tmux?"; then
    echo -e "${GREEN}[+] Installing Tmux...${NC}"
    if [ "$DISTRO" == "arch" ]; then
        sudo pacman -S --noconfirm tmux
    else
        sudo apt install -y tmux
    fi

    if [ -f "$SCRIPT_DIR/configs/common/tmux/tmux.conf" ]; then
        cp "$SCRIPT_DIR/configs/common/tmux/tmux.conf" ~/.tmux.conf
        echo "    - Tmux config deployed."
    fi
fi

# --- 3. APPLICATIONS ---
if confirm "Install Applications (Code, Spotify, Discord, Firefox)?"; then
    echo -e "${GREEN}[+] Installing Apps...${NC}"

    if [ "$DISTRO" == "arch" ]; then
        sudo pacman -S --noconfirm firefox discord nemo nemo-fileroller file-roller
        install_aur "visual-studio-code-bin"
        install_aur "spotify"
    else
        # Debian/Ubuntu Logic
        sudo apt install -y firefox nemo nemo-fileroller file-roller

        # VS Code Repo
        if ! command -v code &> /dev/null; then
             wget -qO- https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > packages.microsoft.gpg
             sudo install -D -o root -g root -m 644 packages.microsoft.gpg /etc/apt/keyrings/packages.microsoft.gpg
             sudo sh -c 'echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" > /etc/apt/sources.list.d/vscode.list'
             rm packages.microsoft.gpg
             sudo apt update && sudo apt install -y code
        fi

        # Spotify Repo
        if ! command -v spotify &> /dev/null; then
             curl -sS https://download.spotify.com/debian/pubkey_6224F9NNa.gpg | sudo gpg --dearmor --yes -o /etc/apt/trusted.gpg.d/spotify.gpg
             echo "deb http://repository.spotify.com stable non-free" | sudo tee /etc/apt/sources.list.d/spotify.list
             sudo apt update && sudo apt install -y spotify-client
        fi

        # Discord
        if ! command -v discord &> /dev/null; then
            wget -O /tmp/discord.deb "https://discord.com/api/download?platform=linux&format=deb"
            sudo dpkg -i /tmp/discord.deb
            sudo apt install -f -y
        fi
    fi
fi

# --- 3.7 CLAUDE CODE ---
if confirm "Install/restore Claude Code config (skills, plugins, hooks)?"; then
    echo -e "${GREEN}[+] Restoring Claude Code...${NC}"
    CLAUDE_SRC="$SCRIPT_DIR/configs/common/claude"

    if ! command -v claude &> /dev/null; then
        echo -e "${YELLOW}Claude Code not found. Installing...${NC}"
        curl -fsSL https://claude.ai/install.sh | bash
    fi

    mkdir -p ~/.claude/skills ~/.claude/hooks

    # Global agent rules: one AGENTS.md in ~/.agents, linked into every agent.
    # Memory lives in ~/.agents/memory (settings.json autoMemoryDirectory) and
    # is not versioned; copy it from the old machine if you want it back.
    AGENTS_SRC="$SCRIPT_DIR/configs/common/agents"
    if [ -d "$AGENTS_SRC" ]; then
        mkdir -p ~/.agents/memory ~/.agents/skills ~/.codex ~/.gemini/config
        cp "$AGENTS_SRC/"*.md ~/.agents/
        for link in ~/.claude/CLAUDE.md ~/.codex/AGENTS.md ~/.gemini/config/AGENTS.md ~/.gemini/AGENTS.md; do
            # keep a hand-written file instead of silently replacing it
            [ -f "$link" ] && [ ! -L "$link" ] && mv "$link" "$link.bak" && echo "    - $link moved to $link.bak"
            ln -sfn ~/.agents/AGENTS.md "$link"
        done
        if [ ! -f ~/.agents/memory/MEMORY.md ]; then
            cat <<'EOF' > ~/.agents/memory/MEMORY.md
# Memória

Índice de memórias compartilhado entre Claude Code, Codex e Antigravity.

## Regras para salvar

- Um fato por arquivo em `~/.agents/memory/`, nome em kebab-case. Memória de projeto começa com o nome do projeto (`projeto-...`).
- Formato:
  ```markdown
  ---
  name: <igual ao nome do arquivo, sem .md>
  description: <uma linha, usada para decidir se é relevante>
  metadata:
    type: user | feedback | project | reference
  ---
  <o fato. Em feedback e project, terminar com **Why:** e **How to apply:**.
  Links para outras memórias com [[nome]].>
  ```
- Depois de criar, adicionar uma linha na seção certa abaixo: `- [nome](nome.md): gancho curto`.
- Salvar: preferências e correções (com o porquê), decisões de projeto fora do código, onde as coisas ficam, armadilhas que custaram tempo.
- Não salvar: o que o repo ou o git já registram, detalhes só de uma conversa, segredos (nunca).
- Antes de criar, procurar se já existe e atualizar em vez de duplicar. Datas sempre absolutas. Apagar memória que ficou errada.
EOF
        fi
        echo "    - ~/.agents rules linked into Claude, Codex and Antigravity."
    fi
    [ -f "$CLAUDE_SRC/settings.json" ] && cp "$CLAUDE_SRC/settings.json" ~/.claude/settings.json
    for d in hooks agents commands skills skills-off; do
        [ -d "$CLAUDE_SRC/$d" ] && mkdir -p ~/.claude/$d && cp -r "$CLAUDE_SRC/$d/"* ~/.claude/$d/ 2>/dev/null
    done
    chmod +x ~/.claude/hooks/* 2>/dev/null
    echo "    - Skills, hooks, agents, commands and settings deployed."
    # Desktop notifications come from the Stop/Notification hooks (claude-notify);
    # the built-in one only fires after ~60 s idle, so it is turned off.
    # cat > keeps the file's mode; run with Claude Code closed, it rewrites this file.
    if [ -f ~/.claude.json ] && command -v jq &> /dev/null; then
        t=$(mktemp)
        jq '.preferredNotifChannel="notifications_disabled"' ~/.claude.json > "$t" && cat "$t" > ~/.claude.json
        rm -f "$t"
    fi

    # Plugins: re-add marketplaces, then install only the plugins that
    # settings.json enables (disabled ones stay uninstalled on a new machine).
    if command -v jq &> /dev/null && [ -f "$CLAUDE_SRC/plugins/known_marketplaces.json" ] && [ -f "$CLAUDE_SRC/settings.json" ]; then
        jq -r 'to_entries[] | select(.value.source.source == "github") | .value.source.repo' \
            "$CLAUDE_SRC/plugins/known_marketplaces.json" | while read -r repo; do
            claude plugin marketplace add "$repo" 2>/dev/null && echo "    - marketplace: $repo"
        done
        jq -r '.enabledPlugins // {} | to_entries[] | select(.value == true) | .key' \
            "$CLAUDE_SRC/settings.json" | while read -r plugin; do
            claude plugin install "$plugin" --scope user 2>/dev/null && echo "    - plugin: $plugin"
        done
    else
        echo -e "${YELLOW}    ! jq missing or no plugin manifest. Skipping plugin restore.${NC}"
    fi

    # Telegram (/tg skill). The channel plugin must stay disabled in normal sessions:
    # its server runs in every session where it is enabled and kills the previous
    # bot, so any new window would steal the bot from the Telegram session. The
    # install above enables it, so turn it back off; handoff.sh enables it only for
    # the tmux claude-tg session. The bot token is never versioned.
    if [ -d ~/.claude/skills/tg ]; then
        command -v bun &> /dev/null || curl -fsSL https://bun.sh/install | bash
        env -u CLAUDE_CONFIG_DIR claude plugin disable telegram@claude-plugins-official --scope user >/dev/null 2>&1
        [ -f ~/.claude/channels/telegram/.env ] || echo -e "${YELLOW}    ! Telegram: run install -m 600 /dev/null /dev/shm/telegram-token.txt, paste the bot token there with nano and run ~/.claude/skills/tg/set-token.sh${NC}"
        echo "    - Telegram /tg skill ready (plugin enabled only in the claude-tg session)."
    fi

    # web-standards lives in its own private repo. Cloned before the links below.
    if [ ! -e ~/.claude/skills/web-standards ]; then
        if command -v gh &> /dev/null && gh auth status &> /dev/null \
            && gh repo clone noirelab/web-standards ~/.claude/skills/web-standards -- -q; then
            echo "    - web-standards skill cloned."
        else
            echo -e "${YELLOW}    ! web-standards not installed (private repo): run gh auth login and then this setup again.${NC}"
        fi
    fi

    # Antigravity (agy) & shared skills: AGENTS.md is linked above; skills are
    # linked one by one from ~/.claude/skills (same SKILL.md format; synced/
    # and the gstack router are Claude-only); subagents are the reviewers
    # converted to agy's format (read_file/run_command tools, model inherit).
    mkdir -p ~/.gemini/config/skills ~/.gemini/config/agents ~/.agents/skills
    find ~/.gemini/config/skills -maxdepth 1 -xtype l -delete
    find ~/.agents/skills -maxdepth 1 -xtype l -delete
    for s in ~/.claude/skills/*/; do
        n=$(basename -- "$s")
        case "$n" in synced|gstack) continue ;; esac
        if [ -f "$s/SKILL.md" ]; then
            ln -sfn -- "${s%/}" ~/.gemini/config/skills/"$n"
            # Expose non-symlinked skills (like web-standards, security-standards)
            # in ~/.agents/skills too so Antigravity and Codex discover them.
            [ ! -L "${s%/}" ] && [ ! -e ~/.agents/skills/"$n" ] && ln -sfn -- "${s%/}" ~/.agents/skills/"$n"
        fi
    done
    [ -d "$SCRIPT_DIR/configs/common/antigravity/agents" ] \
        && cp "$SCRIPT_DIR/configs/common/antigravity/agents/"*.md ~/.gemini/config/agents/
    # Stop hook: desktop notification when a turn ends (agy-notify-stop)
    [ -f "$SCRIPT_DIR/configs/common/antigravity/hooks.json" ] \
        && cp "$SCRIPT_DIR/configs/common/antigravity/hooks.json" ~/.gemini/config/hooks.json
    echo "    - Antigravity: skills linked, subagents deployed."

    # gstack lives in its own git repo (too large to vendor here).
    GSTACK_JSON="$CLAUDE_SRC/external-skills.json"
    if [ -f "$GSTACK_JSON" ] && [ ! -d ~/.claude/skills/gstack ] && command -v jq &> /dev/null; then
        if confirm "  Clone gstack skill (~1.6G after install)?"; then
            git clone "$(jq -r .gstack.repo "$GSTACK_JSON")" ~/.claude/skills/gstack
            git -C ~/.claude/skills/gstack checkout "$(jq -r .gstack.commit "$GSTACK_JSON")" 2>/dev/null
            command -v bun &> /dev/null && (cd ~/.claude/skills/gstack && bun install)
            echo "    - gstack cloned. Run /gstack-upgrade later to move to latest."
        fi
    fi
fi

# --- 3.75 LOCAL LLM ---
# Optional: Claude Code on a local model (Basalt server, fish function ccl). Shows
# the models that fit this GPU and RAM and downloads the chosen one (14 to 34 GB).
if confirm "Configure a local LLM for Claude Code (needs an NVIDIA RTX 50 card)?"; then
    bash "$SCRIPT_DIR/configs/common/local-llm/install.sh" \
        || echo -e "${YELLOW}    ! Local LLM not configured, see the message above.${NC}"
fi

# --- 3.8 CLAUDE PREVIEW ---
# Live preview of documents, diagrams and sites in a kitty split next to Claude
# Code. Runs after 3.7 because that one overwrites settings.json, and install.sh
# adds the hook back. Rerunning updates it: pull, then install.sh (idempotent).
if confirm "Install/update claude-preview (previews next to Claude Code in kitty)?"; then
    if [ "$DISTRO" == "arch" ]; then
        # libreoffice-fresh and -still conflict; keep whichever is already there
        command -v soffice >/dev/null || sudo pacman -S --needed --noconfirm libreoffice-fresh
        sudo pacman -S --needed --noconfirm jq curl poppler imagemagick librsvg firefox python-markdown graphviz
    else
        sudo apt install -y jq curl poppler-utils libreoffice imagemagick librsvg2-bin firefox python3-markdown graphviz
    fi
    if [ -d ~/claude-preview/.git ]; then
        git -C ~/claude-preview pull --ff-only || echo -e "${YELLOW}claude-preview: local changes or diverged branch, pull skipped${NC}"
    else
        git clone https://github.com/noirelab/claude-preview.git ~/claude-preview
    fi
    if [ -d ~/claude-preview/.git ]; then
        ~/claude-preview/install.sh
        # Mermaid diagrams: mermaid-cli on the system Chromium, not a second downloaded one
        if ! command -v mmdc >/dev/null && command -v npm >/dev/null && command -v chromium >/dev/null; then
            PUPPETEER_SKIP_DOWNLOAD=1 npm i -g @mermaid-js/mermaid-cli
        fi
        echo "    - claude-preview at $(git -C ~/claude-preview log --oneline -1)"
    fi
fi

# --- 3.9 CLAUDE HOP ---
# Shortcut (ctrl+shift+o) in kitty to jump to the commands and paths of the Claude
# Code conversation. Same flow as 3.8: pull, then install.sh (idempotent).
if confirm "Install/update claude-hop (jump to commands and paths of a Claude Code conversation)?"; then
    if [ "$DISTRO" == "arch" ]; then
        sudo pacman -S --needed --noconfirm jq fzf python wl-clipboard
    else
        sudo apt install -y jq fzf python3 wl-clipboard
    fi
    if [ -d ~/claude-hop/.git ]; then
        git -C ~/claude-hop pull --ff-only || echo -e "${YELLOW}claude-hop: local changes or diverged branch, pull skipped${NC}"
    else
        git clone https://github.com/noirelab/claude-hop.git ~/claude-hop
    fi
    if [ -d ~/claude-hop/.git ]; then
        ~/claude-hop/install.sh
        echo "    - claude-hop at $(git -C ~/claude-hop log --oneline -1)"
    fi
fi

# --- 3.10 NOTCH (notebook only) ---
# Top bar of the notebook, in place of the Noctalia one. Started by hypr/config/autostart.lua
# where machine.lua has notch = true.
if [ "$DISTRO" == "arch" ] && [ "$(machine_name)" == "notebook" ] && confirm "Install/update notch (top bar of the notebook)?"; then
    sudo pacman -S --needed --noconfirm gtk4 gtk4-layer-shell
    # rustup and the rust package conflict; keep whichever is already there
    command -v cargo >/dev/null || sudo pacman -S --needed --noconfirm rust
    if [ -d ~/notch/.git ]; then
        git -C ~/notch pull --ff-only || echo -e "${YELLOW}notch: local changes or diverged branch, pull skipped${NC}"
    else
        git clone https://github.com/noirelab/notch.git ~/notch
    fi
    if [ -d ~/notch/.git ] && cargo build --release --locked --manifest-path ~/notch/Cargo.toml; then
        mkdir -p ~/.config/systemd/user
        ln -sfn ~/notch/notch.service ~/.config/systemd/user/notch.service
        systemctl --user daemon-reload 2>/dev/null || true
        # only if already running: on a fresh install the Hyprland autostart starts it
        systemctl --user try-restart notch.service 2>/dev/null || true
        echo "    - notch at $(git -C ~/notch log --oneline -1)"
    fi
fi

# --- 4. DEV TOOLS (Docker, Nvidia, Conda) ---
if confirm "Install Dev Tools (Docker, Nvidia Toolkit, Miniconda)?"; then

    # Docker
    if [ "$DISTRO" == "arch" ]; then
        sudo pacman -S --noconfirm docker docker-compose nvidia-container-toolkit
        # Socket activation: dockerd (and containerd) start on the first `docker` command, not at boot.
        sudo systemctl disable docker.service 2>/dev/null || true
        sudo systemctl enable docker.socket
        sudo nvidia-ctk runtime configure --runtime=docker
        sudo systemctl try-restart docker.service
        sudo usermod -aG docker $USER
    else
        # Simple Ubuntu Docker install
        sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin nvidia-container-toolkit
        sudo usermod -aG docker $USER
    fi

    # Miniconda (Shared)
    if [ ! -d ~/miniconda3 ]; then
        wget https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-x86_64.sh -O ~/miniconda3_install.sh
        bash ~/miniconda3_install.sh -b -u -p ~/miniconda3
        rm ~/miniconda3_install.sh
        ~/miniconda3/bin/conda init bash
        # No `conda init fish`: configs/common/fish/config.fish loads conda lazily
        # (the hook cost ~1.4 s on every new terminal).
    fi
fi

# --- 4b. BOOT (Arch) ---
if [ "$DISTRO" == "arch" ] && confirm "Skip waiting for network at boot (NetworkManager-wait-online, ~6 s)?"; then
    sudo systemctl disable NetworkManager-wait-online.service
fi

# --- 4c. PACMAN CACHE (Arch) ---
# Weekly paccache run, keeps the last 3 versions of each package (cache had grown to 19 GB).
if [ "$DISTRO" == "arch" ]; then
    sudo pacman -S --needed --noconfirm pacman-contrib
    sudo systemctl enable --now paccache.timer
fi

# --- 5. CONFIGURATION & SHORTCUTS (The Split Logic) ---
echo -e "${BLUE}=== Configuring Desktop Environment ===${NC}"

if [ "$DISTRO" == "arch" ]; then
    # --- ARCH / HYPRLAND PATH ---
    if confirm "Deploy Hyprland & Noctalia Configs?"; then
        echo -e "${GREEN}[+] Copying Arch Configs...${NC}"

        # Install Hyprland Basics if missing
        sudo pacman -S --noconfirm hyprland rofi dunst polkit-kde-agent hyprlock hyprpicker socat
        sudo pacman -S --noconfirm pipewire pipewire-pulse pipewire-alsa wireplumber nvtop btop wl-clipboard ydotool

        # Noctalia is the current bar/shell (Waybar is kept only as a fallback)
        install_aur "noctalia"
        install_aur "awww"

        # Walker is the SUPER+Space launcher. Elephant and its apps plugin must be
        # built from source together: elephant-bin uses a different Go and the
        # plugin then fails to load, so every search returns nothing.
        install_aur "walker"
        install_aur "elephant"
        install_aur "elephant-desktopapplications"

        # OpenLogi (MX Master 4 remapping). The gesture button runs media-toggle
        # (pauses everything playing, else resumes the latest player). The agent
        # rewrites config.toml, so the repo copy only seeds a fresh install.
        install_aur "openlogi"
        mkdir -p ~/.config/openlogi
        # The seed is keyed by device serial: it needs the mouse online (openlogi list).
        if [ ! -f ~/.config/openlogi/config.toml ]; then
            OL_SERIAL=$(openlogi list 2>/dev/null | grep -o 'serial=[0-9A-Za-z]*' | head -1 | cut -d= -f2 | tr 'A-Z' 'a-z')
            if [ -n "$OL_SERIAL" ]; then
                sed "s/__SERIAL__/$OL_SERIAL/" "$SCRIPT_DIR/configs/common/openlogi/config.toml" > ~/.config/openlogi/config.toml
            else
                echo -e "${YELLOW}    - OpenLogi: mouse not found, skipping config seed (rerun with the mouse connected).${NC}"
            fi
        fi

        # Hub calendar reads Google Calendar through its secret iCal address
        # (~/.config/noctalia/gcal.urls, one per line, created by hand)
        sudo pacman -S --needed --noconfirm python-recurring-ical-events

        # nava-notifyd (notification daemon, started from autostart.lua)
        sudo pacman -S --needed --noconfirm gtk4 gtk4-layer-shell python-gobject

        # Inter is the UI font for Noctalia and GTK
        sudo pacman -S --noconfirm inter-font
        gsettings set org.gnome.desktop.interface font-name 'Inter 10.5' 2>/dev/null || true

        # macOS-style icons (WhiteSur dark) and cursor, installed per user
        if [ ! -d ~/.local/share/icons/WhiteSur-dark ]; then
            git clone -q --depth 1 https://github.com/vinceliuice/WhiteSur-icon-theme.git /tmp/whitesur-icons
            bash /tmp/whitesur-icons/install.sh -d ~/.local/share/icons -t default
        fi
        if [ ! -d ~/.local/share/icons/macOS ]; then
            mkdir -p /tmp/apple-cursor
            curl -fsSL https://github.com/ful1e5/apple_cursor/releases/download/v2.0.1/macOS.tar.xz | tar -xJ -C /tmp/apple-cursor
            cp -a /tmp/apple-cursor/macOS ~/.local/share/icons/
        fi
        # Obsidiana: WhiteSur folders and file types only, so apps keep their own icons
        O=~/.local/share/icons/Obsidiana; W=~/.local/share/icons/WhiteSur-dark
        mkdir -p "$O/apps/scalable"
        cp "$SCRIPT_DIR/configs/common/icons/Obsidiana/index.theme" "$O/"
        for d in places places@2x mimes mimes@2x; do ln -sfn "$(realpath "$W/$d")" "$O/$d"; done
        for n in nemo system-file-manager org.gnome.Nautilus; do ln -sfn "$(realpath "$W/places/scalable/folder.svg")" "$O/apps/scalable/$n.svg"; done
        gsettings set org.gnome.desktop.interface icon-theme 'Obsidiana' 2>/dev/null || true
        gsettings set org.gnome.desktop.interface cursor-theme 'macOS' 2>/dev/null || true
        gsettings set org.nemo.window-state start-with-menu-bar false 2>/dev/null || true

        # Copy Configs
        mkdir -p ~/.config/hypr ~/.config/noctalia ~/.config/rofi ~/.config/dunst ~/.config/walker ~/.config/xkb
        # xkb first: hypr/config/inputs.lua uses the custom "bransi" layout
        cp -r "$SCRIPT_DIR/configs/arch/xkb/"*      ~/.config/xkb/ 2>/dev/null
        cp -r "$SCRIPT_DIR/configs/arch/rofi/"*     ~/.config/rofi/ 2>/dev/null
        cp -r "$SCRIPT_DIR/configs/arch/dunst/"*    ~/.config/dunst/ 2>/dev/null
        cp -r "$SCRIPT_DIR/configs/arch/walker/"*   ~/.config/walker/ 2>/dev/null
        # Hyprland, UWSM and Noctalia, plus the files of this machine (keeps a backup)
        if machine_apply; then
            machine_theme
            echo "    - Hyprland + Noctalia configs deployed."
        else
            echo -e "${RED}    ! Hyprland + Noctalia configs NOT fully deployed, see the error above.${NC}"
        fi
        # the unit is WantedBy graphical-session.target, which Hyprland without UWSM
        # never reaches; hypr/config/autostart.lua starts it on login instead
        elephant service enable 2>/dev/null || true

        # dunst is D-Bus activated and wins the race for org.freedesktop.Notifications
        # at login, which silently disables Noctalia's own notifications.
        systemctl --user mask dunst.service 2>/dev/null || true

        echo "      Keybinds: ~/.config/hypr/config/binds.lua"
        echo "      Noctalia bar + plugins: ~/.config/noctalia/"
    fi

    # systemd user units (chico, awww-daemon, ydotool) referenced by hypr autostart
    if [ -d "$SCRIPT_DIR/configs/common/systemd" ]; then
        if confirm "Deploy systemd user units?"; then
            mkdir -p ~/.config/systemd/user
            cp "$SCRIPT_DIR/configs/common/systemd/"*.service ~/.config/systemd/user/ 2>/dev/null
            systemctl --user daemon-reload
            # ydotool: mouse e teclado do `cu` (computer use para agentes, docs/computer-use.md)
            systemctl --user enable --now ydotool.service 2>/dev/null
            echo "    - systemd user units deployed (ydotool enabled). Enable others with: systemctl --user enable --now <unit>"
        fi
    fi

    # AULA F99 Pro: fixed white backlight + battery publication (/run/teclado-cor/battery.json)
    # through the 2.4G receiver. Runs as a hardened root unit so /dev/hidraw stays root-only.
    if confirm "Install keyboard backlight & battery service (AULA F99 Pro, 2.4G receiver)?"; then
        if sudo install -m 755 "$SCRIPT_DIR/configs/common/scripts/teclado-cor" /usr/local/bin/teclado-cor \
            && sudo install -m 644 "$SCRIPT_DIR/configs/arch/teclado-cor/teclado-cor.service" /etc/systemd/system/teclado-cor.service \
            && sudo systemctl daemon-reload \
            && sudo systemctl enable teclado-cor.service \
            && sudo systemctl restart teclado-cor.service; then
            echo "    - teclado-cor enabled. Stop it before tuning: sudo teclado-cor 3fffa7 --ajustar"
        else
            echo -e "${YELLOW}    - teclado-cor: install failed, see the output above.${NC}"
        fi
    fi

    # ASUS motherboard (AURA USB 0b05:19af): LEDs always off, running or powered down
    if confirm "Install motherboard LED service (ASUS AURA, always off)?"; then
        if sudo install -m 755 "$SCRIPT_DIR/configs/common/scripts/placa-luz" /usr/local/bin/placa-luz \
            && sudo install -m 644 "$SCRIPT_DIR/configs/arch/placa-luz/placa-luz.service" /etc/systemd/system/placa-luz.service \
            && sudo systemctl daemon-reload \
            && sudo systemctl enable placa-luz.service \
            && sudo systemctl restart placa-luz.service; then
            echo "    - placa-luz enabled."
        else
            echo -e "${YELLOW}    - placa-luz: install failed, see the output above.${NC}"
        fi
    fi

    # Audio: Redragon headset (WirePlumber soft-mixer + dither, hardware levels via
    # redragon-hw-volume.service) and mic noise reduction (EasyEffects, preset voz-limpa)
    if confirm "Deploy audio config (headset, EasyEffects)?"; then
        sudo pacman -S --needed --noconfirm easyeffects alsa-utils
        mkdir -p ~/.config/wireplumber ~/.local/share/easyeffects/input ~/.config/easyeffects/db ~/.config/systemd/user
        cp -r "$SCRIPT_DIR/configs/common/wireplumber/"* ~/.config/wireplumber/ 2>/dev/null
        cp "$SCRIPT_DIR/configs/common/easyeffects/input/"*.json ~/.local/share/easyeffects/input/ 2>/dev/null
        cp "$SCRIPT_DIR/configs/common/easyeffects/db/easyeffectsrc" ~/.config/easyeffects/db/ 2>/dev/null
        cp "$SCRIPT_DIR/configs/common/systemd/"{easyeffects,redragon-hw-volume}.service ~/.config/systemd/user/
        systemctl --user daemon-reload
        systemctl --user enable redragon-hw-volume.service easyeffects.service 2>/dev/null || true
        systemctl --user restart wireplumber 2>/dev/null || true
        echo "    - Audio deployed. Headset settings: ~/.config/wireplumber/wireplumber.conf.d/"
    fi

    # Acesso remoto ao desktop: painel local + comando `longe`. O resto (Tailscale,
    # Sunshine, WoL, login automatico, Windows) esta em docs/acesso-remoto.md
    if confirm "Deploy remote access panel (longe)?"; then
        sudo pacman -S --needed --noconfirm tailscale moonlight-qt
        mkdir -p ~/longe ~/.config/longe ~/.config/systemd/user
        cp -r "$SCRIPT_DIR/configs/arch/longe/"* ~/longe/
        install -Dm755 ~/longe/longe ~/.local/bin/longe
        # dados da casa: so no arquivo local, nunca no repo
        [ -f ~/.config/longe/config ] || install -m 600 ~/longe/config.exemplo ~/.config/longe/config
        ln -sfn ~/longe/longe-web.service ~/.config/systemd/user/longe-web.service
        systemctl --user daemon-reload
        systemctl --user enable longe-web.service
        echo "    - longe deployed. Fill ~/.config/longe/config, then follow docs/acesso-remoto.md"
    fi

    # chico.service runs ~/chico/chico-start.sh, so the unit alone does
    # nothing until the repo is cloned, its venv filled and the app shell built.
    # Rerunning updates it: pull, reinstall requirements, rebuild, restart.
    if confirm "Install/update chico (dictation)?"; then
        sudo pacman -S --needed --noconfirm webkit2gtk-4.1 xdotool wtype libnotify python openssl
        # rustup and the rust package conflict; keep whichever is already there
        command -v cargo >/dev/null || sudo pacman -S --needed --noconfirm rust
        if [ -d ~/chico/.git ]; then
            git -C ~/chico pull --ff-only || echo -e "${YELLOW}chico: local changes or diverged branch, pull skipped${NC}"
        else
            # private repo: needs the GitHub SSH key on this machine
            git clone git@github.com:noirelab/chico.git ~/chico
        fi
        if [ -d ~/chico/.git ]; then
            [ -d ~/chico/venv ] || python3 -m venv ~/chico/venv
            ~/chico/venv/bin/pip install -q -r ~/chico/requirements.txt
            cargo build --release --manifest-path ~/chico/app-shell/src-tauri/Cargo.toml
            # only if already running: on a fresh install the Hyprland autostart
            # starts it once WAYLAND_DISPLAY is in the systemd env
            systemctl --user try-restart chico.service 2>/dev/null || true
            echo "    - chico at $(git -C ~/chico log --oneline -1)"
        fi
    fi

else
    # --- DEBIAN / MINT PATH ---
    if confirm "Configure GNOME/Cinnamon Shortcuts?"; then
        echo -e "${GREEN}[+] Setting up Keybindings...${NC}"
        sudo apt install -y wmctrl xdotool gnome-screenshot btop

        set_gnome_shortcut "Terminal" "kitty --start-as fullscreen" "<Super>Return" 0
        set_gnome_shortcut "Discord" "discord" "<Super>slash" 1
        set_gnome_shortcut "VS Code" "code" "<Super>v" 2
        set_gnome_shortcut "Gemini" "xdg-open https://gemini.google.com" "<Super>g" 3
        set_gnome_shortcut "Firefox" "firefox" "<Super>w" 4
        set_gnome_shortcut "Spotify" "spotify" "<Super>s" 5
        set_gnome_shortcut "btop" "kitty --start-as fullscreen -e btop" "<Ctrl><Shift>Escape" 6
        set_gnome_shortcut "Screenshot" "gnome-screenshot -a" "<Super><Shift>s" 7
        set_gnome_shortcut "Minimize" "xdotool getactivewindow windowminimize" "<Super>m" 11

        update_shortcut_list 12
        echo "Shortcuts registered!"

        # Install Mint specific scripts if they exist
        if [ -f "$SCRIPT_DIR/configs/mint/opacify_windows.sh" ]; then
             cp "$SCRIPT_DIR/configs/mint/opacify_windows.sh" ~/.local/bin/
             chmod +x ~/.local/bin/opacify_windows.sh
        fi
    fi
fi


install_hyprlock() {
    echo ":: Setting up Lock Screen (Hyprlock)..."

    # 1. Install Packages (Arch only)
    if [ "$DISTRO" == "arch" ]; then
        sudo pacman -S --noconfirm hyprlock
    fi

    # 2. Ensure Wallpaper is in the right place for the User
    # We copy the setup wallpaper to the user's Pictures folder so config finds it
    WALLPAPER_SRC="$SCRIPT_DIR/configs/common/wallpapers/wallpaper.jpg"
    DEST_DIR="$HOME/Pictures"
    mkdir -p "$DEST_DIR"

    if [ -f "$WALLPAPER_SRC" ]; then
        cp "$WALLPAPER_SRC" "$DEST_DIR/wallpaper.jpg"
        echo ":: Wallpaper copied to $DEST_DIR/wallpaper.jpg"
    else
        echo -e "${YELLOW}WARNING: Wallpaper not found at $WALLPAPER_SRC${NC}"
        echo -e "${YELLOW}Add a wallpaper.jpg to configs/common/wallpapers/ or update hyprlock.conf path${NC}"
    fi

    # 3. Skip hyprlock.conf generation - using custom config from repo
    echo ":: Using custom hyprlock.conf from repo (already copied)"

    # Idle (dim, lock, screen off) is handled by Noctalia: [idle] in the notebook machine.toml
    echo ":: Hyprlock setup complete."
}

# --- 6. DOTFILES (Bashrc) ---
if confirm "Install .bashrc?"; then
    # Backup existing .bashrc if it exists
    if [ -f ~/.bashrc ]; then
        cp ~/.bashrc ~/.bashrc.backup.$(date +%Y%m%d-%H%M%S)
        echo "Existing .bashrc backed up"
    fi
    cp "$SCRIPT_DIR/configs/common/.bashrc" ~/.bashrc
    echo "Bashrc updated."
fi

# --- 7. SDDM THEME (Arch Only) ---
if [ "$DISTRO" == "arch" ]; then
    if confirm "Install Custom SDDM Theme?"; then
        echo -e "${GREEN}[+] Installing SDDM theme...${NC}"
        sudo pacman -S --noconfirm sddm

        # Create theme directory
        sudo mkdir -p /usr/share/sddm/themes/custom

        # Copy theme files
        sudo cp "$SCRIPT_DIR/configs/arch/sddm/Main.qml" /usr/share/sddm/themes/custom/
        sudo cp "$SCRIPT_DIR/configs/arch/sddm/theme.conf" /usr/share/sddm/themes/custom/
        sudo cp "$SCRIPT_DIR/configs/arch/sddm/metadata.desktop" /usr/share/sddm/themes/custom/

        # Copy wallpaper so sddm user can read it
        if [ -f "$HOME/Pictures/wallpaper.jpg" ]; then
            sudo cp "$HOME/Pictures/wallpaper.jpg" /usr/share/sddm/themes/custom/wallpaper.jpg
        elif [ -f "$SCRIPT_DIR/configs/common/wallpapers/wallpaper.jpg" ]; then
            sudo cp "$SCRIPT_DIR/configs/common/wallpapers/wallpaper.jpg" /usr/share/sddm/themes/custom/wallpaper.jpg
        fi

        # Configure SDDM to use the custom theme
        echo '[Autologin]
Session=hyprland

[Theme]
Current=custom' | sudo tee /etc/sddm.conf

        sudo systemctl enable sddm
        echo "SDDM theme installed with your wallpaper! Reboot to see it."
    fi
fi

# --- 8. HYPRLOCK (Arch Only) ---
if [ "$DISTRO" == "arch" ]; then
    if confirm "Install Hyprlock?"; then
        install_hyprlock
    fi
fi

echo ""
echo -e "${BLUE}=== Setup Complete ===${NC}"
echo "Please restart your computer/session."
