# Linux Setup

Cross-distro bootstrap for fresh Linux installs — interactive script that sets up your terminal, desktop, apps, and dev tools. Maintains config parity between machines via a backup script.

## Windows

The same setup for Windows 11 lives in [`win-setup/`](win-setup/README.md): a PowerShell
installer (`win-setup/setup.ps1`) with the same sections, apps, shortcuts (GlazeWM +
AutoHotkey in place of Hyprland), terminal theme, PowerShell profile (port of `.bashrc`/fish)
and Claude Code restore, plus the Windows optimizations. It reuses `configs/common` and keeps
Windows-only files in `win-setup/configs/windows`. Docs in Portuguese.

```powershell
cd win-setup
powershell -ExecutionPolicy Bypass -File .\setup.ps1          # interactive
.\setup.ps1 -All -DryRun                                       # preview everything
.\save_profile.ps1                                             # live Windows configs -> repo
.\tests\run-tests.ps1                                          # test suite (fake homes, no system changes)
```

On Windows, `save_profile.ps1` only adds/updates files in `configs/common` (never deletes
there, and never overwrites a repo file that is newer), so a fresh Windows home cannot wipe
Linux-only content; it lists what exists only in the repo.

## Quick Start

**From a pen drive (fresh install, no internet cloning needed):**

```bash
# Copy repo to pen drive, then on the new machine:
cd /path/to/mint-setup
chmod +x setup.sh
./setup.sh
```

**After setup, back up your changes:**

```bash
./save_profile.sh   # copies live configs back into the repo
git add -A && git commit -m "update configs"
```

**Repair a paired JBL Go 5 with missing PipeWire audio:**

```bash
./fix-bluetooth-audio.sh              # finds the paired JBL Go 5
./fix-bluetooth-audio.sh AA:BB:CC:DD:EE:FF  # choose a device by MAC
```

The script reconnects the speaker to renegotiate its audio profile, sets its
PipeWire sink as the default output, and retries after restarting WirePlumber
if the sink does not appear. It needs `bluetoothctl`, `wpctl`, and
`systemctl` in the active desktop session.

## Supported Systems

| OS | Desktop | Details |
|---|---|---|
| **CachyOS / Arch Linux** | Hyprland | Noctalia, Walker, Hyprlock |
| **Linux Mint** | Cinnamon | Keyboard shortcuts, window opacity daemon |
| **Ubuntu / Debian** | GNOME | Same tools as Mint, GNOME keybindings |

OS detection is automatic — the script installs the right packages and deploys the right configs.

## What Gets Installed

The installer walks you through each section with y/n prompts.

### Terminal & Shell

| Component | Details |
|---|---|
| **Kitty** | GPU-accelerated terminal, Nerd Font, Noctalia theme (`themes/noctalia.conf`) |
| **Fish** | Modern shell with eza/bat/rg aliases, conda loaded on first `conda` call (not at startup), auto-ls |
| **Bash** | 680+ line custom `.bashrc` — zoxide, eza, bat, rg, fzf, trash-cli, 80+ aliases, archive helpers, Docker clean, auto-startx |
| **Prompt** | `fish-pure-prompt` (Starship removed) |
| **Tmux** | Mouse and 50k lines of history, default keys (prefix `Ctrl-b`) |
| **Neovim** | Arch only. Kanagawa Dragon with the kitty palette, file tree, single top bar with tabs, PDF viewer, mouse selection copies, Claude Code panel with file following and line annotations. Shortcuts in [`docs/neovim.md`](docs/neovim.md) |
| **Nerd Fonts** | FiraCode + JetBrains Mono (Arch via pacman, Debian downloaded manually) |
| **Claude Code** | CLI installed via `curl`, then `~/.agents` rules (linked into Claude, Codex and Antigravity), active and parked skills, hooks, agents, commands and `settings.json` restored from the repo |
| **Claude shortcuts** | `cc` runs `claude --dangerously-skip-permissions`; `cc2` does the same with `CLAUDE_CONFIG_DIR=~/.claude-conta2`, a second Claude account with its own login and usage. Defined for fish (`config.fish` abbr + `functions/cc2.fish`) and bash (`.bashrc`) |
| **Claude plugins** | 11 plugins re-installed from their marketplaces (claude-mem, ponytail, caveman, figma, stripe, vercel, 21st, ui-ux-pro-max, rust-analyzer-lsp, mattpocock-skills, telegram) |
| **claude-preview** | [noirelab/claude-preview](https://github.com/noirelab/claude-preview): a kitty split next to Claude Code that previews the PDFs, decks, images, diagrams and dev server pages it makes. Cloned to `~/claude-preview`, updated on rerun |
| **claude-hop** | [noirelab/claude-hop](https://github.com/noirelab/claude-hop): `ctrl+shift+o` in kitty lists the commands and file paths of the Claude Code conversation; Enter types a command in a new split (waiting for Enter) or opens the file. Cloned to `~/claude-hop`, updated on rerun |
| **Telegram (`/tg`)** | Skill in `configs/common/claude/skills/tg` on top of the official `telegram` channel plugin: `/tg sair [sonnet\|haiku] [resumo]` moves the conversation to a background tmux session (`claude-tg`) you talk to from Telegram, `/tg avisa` messages you when the task ends, `/tg <text or file>` sends it now. Shared by both accounts |
| **Wallpaper** | Single source of truth: `configs/common/wallpapers/wallpaper.jpg` → `~/Pictures/wallpaper.jpg`, used by `awww` (desktop), Hyprlock and SDDM |

### Desktop Environment (Arch/CachyOS)

| Component | Details |
|---|---|
| **Hyprland** | Dwindle layout, 7px gaps, opaque windows (only the kitty background is translucent, 62%), blur, shadow, smooth animations |
| **Noctalia** | Current bar and shell: launcher, centered hub clock, capsule groups (volume, battery, tray), plus the local usage plugin. Click its bar item to pin Claude or Antigravity session and weekly usage; DeepSeek polling is off by default. The bar also runs on the vertical `HDMI-A-1` monitor, without the media widget |
| **notch** | Notebook only. [noirelab/notch](https://github.com/noirelab/notch): the top bar folded into a notch (Rust, GTK 4), in place of the Noctalia bar. Cloned to `~/notch` and built by `setup.sh`; `notch = true` in `machine.lua` starts it. `Super+B` opens it, `Super+A` opens its notifications. Without it, the Noctalia bar stays |
| **Nava hub** | Local Noctalia plugin that replaces the stock control center. Opened from the bar clock, volume, battery and media widgets: live performance, system shortcuts, volume with input/output device selectors, media, power, and a month calendar with Google Calendar events |
| **Nava themes** | `nava-tema azul` (desktop) or `nava-tema brasa` (notebook), in `~/.local/bin`. Same black and white base on both (white window border, near-black terminal, B&W wallpaper `~/Pictures/wallpaper-pb.jpg`); only the accent changes, blue or red. One command switches the Noctalia palette (`palettes/Obsidiana.json` or `Brasa.json`), Hyprland border (`hypr/config/theme.lua`), the Walker launcher accent, the hub accent and the kitty background. Claude Code uses `"theme": "dark-ansi"` so its accent follows the kitty palette. Run it once after setup, then set the wallpaper with `noctalia msg wallpaper-set ~/Pictures/wallpaper-pb.jpg` |
| **Night light** | Hub Home tile "Luz noturna" calls `noctalia msg nightlight-force-toggle`; the schedule toggle needs a location, so the forced one is used. State is local to the tile (Noctalia does not report it) |
| **awww** | Wallpaper daemon (`awww-daemon.service`), started from Hyprland autostart |
| **Rofi** | App launcher with Catppuccin Mocha theme, JetBrains Mono font |
| **Dunst** | Notification daemon |
| **Hyprlock** | Lock screen with clock, blurred wallpaper, password input — NVIDIA-safe |
| **Idle** | Notebook only (it would cut the desktop's Sunshine stream): dim (2.5min) → lock (5min) → screen off (5.5min), by Noctalia (`[idle]` in the notebook's `machine.toml`); its Caffeine tile and playing videos hold it |
| **Media** | PipeWire audio, grim+slurp screenshots, brightnessctl, playerctl |
| **Computer use** | `cu` in `~/.local/bin` lets coding agents see and drive the desktop (screenshot, click, type, keys, workspaces) with grim, ydotool and hyprctl, since Claude Code's native computer use is macOS only. See [docs/computer-use.md](docs/computer-use.md) |

### Desktop Environment (Mint/GNOME)

| Component | Details |
|---|---|
| **Keybindings** | 9 custom shortcuts via gsettings (Cinnamon + GNOME compatible) |
| **Opacity** | Window transparency daemon (93% unfocused, 100% focused) |

### Applications

| App | Arch | Debian/Mint |
|---|---|---|
| Firefox | pacman | apt |
| Discord | pacman | .deb download |
| VS Code | AUR (yay/paru) | Microsoft repo |
| Spotify | AUR (yay/paru) | Spotify repo |
| Nemo + archive support (`nemo-fileroller`, `file-roller`) | pacman | apt |
| btop | included with hyprland (Arch) or gnome shortcuts (Mint) | apt |

### Dev Tools

| Tool | Details |
|---|---|
| **Docker** | Docker CE + NVIDIA Container Toolkit (GPU passthrough configured), started by `docker.socket` on first use |
| **Miniconda3** | Installed to `~/miniconda3`, init for bash; fish loads it lazily |

### Gaming

| Arch/CachyOS | Debian/Mint |
|---|---|
| `cachyos-gaming-meta`, `cachyos-gaming-applications` | `steam`, `lutris`, `mangohud` |

## Directory Structure

```
mint-setup/
├── setup.sh              # Interactive installer
├── fix-bluetooth-audio.sh # Reconnect a JBL Go 5 and restore its audio output
├── save_profile.sh       # Back up live configs into the repo
├── machine.sh            # Which machine this is (desktop, notebook) and its own files
├── docs/                 # Troubleshooting / how-to notes
└── configs/
    ├── common/           # Shared across all distros
    │   ├── .bashrc
    │   ├── fish/         # config.fish + functions/ + conf.d/ + fish_variables
    │   ├── kitty/        # kitty.conf + theme
    │   ├── tmux/         # tmux.conf
    │   ├── agents/       # ~/.agents: AGENTS.md (global rules for Claude, Codex,
    │   │                 #   Antigravity). Memory is not versioned; web/security are skills
    │   ├── claude/       # Claude Code: settings.json, hooks/, agents/, commands/,
    │   │                 #   skills/ (active), skills-off/ (parked), plugins/
    │   │                 #   (manifests only), external-skills.json (gstack pin)
    │   ├── antigravity/  # agents/: the reviewers converted to Antigravity (agy) subagents; hooks.json: Stop notification
    │   ├── vscode/       # VS Code User: settings, keybindings, mcp, snippets
    │   ├── btop/         # btop.conf + theme
    │   ├── alacritty/    # alacritty.toml + Noctalia theme
    │   ├── opendeck/     # OpenDeck profiles (plugins/ and new settings/ files excluded: they hold credentials)
    │   ├── local-llm/    # optional local model for Claude Code: install.sh (Basalt), models.psv, fish/
    │   ├── codex/        # config.toml
    │   ├── mimeapps.list # default-app associations (Firefox, streamdeck handlers)
    │   ├── .gitconfig
    │   ├── systemd/      # ~/.config/systemd/user units (chico, awww-daemon, ydotool,
    │   │                 #   easyeffects, redragon-hw-volume)
    │   ├── wireplumber/  # Redragon headset rule: software volume + dither
    │   ├── easyeffects/  # input presets (voz-limpa = RNNoise) + easyeffectsrc
    │   ├── yt-dlp/       # config: node as JS runtime, mp4 into ~/Downloads
    │   ├── scripts/      # hand-written ~/.local/bin scripts (binaries excluded)
    │   ├── sounds/       # ~/.local/share/sounds (nava/notificacao.oga, the nava-notifyd sound)
    │   └── wallpapers/
    ├── arch/             # Hyprland ecosystem
    │   ├── hypr/         # hyprland.lua + config/*.lua (the live Lua provider)
    │   ├── noctalia/     # config.toml + plugins/ (claude-usage, hub, notepad)
    │   ├── rofi/         # config.rasi
    │   ├── dunst/
    │   ├── gtk-3.0/      # GTK settings + Noctalia CSS import
    │   ├── uwsm/         # session env (BROWSER=firefox, ...)
    │   ├── xkb/          # symbols/bransi: Brazilian layout for ANSI keyboards
    │   ├── teclado-cor/  # system unit: fixed backlight color on the AULA F99 Pro
    │   ├── placa-luz/    # system unit: ASUS motherboard LEDs always off
    │   └── sddm/
    ├── machines/         # What differs between desktop/ and notebook/: config/ (mirrors
    │                     #   ~/.config), bin/ (~/.local/bin) and theme (nava-tema)
    └── mint/             # Linux Mint
        └── opacify_windows.sh
```

## Keyboard Shortcuts

Printable guide of the Arch/CachyOS setup, in Portuguese: [`docs/guia-arch.pdf`](docs/guia-arch.pdf)
(shortcuts, terminal, customizations, maintenance; generated from `docs/guia-arch.html`).
Neovim has its own sheet: [`docs/neovim-atalhos.pdf`](docs/neovim-atalhos.pdf).

### Hyprland (Arch/CachyOS)

Defined in `configs/arch/hypr/config/binds.lua`. `noct` = `noctalia msg`.
Workspaces are **per monitor** (`NUM_WPM = 3`). The primary monitor (workspaces 1 to 3)
is `HDMI-A-1` on the desktop, with `DP-1` in portrait, and `eDP-1` (built-in screen) on the notebook, with `HDMI-A-1` as the second.

**Apps**

| Binding | Action |
|---|---|
| `Super+Return` | Terminal (Kitty) |
| `Super+E` | File manager (Nemo) |
| `Super+T` | Text editor (gnome-text-editor) |
| `Super+C` | Calculator (gnome-calculator) |
| `Super+W` | Firefox |
| `Super+S` | Spotify |
| `Super+/` | Discord |
| `Super+G` | Gemini |
| `Ctrl+Shift+Esc` | btop in Kitty |

**Noctalia shell**

| Binding | Action |
|---|---|
| `Super+Space` | Launcher |
| `Super+.` | Emoji picker |
| `Super+Tab` | Window switcher |
| `Super+V` | Clipboard history |
| `Super+A` | Notifications |
| `Super+B` | Open or close the notch (notebook) |
| `Super+X` | Control center |
| `Super+Z` | Settings |
| `Super+Shift+W` | Wallpaper panel |
| `Super+L` | Lock session |
| `Super+Alt+C` | Session panel (logout/reboot/poweroff) |
| `Print` / `Super+Shift+S` / `Super+Print` | Region / fullscreen screenshot |
| Volume, mic, media, brightness keys | Routed through Noctalia |

**Windows**

| Binding | Action |
|---|---|
| `Super+Q` | Close window |
| `Super+F` | Fullscreen |
| `Super+D` | Maximize (fullscreen mode 1) |
| `Super+Alt+Space` | Toggle floating |
| `Super+J` | Toggle split direction |
| `Super+P` | Color picker (hyprpicker) |
| `Super+Esc` | `hyprctl kill` (click a window to force-kill) |
| `Super+Arrows` | Move focus |
| `Super+Shift+Arrows` | Move window |
| `Super+LMB / RMB` | Drag / resize window |
| `Alt+Tab` | Cycle to next window |
| `Super+M` | Minimize (silent → `special:minimized`) |
| `Super+N` | Show minimized |
| `Super+Shift+N` | Pull window to current workspace |

**Monitors & workspaces**

| Binding | Action |
|---|---|
| `Super+1/2/3` | Focus monitor 1/2/3 |
| `Super+Shift+1/2/3` | Move window to monitor 1/2/3 |
| `Super+Ctrl+1..3` | Focus workspace N of the current monitor |
| `Super+Tab+1..3` | Focus workspace N (absolute) |
| `Super+Ctrl+Shift+1..3` | Move window to workspace N of the current monitor |
| `Super+Ctrl+Left/Right` | Previous / next workspace on this monitor |
| `Super+Ctrl+Down` | First empty workspace on this monitor |
| `Super+Ctrl+Shift+Left/Right` | Move window to previous / next workspace |
| `Super+Scroll` | Cycle workspaces on this monitor |
| `Super+Shift+Scroll` | Move window to previous / next monitor |

### GNOME / Cinnamon (Mint/Debian)

| Binding | Action |
|---|---|
| `Super+Return` | Terminal (Kitty) |
| `Super+W` | Firefox |
| `Super+V` | VS Code |
| `Super+S` | Spotify |
| `Super+/` | Discord |
| `Super+G` | Gemini |
| `Ctrl+Shift+Esc` | System monitor (btop) |
| `Super+Shift+S` | Area screenshot |
| `Super+M` | Minimize window |

## Scripts

### `setup.sh`

Interactive installer. Detects your OS and offers each section:

1. System update + build tools
2. Gaming packages
3. Terminal & Shell (Kitty, Nerd Fonts, Fish, Tmux)
4. Applications (Firefox, Discord, VS Code, Spotify, Nemo + archive support)
5. Claude Code (rules, skills, hooks, agents, commands, settings, enabled plugins, optional gstack clone) and Antigravity (same rules and skills, converted subagents)
6. claude-preview (clone/update, its dependencies, hook and kitty socket)
   claude-hop (clone/update, fzf, Stop hook and kitty shortcut)
   notch (notebook only: clone/update, build and systemd unit)
7. Dev tools (Docker + NVIDIA toolkit, Miniconda3)
   Boot: optionally disable `NetworkManager-wait-online` (Arch)
   Pacman cache: weekly `paccache.timer` (Arch)
8. Desktop config (Hyprland+Noctalia+Rofi+Dunst or GNOME/Cinnamon shortcuts)
9. systemd user units (Arch only)
10. Hyprlock (Arch only)
11. .bashrc

### `save_profile.sh`

Copies your current live configs back into the repo for version control:

Uses `rsync` with a shared exclude list, so no build output is ever vendored. It
never deletes on its own: what exists only in the repo is listed at the end, and
`./save_profile.sh --prune` asks before removing it. Review `git diff` before committing: a file
that differs between the machines and is not in `configs/machines/` is overwritten.

### Desktop and notebook

`~/.config/linux-setup/machine` holds the machine name. `setup.sh` asks for it, and
`save_profile.sh` stops when it is missing.

| Command | What it does |
|---|---|
| `./machine.sh choose` | Asks which machine this is |
| `./machine.sh apply` | Backs up what it replaces (`~/.local/state/linux-setup-backup`), then deploys the shared config plus the files of this machine (no packages, no sudo) |

The shared Hyprland config reads what differs (primary monitor, VA-API driver, ICC)
from `config/machine.lua`. UWSM loads `env-machine`, and Noctalia merges
`machine.toml`. To make another file belong to one machine, move it to
`configs/machines/<machine>/config/`, with the same path it has in `~/.config`.

| Source | Destination |
|---|---|
| `~/.config/kitty/` | `configs/common/kitty/` |
| `~/.config/fish/` | `configs/common/fish/` (config, functions, conf.d, variables) |
| `~/.bashrc` | `configs/common/.bashrc` |
| `~/.tmux.conf` | `configs/common/tmux/` |
| `~/.agents/AGENTS.md` (CLAUDE.md, Codex and Antigravity `AGENTS.md` link here) | `configs/common/agents/` |
| `~/.claude/settings.json` | `configs/common/claude/` |
| `~/.claude/{hooks,agents,commands,skills,skills-off}/` | `configs/common/claude/` |
| `~/.claude/plugins/*.json` | `configs/common/claude/plugins/` (manifests only) |
| `~/.gemini/config/{agents/,hooks.json}` | `configs/common/antigravity/` (skills and `AGENTS.md` are symlinks recreated by `setup.sh`) |
| `~/.config/systemd/user/` (only the units already in the repo) | `configs/common/systemd/` |
| The files of this machine | `configs/machines/<machine>/` |
| `~/.local/bin/` (only the scripts already in the repo) | `configs/common/scripts/` |
| `~/.config/fish/functions/{ccl,claude-local,basalt-up,basalt-vigia}.fish` | `configs/common/local-llm/fish/` |
| `~/.config/{btop,alacritty,opendeck}/` | `configs/common/*/` |
| `~/.config/Code/User/{settings,keybindings,mcp}.json` + `snippets/` | `configs/common/vscode/User/` |
| `~/.gitconfig`, `~/.config/mimeapps.list` | `configs/common/` |
| `~/Pictures/wallpaper.jpg` | `configs/common/wallpapers/` |
| `~/.config/hypr/` | `configs/arch/hypr/` (Arch only) |
| `~/.config/noctalia/` | `configs/arch/noctalia/` (Arch only) |
| `~/.config/{rofi,dunst,gtk-3.0,uwsm,xkb}/` | `configs/arch/*/` (Arch only) |
| `/etc/systemd/system/teclado-cor.service` | `configs/arch/teclado-cor/` (Arch only) |
| `/etc/systemd/system/placa-luz.service` | `configs/arch/placa-luz/` (Arch only) |
| `/usr/share/sddm/themes/custom/` | `configs/arch/sddm/` (Arch only) |

**Never saved:** `node_modules/`, `.venv/`, `ms-playwright/`, `__pycache__/`,
`.git/`, `~/.claude/settings.local.json`, the Claude plugin cache, and the
`gstack` / `seo` skills. Those are reinstalled, not versioned. Also excluded as
machine-local secrets: `~/.config/rclone/rclone.conf` (cloud credentials),
`~/.config/gcloud/`, `~/.config/kdeconnect/`, `~/.codex/auth.json`, browser
profiles, `~/.config/opendeck/plugins/` (121M plugin cache) and `~/.config/opendeck/settings/`
(plugin credentials).

## Workflow

```
┌──────────────┐     setup.sh      ┌──────────────┐
│   Repo/Git   │ ─────────────────>│  Fresh System │
│  (pen drive) │                   │  (CachyOS)   │
└──────────────┘                   └──────────────┘
       ^                                  │
       │        save_profile.sh           │
       └──────────────────────────────────┘
              (update repo from live)
```

1. **Initial setup**: Copy repo → run `setup.sh` on new machine
2. **Tweak your configs**: Customize kitty, hyprland, noctalia, etc. on the live system
3. **Save back**: Run `save_profile.sh` → `git commit && git push`
4. **Replicate**: Pull on another machine, run `setup.sh` again

## Notes

- **Hyprland uses the Lua config provider** — `hyprctl systeminfo` reports `configProvider: lua`, so `hyprland.lua` + `config/*.lua` is what actually runs. The old `hyprland.conf` + `source/*.conf` tree was dead (it still launched `waybar` and `swww`) and is no longer versioned.
- **NVIDIA GPU** — Hyprlock disables blur to prevent NVIDIA flickering; `AQ_DRM_NO_ATOMIC` and `WLR_NO_HARDWARE_CURSORS` are set in the Hyprland environment.
- **Keyboard layout:** Set to Brazilian (`kb_layout = br`) in Hyprland. Edit `configs/arch/hypr/config/inputs.lua` to change. ANSI keyboards listed there use the custom `bransi` layout (`configs/arch/xkb/symbols/bransi`): the key right of the period types `/` and `?` (`;` `:` with AltGr), Right Shift types `:` (and `;` with Left Shift), and the numpad dot types `.`.
- **Keyboard backlight (AULA F99 Pro)**: `teclado-cor` streams a fixed color through the 2.4G receiver (USB `3554:fa09`), since the keyboard has no white of its own. It only sends the live lighting command, so nothing is stored in the keyboard and its own lighting returns when the service stops. The system unit runs the root-owned copy in `/usr/local/bin`, so rerun `setup.sh` after editing the script or the color. By default (`--sem-cor`) the service leaves the lighting alone and only publishes the battery, read through the cable (USB `258a:010c`) or the receiver. To tune: stop `teclado-cor.service`, then run `sudo teclado-cor 3fffa7 --ajustar`.
- **Motherboard LEDs (ASUS AURA USB `0b05:19af`)**: `placa-luz --sempre` stores "off" both as the running effect and as the shutdown effect, so the BIOS LED option is not needed. The unit rewrites it once per boot. Without `--sempre` only the powered-down lighting is turned off; `sudo placa-luz --info` only prints the controller layout. The red diagnostic LEDs are not part of AURA and keep working.
- **User paths** — Some configs reference `/home/noirelab/`. Adjust if your username differs.
- **Noctalia replaced Waybar** — the bar/shell in use is Noctalia. The old Waybar config and its `cpu.sh` / `gpu.sh` / `window.sh` scripts are no longer versioned.
- **Noctalia: `settings.toml` overrides `config.toml`** — `~/.local/state/noctalia/settings.toml` is written by Noctalia's settings UI and wins over keys of the same name in `config.toml` (for example `[dock] pinned`). It is not versioned here. If a `config.toml` change has no effect, check that file first; remove the matching section from it (with Noctalia closed) so `config.toml` rules again.
- **Noctalia `claude-usage` plugin** — hand-written Luau plugin in `configs/arch/noctalia/plugins/claude-usage/`. The bar shows the pinned Claude or Antigravity provider, selected in the click menu and saved across restarts. DeepSeek is disabled by default. Not on any registry, so this repo is its only backup.
- **Secrets are redacted** — the Noctalia `agy_service.luau` reads agy's OAuth client from `~/.config/noctalia/agy-oauth.json` (chmod 600, not versioned); copy it from the old machine. `~/.agents/memory` is never saved. `~/.claude/settings.local.json` is never copied.
- **Large skills are pinned, not vendored** — `gstack` is cloned from `github.com/garrytan/gstack` at the commit recorded in `configs/common/claude/external-skills.json`.
- **Nava hub plugin**: hand-written Luau plugin in `configs/arch/noctalia/plugins/hub/`, only backed up here. The calendar reads Google Calendar through the secret iCal address of each calendar, one per line in `~/.config/noctalia/gcal.urls`, created by hand (Google Calendar > Settings > calendar > "Secret address in iCal format"). That file is in `.gitignore` and must never be committed, since the address gives read access to the calendar. `gcal.py` caches each feed in `~/.cache/noctalia-hub` for 10 minutes and needs `python-recurring-ical-events`, installed by `setup.sh`. Without the file the calendar just shows no events.
- **Second Claude account (`cc2`)**: no longer restored by `setup.sh`. The `cc2` shortcut still works if you log in once; it gets its own rules and skills.
- **Telegram `/tg`**: the `telegram` plugin is installed but kept **disabled** on purpose. Its server runs in every session where it is enabled and kills the previous bot, so any new window would steal the bot. `handoff.sh` enables it only for the `claude-tg` tmux session, with the same account, model and permission mode as the session it came from. The bot token lives in `~/.claude/channels/telegram/.env` (mode 600) and is never versioned: create a bot with @BotFather, put the token in `/dev/shm/telegram-token.txt` with `nano`, run `~/.claude/skills/tg/set-token.sh`, then run `/tg sair` once and pair with `/telegram:access pair <code>` + `/telegram:access policy allowlist`. `cc2` shares the skill and the bot state through symlinks in `~/.claude-conta2`, so log in with `cc2` before running section 7, or rerun it after. Whoever controls the paired Telegram account can run commands on this machine without prompts, so keep two-step verification on.
- **Claude plugins** — restored with `claude plugin marketplace add` + `claude plugin install`, driven by the two manifest JSONs. The ~770M plugin cache is re-downloaded, not stored.
- **chico**: no keybind and not started by Hyprland; run `systemctl --user start chico.service` when needed (`WAYLAND_DISPLAY` must be in the systemd user env).
- **Redragon headset audio**: its USB DAC (C-Media, 16-bit) muted below ~25% with the hardware mixer, so WirePlumber does the volume in software with dither (`configs/common/wireplumber/`). `redragon-hw-volume.service` then pins the hardware at -15 dB for the headphones (at 0 dB some sounds hissed) and the mic at +23 dB with auto gain off (auto gain clipped the voice). It runs after WirePlumber starts and again whenever the headset is plugged in. Mic noise reduction is EasyEffects with the `voz-limpa` preset (RNNoise only; `voz` adds a compressor), started from the Hyprland autostart chain; output is not processed.
- **Remote access (`longe`)**: Moonlight + Sunshine over Tailscale, Wake on LAN, and a local panel to switch the desktop between Linux and Windows. IPs, MAC and usernames live only in `~/.config/longe/config`, never here. Step by step for a fresh install: `docs/acesso-remoto.md`.
- **AUR helper** — `setup.sh` prefers `paru`, falls back to `yay`, or installs `yay` from source if neither exists.
- **Conda**: installed to `~/miniconda3`, `conda init` only for bash. In fish, `conda` is a function that sources the hook on first call: the eager hook plus `conda activate base` took ~1.4 s of a 1.5 s fish startup. `base` is no longer active by default, so `python` is the system one until `conda activate`. Don't rerun `conda init fish`: it puts the slow block back.
- **Boot**: `NetworkManager-wait-online` held `docker.service` and `graphical.target` for ~6 s; Docker now uses `docker.socket` and the wait-online unit is disabled. Check with `systemd-analyze critical-chain`.
- **Pacman cache**: `paccache.timer` (from `pacman-contrib`) runs weekly and keeps the last 3 versions of each package. Free more by hand with `sudo paccache -ruk0` (uninstalled packages) and `sudo paccache -rk1`.
- **Docker** — You'll need to log out/in after first install for `docker` group membership.
- **Default browser** — Zen/Brave re-register themselves as the MIME default on install/update, and `~/.config/uwsm/env` is ignored because the session starts via `start-hyprland`, not UWSM. Fix + verification: `docs/firefox-default-browser.md`.
