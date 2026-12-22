# win-setup

Versão Windows do [linux-setup](../readme.md): um instalador interativo em PowerShell que
deixa um Windows novo com os mesmos apps, atalhos, terminal, Claude Code e configurações do
CachyOS/Hyprland, mais as otimizações já feitas neste Windows. O `setup.sh` é o gabarito:
as seções têm a mesma ordem, e o que é igual nos dois sistemas vem direto de
`configs/common` (sem cópia duplicada).

## Início rápido

```powershell
# No Windows novo, com o repo clonado ou copiado do pendrive:
cd C:\caminho\linux-setup\win-setup
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

Cada seção pergunta `s/n`. Sem perguntas:

```powershell
.\setup.ps1 -All                         # tudo
.\setup.ps1 -Sections terminal,claude    # só estas seções
.\setup.ps1 -All -DryRun                 # mostra cada ação e não muda nada
.\setup.ps1 -List                        # lista as seções
```

Rode **sem** ser administrador. O que precisa de admin (agendamento de GPU, tela de
bloqueio, política da busca, WSL) entra numa fila e roda no fim com **um único** pedido do
UAC. O Spotify recusa instalar elevado, por isso o script nunca deve rodar inteiro como admin.

**Depois do setup, salve as mudanças de volta no repo:**

```powershell
.\save_profile.ps1            # copia as configs vivas para o repo
.\save_profile.ps1 -DryRun    # só mostra
git add -A; git commit -m "update configs"
```

**Caixa JBL Go 5 conectada mas sem som:**

```powershell
.\fix-bluetooth-audio.ps1                     # acha a JBL Go 5 pareada
.\fix-bluetooth-audio.ps1 "mibo sound"        # outro aparelho, pelo nome
.\fix-bluetooth-audio.ps1 AA:BB:CC:DD:EE:FF   # ou pelo MAC
.\fix-bluetooth-audio.ps1 -DryRun
```

Ele desliga e religa os serviços Bluetooth de áudio do aparelho (A2DP, AVRCP, HFP) para
renegociar o perfil, espera a saída de áudio aparecer e a define como padrão (console,
multimídia e comunicação, preferindo a saída estéreo à "Hands-Free"). Se a saída não
aparecer, reinicia o serviço de áudio (Audiosrv, o equivalente do WirePlumber) e tenta de
novo. Pede elevação sozinho.

### Parâmetros do setup.ps1

| Parâmetro | O que faz |
|---|---|
| `-All` | Sim para todas as seções; perguntas internas usam o padrão seguro |
| `-Sections a,b` | Só essas seções, sem perguntar |
| `-DryRun` | Imprime cada ação (`[dry-run] ...`) e não escreve nada |
| `-TargetHome <pasta>` | Home de destino (padrão `$env:USERPROFILE`). Com outra pasta (teste), só arquivos são escritos nela; registro, winget, powercfg, tarefas e rede são pulados (`[home falso]`) |
| `-IncludeGstack` | Com `-All`/`-Sections`, clona também o skill gstack (~1,6 GB) |
| `-UpgradeAll` | Com `-All`/`-Sections`, roda `winget upgrade --all` |
| `-RestartExplorer` | Com `-All`/`-Sections`, reinicia o Explorer no fim das otimizações |
| `-LogFile <arquivo>` | Onde gravar o log (padrão `%TEMP%\win-setup\setup-<data>.log`) |

O script é idempotente: pode rodar de novo. Ele só escreve o que mudou, faz backup com data
(`arquivo.backup.AAAAMMDD-HHMMSS`) antes de sobrescrever uma config diferente e pula apps já
instalados (pelo winget ou pelo executável).

Funciona no Windows PowerShell 5.1 e no PowerShell 7. Os `.ps1` são UTF-8 com BOM, senão o
5.1 estraga os acentos.

## Seções

| # | Seção | Linux (setup.sh) | Windows (setup.ps1) |
|---|---|---|---|
| 1 | `sistema` | `pacman -Syu`, base-devel, git | `winget upgrade --all` (opcional), Git, GitHub CLI, 7-Zip, Node LTS, Python 3.13, VC++ 2015+, jq |
| 2 | `jogos` | cachyos-gaming-meta / steam, lutris, mangohud | Steam, Heroic (no lugar do Lutris), RTSS (no lugar do MangoHud), Modo de Jogo, agendamento de GPU acelerado por hardware. NVIDIA App: download manual (não está no winget) |
| 3 | `terminal` | kitty, Nerd Fonts, fish, tmux, scripts, yt-dlp, wallpapers | PowerShell 7, Windows Terminal (tema Nava, 62% + acrylic), Alacritty, Nerd Fonts por usuário (JetBrains Mono, FiraCode, Caskaydia Mono, sem admin), eza, bat, ripgrep, fzf, zoxide, btop4win, fastfetch, yt-dlp, ffmpeg, jq, perfil PowerShell, config do yt-dlp, wallpapers em `Imagens` |
| 4 | `apps` | Firefox, Discord, VS Code, Spotify, Nemo | Firefox pt-BR, Discord, VS Code (+ settings/keybindings/mcp/snippets), Spotify, PowerToys, OpenLogi, OpenDeck (+ perfis), e os que já estavam neste Windows: Obsidian, Notepad++, VLC, WizTree, LibreOffice, OpenRGB |
| 5 | `claude` | Claude Code, ~/.agents, skills, hooks, plugins, Antigravity, gstack | Igual, com `settings.json` próprio do Windows (hooks em PowerShell), links por hardlink/junction e o `config.toml` do Codex |
| 6 | (claude-preview / claude-hop) | clona e instala | Não portados (dependem do kitty) |
| 7 | `dev` | Docker + NVIDIA toolkit, Miniconda, wait-online, paccache | Docker Desktop sem autostart, WSL2, Miniconda3 em `~\miniconda3` sem `conda init` |
| — | `otimizacoes` | (espalhado: paccache, wait-online, conda lazy) | Tema escuro, transparência, cor de destaque Obsidiana, Explorer, busca sem web, sem anúncios, mouse sem aceleração, foco segue o mouse, teclado rápido, Alto desempenho, Sensor de Armazenamento semanal, limpeza semanal agendada, apps de inicialização, papel de parede e tela de bloqueio |
| 8 | `desktop` | Hyprland + Noctalia + Walker + OpenLogi | GlazeWM + AutoHotkey v2, inicialização automática, atalhos nativos liberados, Print = recorte, teclado ABNT2 com as teclas do bransi no AHK |
| 9 | (systemd user units) | chico, awww, ydotool... | Não portados (veja abaixo); a única tarefa agendada é a limpeza semanal |
| 10 | `bloqueio` | Hyprlock + Hypridle | Proteção de tela com senha aos 5 min, monitor desliga aos 5,5 min |
| 11 | `bashrc` | `.bashrc` | `.bashrc` para o Git Bash (zoxide/cargo protegidos) e `.gitconfig` (helper do gh só se `gh auth status` passar; senão o GitHub fica com o gerenciador de credenciais do Windows) |

### O que cada seção configura em detalhe

**terminal**
- `~\.config\powershell\profile.ps1` (versionado em `configs/windows/powershell/profile.ps1`),
  carregado por stubs em `Documentos\PowerShell` (7) e `Documentos\WindowsPowerShell` (5.1).
  Porta do `.bashrc`/`config.fish`: `ls`/`la`/`ll`/`lt` com eza, `cat` com bat, `grep` com rg,
  zoxide (`z`, `zi`, Ctrl+F = `zi`), `ls` automático depois do `cd`, `cd -`/`bd`, `..`, `up N`,
  `mkdirg`, `cpg`, `mvg`, `extract`, `mktar`/`mkgz`/`untar`..., `docker-clean`, `gcom`, `lazyg`,
  `h`, `ftext`, `openports`, `whatsmyip`, `ead` (ssh maegor-dev com port-forward),
  `cc` = `claude --dangerously-skip-permissions`, `cc2` = o mesmo com
  `CLAUDE_CONFIG_DIR=~\.claude-conta2`, `cod`, `op`. Cada alias só existe se a ferramenta existir.
- **conda sob demanda**: `conda` é uma função que carrega o hook na primeira chamada, a mesma
  otimização do fish. Não rode `conda init powershell`.
- **Prompt** no visual do fish-pure-prompt (caminho azul, branch cinza com `*` se sujo, tempo
  do último comando se passou de 5 s, `❯` magenta ou vermelho se falhou). Sem Starship.
- `Set-ExecutionPolicy RemoteSigned -Scope CurrentUser`, sem o qual o 5.1 não carrega perfil.
- Windows Terminal: mescla `configs/windows/terminal/nava-terminal.json` no `settings.json`
  (backup antes), sem apagar seus perfis: esquemas **Nava Azul** (palette Obsidiana) e
  **Nava Brasa** (`kitty/themes/noctalia.conf`), opacidade 62% com acrylic (o blur do kitty),
  padding 25, histórico 20000, JetBrainsMono Nerd Font, foco segue o mouse, PowerShell 7 como
  padrão e atalhos de painel no lugar do tmux. O `Ctrl+V` sai do terminal e vai direto para
  o app, como no kitty: cola print no Claude Code e no Codex e cola texto no PowerShell. Para
  colar texto dentro do Claude Code ou de outro app, use `Ctrl+Shift+V`.
- Alacritty: gerado do `configs/common/alacritty/alacritty.toml` com o caminho do tema, a Nerd
  Font e `[terminal.shell] program = "pwsh.exe"`.
- btop4win: copia `btop.conf` e o tema noctalia para a pasta do executável (se ainda não houver).

**apps**
- VS Code e OpenDeck com os arquivos de `configs/common` (os botões do OpenDeck que abrem o
  `kitty` são do Linux: troque por `wt.exe` no OpenDeck do Windows).
- OpenLogi: se `~\.config\openlogi\config.toml` ainda não existe, cria a mesma semente do Linux
  (serial do mouse por `openlogi list`) com o botão de gesto tocando/pausando a mídia (tecla
  Play/Pause, o `media-toggle`). Config existente nunca é trocada.

**claude**
- Instala pelo instalador oficial (`irm https://claude.ai/install.ps1 | iex`).
- `~\.agents\AGENTS.md` ligado em `~\.claude\CLAUDE.md`, `~\.codex\AGENTS.md`,
  `~\.gemini\config\AGENTS.md` e `~\.gemini\AGENTS.md`. Symlink se der (admin ou Modo
  Desenvolvedor), senão **hardlink**. Arquivo que já existia vira `.bak`.
- `~\.agents\memory\MEMORY.md` criado com as regras, se não existir. A memória não é versionada.
- `settings.json` de `configs/windows/claude/settings.json` com `__HOME__` trocado pelo seu
  home: mesmos modelo, idioma, plugins, marketplaces e `autoMemoryDirectory` do Linux, e os
  hooks Stop/Notification chamando `claude-notify.ps1` (toast do Windows). `.claude.json` ganha
  `preferredNotifChannel: notifications_disabled`, como no Linux (feche o Claude antes).
- skills, skills-off, agents, hooks, commands: copiados do repo.
- Plugins: `claude plugin marketplace add` para os marketplaces do GitHub e
  `claude plugin install` só para os habilitados no `settings.json`.
- Antigravity: cada skill vira uma junction em `~\.gemini\config\skills` (e em
  `~\.agents\skills`), subagents copiados, `hooks.json` com o toast no Stop.
- Codex: `~\.codex\config.toml` criado só se não existir (sem os projetos `/home/...` e sem os
  hooks do OpenRig).
- gstack: clonado no commit de `external-skills.json` se você aceitar (ou com `-IncludeGstack`).

**otimizacoes** (as que já estavam feitas neste Windows, reproduzidas)
- Tema escuro em apps e sistema, transparência ligada, cor de destaque `#8fa8f5` (mPrimary da
  palette Obsidiana, o `nava-tema azul`), sem cor de destaque automática.
- Explorer: extensões visíveis, arquivos ocultos visíveis, abre em "Este Computador".
- Barra de tarefas/Iniciar: sem Visão de Tarefas, Widgets, Chat, Copilot, recomendações,
  notificações de conta e anúncios de sincronização; mais fixados no Iniciar.
- Busca do Iniciar sem Bing/web (`BingSearchEnabled=0`, política `DisableSearchBoxSuggestions`,
  caixa de busca escondida).
- Sem anúncios e apps "sugeridos" (ContentDeliveryManager), ID de publicidade e experiências
  personalizadas desligados.
- Mouse sem aceleração ("Aumentar precisão do ponteiro" desligado, o `accel_profile = flat`),
  aplicado na hora; repetição de teclado no mais rápido.
- Plano **Alto desempenho** ativo.
- **Sensor de Armazenamento** semanal (temporários e Lixeira com mais de 30 dias; Downloads
  nunca) e a tarefa **"win-setup limpeza semanal"** (domingo 12:00, `~\.local\bin\limpeza-semanal.ps1`:
  `%TEMP%`, CrashDumps, INetCache e cache do winget com mais de 7 dias). É o `paccache.timer`.
- Apps de inicialização desligados (mesma coisa que no Gerenciador de Tarefas): Steam,
  CurseForge, Overwolf, Riot, TaskBarHero, Battle.net, OneDrive, Spotify, Discord, Epic, Docker,
  Edge, Teams, quando existirem.
- Papel de parede `wallpaper-pb.jpg` (o B&W dos temas Nava) e a mesma imagem na tela de
  bloqueio (admin).

**desktop**
- GlazeWM com `configs/windows/glazewm/config.yaml` em `~\.glzr\glazewm\` e AutoHotkey v2 com
  `configs/windows/ahk/nava.ahk` em `~\.config\ahk\`. Os dois ganham atalho na pasta
  Inicializar (o `autostart.lua`), assim como o OpenDeck com `--hide`.
- `DisabledHotkeys = CDFGJMPQSTWZ`: libera Win+C/D/F/G/J/M/P/Q/S/T/W/Z para o GlazeWM e o
  AutoHotkey. Win+E, V, L, X, A, N, ., Tab continuam nativos. Para desfazer, apague o valor
  `DisabledHotkeys` em `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced`.
- Print abre a Ferramenta de Captura (recorte).
- Teclado: layout `bransi`, o ABNT2 num teclado físico ANSI (AULA F99 Pro). Todos os idiomas
  ficam só com o ABNT2 (o inglês também, como `0409:00000416`), para a troca de layout por
  janela nunca cair num layout americano. Como o ANSI não tem a tecla do `/` `?` do ABNT2, o
  `nava.ahk` faz a tecla à direita do ponto digitar `/` e `?`, e com AltGr, `;` e `:`. Também
  como no `bransi`, o Shift direito deixa de ser Shift e digita `:` (com o Shift esquerdo, `;`),
  e o ponto do teclado numérico digita `.` em vez de `,`.

**bloqueio**: proteção de tela em branco com senha aos 300 s (`ScreenSaverIsSecure`) e
monitor desligando aos 330 s (`VIDEOIDLE`, AC e bateria). Win+L bloqueia na hora.

## Aplicativos

| App | Linux | Windows (winget id) |
|---|---|---|
| Terminal | kitty | Windows Terminal (`Microsoft.WindowsTerminal`) + Alacritty (`Alacritty.Alacritty`) |
| Shell | fish + bash | PowerShell 7 (`Microsoft.PowerShell`) + Git Bash |
| Navegador | Firefox | `Mozilla.Firefox.pt-BR` |
| Discord | pacman | `Discord.Discord` |
| VS Code | AUR | `Microsoft.VisualStudioCode` |
| Spotify | AUR | `Spotify.Spotify` (não instala elevado) |
| Arquivos | Nemo | Explorador de Arquivos |
| Editor de texto | gnome-text-editor | Bloco de Notas (Notepad++ também) |
| Calculadora | gnome-calculator | Calculadora |
| Launcher | Walker | PowerToys Run (`Microsoft.PowerToys`) |
| Color picker | hyprpicker | PowerToys Color Picker |
| Monitor | btop | btop4win (`aristocratos.btop4win`) |
| Mouse MX Master | OpenLogi | OpenLogi (`AprilNEA.OpenLogi`) |
| Stream Deck | OpenDeck | OpenDeck (`nekename.OpenDeck`) |
| Tiling WM | Hyprland | GlazeWM (`glzr-io.glazewm`) |
| Atalhos extras | binds.lua | AutoHotkey v2 (`AutoHotkey.AutoHotkey`) |
| Jogos | Steam, Lutris, MangoHud | Steam (`Valve.Steam`), Heroic (`HeroicGamesLauncher.HeroicGamesLauncher`), RTSS (`Guru3D.RTSS`) |
| Docker | docker + nvidia-container-toolkit | Docker Desktop (`Docker.DockerDesktop`) + WSL2 |
| Python | Miniconda3 | `Anaconda.Miniconda3` |
| Iluminação do teclado | teclado-cor | OpenRGB (`OpenRGB.OpenRGB`) |
| CLI | eza, bat, rg, fzf, zoxide, fastfetch, yt-dlp, ffmpeg, jq | `eza-community.eza`, `sharkdp.bat`, `BurntSushi.ripgrep.MSVC`, `junegunn.fzf`, `ajeetdsouza.zoxide`, `Fastfetch-cli.Fastfetch`, `yt-dlp.yt-dlp`, `Gyan.FFmpeg`, `jqlang.jq` |
| Base | git, gh | `Git.Git`, `GitHub.cli`, `7zip.7zip`, `OpenJS.NodeJS.LTS`, `Python.Python.3.13`, `Microsoft.VCRedist.2015+.x64` |
| Já usados neste Windows | — | `Obsidian.Obsidian`, `Notepad++.Notepad++`, `VideoLAN.VLC`, `AntibodySoftware.WizTree`, `TheDocumentFoundation.LibreOffice` |

Todos os ids foram conferidos com `winget show --id <id> -e`. A NVIDIA App não tem id no
winget: baixe em <https://www.nvidia.com/pt-br/software/nvidia-app/>. O Logitech Options+
(`Logitech.OptionsPlus`) existe, mas o setup usa o OpenLogi, como no Linux.

**Navegador padrão:** o Windows não deixa script nenhum trocar. Se o Firefox não for o
padrão, o setup abre Configurações > Aplicativos > Aplicativos padrão para você escolher.

## Atalhos

`Super` = tecla Windows. GlazeWM = `config.yaml`, AHK = `nava.ahk`, nativo = Windows.
Workspaces são **por monitor** (3 por monitor, como `NUM_WPM = 3`): monitor 1 = 1..3,
monitor 2 = 4..6, monitor 3 = 7..9. Os monitores contam da esquerda para a direita.

### Apps

| Linux | Windows | Ação | Quem faz |
|---|---|---|---|
| `Super+Return` | `Win+Enter` | Terminal (Windows Terminal) | GlazeWM |
| `Super+E` | `Win+E` | Explorador de Arquivos | GlazeWM / nativo |
| `Super+T` | `Win+T` | Bloco de Notas | GlazeWM |
| `Super+C` | `Win+C` | Calculadora | GlazeWM |
| `Super+W` | `Win+W` | Firefox | GlazeWM |
| `Super+S` | `Win+S` | Spotify | GlazeWM |
| `Super+/` | `Win+/` | Discord | GlazeWM |
| `Super+G` | `Win+G` | Gemini no Firefox | GlazeWM |
| `Ctrl+Shift+Esc` | `Ctrl+Shift+Esc` | btop no Windows Terminal | GlazeWM |
| `Super+\` | — | chico (ditado) | não portado |

### Shell (Noctalia)

| Linux | Windows | Ação | Quem faz |
|---|---|---|---|
| `Super+Space` | `Win+Space` | Launcher (PowerToys Run em Alt+Space) | AHK |
| `Super+.` | `Win+.` | Emojis | nativo |
| `Super+Shift+S` | `Win+Shift+S` | Recorte de tela (o `S` está em `DisabledHotkeys`, então o nativo não dispara) | AHK |
| `Super+Tab` | `Win+Tab` | Alternador de janelas | nativo |
| `Super+V` | `Win+V` | Histórico da área de transferência | nativo |
| `Super+A` | `Win+N` | Notificações | nativo |
| `Super+X` | `Win+A` / `Win+X` | Configurações rápidas / menu do sistema | nativo |
| `Super+Z` | `Win+Z` | Configurações | AHK |
| `Super+Shift+W` | `Win+Shift+W` | Papel de parede | AHK |
| `Super+L` | `Win+L` | Bloquear | nativo (não dá para trocar) |
| `Super+Alt+C` | `Win+Alt+C` | Desligar / reiniciar / sair | AHK |
| `Print` | `Print` | Recorte de tela (copia e salva em Imagens\Capturas de tela) | nativo (Ferramenta de Captura) |
| `Ctrl+Print` | `Print` e clicar na notificação | Recorte e editar (o satty do Linux) | nativo (Ferramenta de Captura) |
| `Super+Print` | `Win+Print` | Tela inteira (salva em Imagens\Capturas de tela) | nativo |
| `Super+Shift+P` | `Win+Shift+P` | Alterna Alto desempenho / Equilibrado | AHK |
| Volume, mídia, brilho | teclas de mídia | — | nativo |

### Janelas

| Linux | Windows | Ação | Quem faz |
|---|---|---|---|
| `Super+Q` | `Win+Q` | Fechar janela | GlazeWM |
| `Super+F` | `Win+F` | Tela cheia | GlazeWM |
| `Super+D` | `Win+D` | Maximizar (fullscreen mode 1) | GlazeWM |
| `Super+Alt+Space` | `Win+Alt+Space` | Alternar flutuante | GlazeWM |
| `Super+J` | `Win+J` | Alternar direção do tiling | GlazeWM |
| `Super+P` | `Win+P` | Color picker | AHK -> PowerToys |
| `Super+Esc` | `Win+Esc` | Clicar numa janela para matar o processo | AHK |
| `Super+Setas` | `Win+Setas` | Mover foco | GlazeWM |
| `Super+Shift+Setas` | `Win+Shift+Setas` | Mover janela | GlazeWM |
| `Super+LMB / RMB` | `Win+botão esq./dir.` | Arrastar / redimensionar | AHK |
| `Alt+Tab` | `Alt+Tab` | Próxima janela | nativo |
| `Super+M` | `Win+M` | Minimizar | GlazeWM |
| `Super+Shift+D` | `Win+Shift+D` | Mostrar área de trabalho | AHK |
| `Super+N`, `Super+Shift+N`, `Super+Shift+S` | — | special workspace / scratchpad | sem equivalente (minimizados ficam na barra; Win+Shift+S é o recorte nativo) |

### Monitores e workspaces

| Linux | Windows | Ação | Quem faz |
|---|---|---|---|
| `Super+1/2/3` | `Win+1/2/3` | Foca o monitor 1/2/3 | GlazeWM |
| `Super+Shift+1/2/3` | `Win+Shift+1/2/3` | Janela para o monitor 1/2/3 | GlazeWM + `glaze-ws.ps1` |
| `Super+Ctrl+1..3` | `Win+Ctrl+1..3` | Workspace N do monitor atual | GlazeWM + `glaze-ws.ps1` |
| `Super+Ctrl+Shift+1..3` | `Win+Ctrl+Shift+1..3` | Janela para a workspace N do monitor atual | GlazeWM + `glaze-ws.ps1` |
| `Super+Ctrl+Left/Right` | `Win+Ctrl+Left/Right` | Workspace anterior/próxima deste monitor | GlazeWM |
| `Super+Ctrl+Down`, `Super+Shift+=` | iguais | Primeira workspace vazia deste monitor | GlazeWM + `glaze-ws.ps1` |
| `Super+Ctrl+Shift+Left/Right` | iguais | Janela para a workspace vizinha | GlazeWM + `glaze-ws.ps1` |
| `Super+Scroll` | `Win+Scroll` | Percorre as workspaces deste monitor | AHK |
| `Super+Ctrl+Scroll` | `Win+Ctrl+Scroll` | O mesmo, no sentido inverso (como no binds.lua) | AHK |
| `Super+Ctrl+Shift+Scroll` | `Win+Ctrl+Shift+Scroll` | Janela para a workspace vizinha | AHK + `glaze-ws.ps1` |
| `Super+Shift+Scroll` | `Win+Shift+Scroll` | Janela para o monitor anterior/próximo | AHK |
| `Super+Tab+1..3` | — | Workspace absoluta | sem equivalente (acorde com Tab) |

### Só no Windows

| Atalho | Ação |
|---|---|
| `Win+Alt+R` | Modo redimensionar do GlazeWM (setas; Esc/Enter sai) |
| `Win+Shift+R` | Recarregar o `config.yaml` |
| `Win+Alt+P` | Pausar os atalhos do GlazeWM (para usar um atalho nativo); de novo volta |
| `Win+Alt+W` | Redesenhar as janelas |
| `Alt+Shift+=` / `Alt+Shift+-` | Dividir o painel do Windows Terminal ao lado / abaixo (o `\|` e o `-` do tmux) |
| `Alt+Setas`, `Alt+Z`, `Alt+Shift+X` | Trocar de painel, zoom no painel, fechar painel |
| `Ctrl+V` / `Ctrl+Shift+V` | Colar print no Claude Code e no Codex / colar texto (o terminal repassa o `Ctrl+V` ao app) |

O PowerToys precisa do PowerToys Run em `Alt+Space` (padrão) e da Command Palette **sem** o
atalho `Win+Alt+Space`, que aqui é o flutuar.

## Mapeamento Linux -> Windows

| Linux | Windows |
|---|---|
| `~/.config/kitty/` | Windows Terminal `settings.json` (mesclado) |
| `~/.config/fish/`, `~/.bashrc` | `~\.config\powershell\profile.ps1` + `~\.bashrc` no Git Bash |
| `~/.config/hypr/config/binds.lua` | `~\.glzr\glazewm\config.yaml` + `~\.config\ahk\nava.ahk` |
| `hypr/config/decorations.lua` | gaps 10/12 px, borda branca na janela focada, cantos arredondados (GlazeWM) |
| `hypr/config/autostart.lua` | atalhos na pasta Inicializar |
| `hypridle.conf` | proteção de tela com senha + `VIDEOIDLE` do powercfg |
| `hyprlock.conf` | tela de bloqueio com o mesmo papel de parede |
| Noctalia (barra, hub) | barra de tarefas do Windows (Zebar opcional, não instalado) |
| Walker | PowerToys Run |
| `paccache.timer` | Sensor de Armazenamento semanal + tarefa "win-setup limpeza semanal" |
| `docker.socket` (sob demanda) | Docker Desktop sem `AutoStart` |
| conda lazy no fish | função `conda` lazy no perfil PowerShell |
| `NetworkManager-wait-online` desligado | sem equivalente (o Windows não espera a rede no boot) |
| `~/.config/Code/User` | `%APPDATA%\Code\User` (mesmos arquivos de `configs/common`) |
| `~/.config/opendeck` | `%APPDATA%\opendeck` |
| `~/.config/alacritty` | `%APPDATA%\alacritty` |
| `~/.config/yt-dlp/config` | `%APPDATA%\yt-dlp\config` (mesmo arquivo) |
| `~/.local/bin/claude-notify`, `agy-notify-stop` | `~\.claude\hooks\claude-notify.ps1` (toast) |
| `ln -s` | symlink (admin/Modo Desenvolvedor), senão hardlink (arquivos) ou junction (pastas) |
| `mimeapps.list` | Configurações > Aplicativos padrão (manual) |
| `kb_layout = br` + `bransi` | ABNT2 em todos os idiomas + tecla do `/`, Shift direito e ponto do numpad no `nava.ahk` |

## O que não foi portado, e por quê

| Linux | Motivo |
|---|---|
| Hyprland (animações, blur, dwindle, special workspaces, gestos) | Compositor Wayland. O GlazeWM cobre tiling, gaps, bordas e workspaces, mas não tem scratchpad/special workspace nem blur |
| Noctalia, Nava hub, `claude-usage`, `nava-tema`, notepad | Plugins Luau do shell Noctalia: só existem dentro dele |
| `nava-notifyd`, dunst, sons | Daemon de notificação GTK4/layer-shell; no Windows os toasts são nativos |
| Walker, Elephant, Rofi | Launchers Wayland; trocados pelo PowerToys Run |
| awww, SDDM, GTK, ícones Obsidiana/WhiteSur, cursor macOS | Específicos do desktop Linux |
| `teclado-cor` (AULA F99 Pro) | Fala com o receptor 2.4G por hidraw com um protocolo próprio; no Windows use o software do teclado ou o OpenRGB |
| WirePlumber (headset Redragon), EasyEffects (RNNoise) | Pilha PipeWire. No Windows, ajuste o volume do headset no próprio Windows; para supressão de ruído use NVIDIA Broadcast (RTX 5060 Ti) |
| `redragon-hw-volume`, `chico`, `ydotool`, `awww-daemon`, `elephant` e as demais units systemd | Serviços de usuário do Linux; chico é o ditado com Tauri/Wayland |
| `cu` (computer use) | Usa grim + ydotool + hyprctl |
| `hypr-haptic`, `haptic` (MX Master vibra no snap) | Lê eventos do Hyprland; o OpenLogi do Windows não recebe esses eventos |
| claude-preview, claude-hop | Splits do kitty por socket (`kitty @`) |
| Telegram `/tg` | Roda a sessão em tmux em segundo plano com bun; sem tmux nativo |
| Tmux | Não existe nativo: painéis do Windows Terminal (o `tmux.conf` funciona no WSL) |
| Escurecer a tela aos 2,5 min | Sem `brightnessctl` em monitor de desktop |
| scripts de `configs/common/scripts` | Bash com dependências Wayland; só a limpeza semanal tem versão PowerShell |

## Estrutura

```
win-setup/
├── setup.ps1                 # instalador (seções s/n, -All, -Sections, -DryRun, -TargetHome)
├── save_profile.ps1          # copia as configs vivas de volta para o repo
├── fix-bluetooth-audio.ps1   # reconecta a JBL Go 5 e define a saída de áudio
├── periph-battery/           # widget Rust: bateria do mouse e do teclado na taskbar (ver o README dele)
├── lib/common.ps1            # log, prompts, dry-run, links, registro, winget, robocopy
├── tests/                    # run-tests.ps1 + *.Tests.ps1 (Pester) e README com o que cada seção faz
└── configs/windows/          # só o que muda no Windows (o resto vem de configs/common)
    ├── powershell/profile.ps1
    ├── terminal/nava-terminal.json   # fragmento mesclado no settings.json do Windows Terminal
    ├── glazewm/config.yaml + scripts/glaze-ws.ps1
    ├── ahk/nava.ahk
    ├── claude/settings.json + hooks/claude-notify.ps1
    ├── antigravity/hooks.json
    ├── codex/config.toml
    └── scripts/limpeza-semanal.ps1
```

### save_profile.ps1: o que volta para onde

| Origem (Windows) | Destino no repo |
|---|---|
| `~\.config\powershell\profile.ps1` | `win-setup/configs/windows/powershell/` |
| `settings.json` do Windows Terminal | `win-setup/configs/windows/terminal/settings.live.json` (referência) |
| `%APPDATA%\alacritty\alacritty.toml` / `themes\` | `win-setup/configs/windows/alacritty/` / `configs/common/alacritty/themes/` |
| `~\.agents` (sem `memory`, `skills`) | `configs/common/agents/` |
| `~\.claude\settings.json` (home -> `__HOME__`) | `win-setup/configs/windows/claude/` |
| `~\.claude\{hooks,agents,commands,skills,skills-off}` | `configs/common/claude/` (sem gstack, seo, synced) |
| `~\.claude\hooks\claude-notify.ps1` | `win-setup/configs/windows/claude/hooks/` |
| `~\.claude\plugins\*.json` | `win-setup/configs/windows/claude/plugins/` (só os manifests) |
| `~\.gemini\config\agents`, `hooks.json` | `configs/common/antigravity/agents/`, `win-setup/configs/windows/antigravity/` |
| `~\.codex\config.toml` | `win-setup/configs/windows/codex/` |
| `~\.glzr\glazewm\`, `~\.config\ahk\nava.ahk` | `win-setup/configs/windows/glazewm/`, `.../ahk/` |
| `~\.gitconfig` (as seções do gh do Linux ficam como estão no repo) | `configs/common/.gitconfig` |
| `%APPDATA%\Code\User\{settings,keybindings,mcp}.json`, `snippets` | `configs/common/vscode/User/` |
| `%APPDATA%\opendeck` (sem `plugins`) | `configs/common/opendeck/` |
| `%APPDATA%\yt-dlp\config` (pulado se tiver credenciais) | `configs/common/yt-dlp/` |
| `Imagens\wallpaper*.jpg` | `configs/common/wallpapers/` |
| `~\.local\bin\*.ps1` | `win-setup/configs/windows/scripts/` |

**Nunca salvo:** `node_modules`, `.venv`, `venv`, `ms-playwright`, `__pycache__`, `.git`,
`.cache`, `*.pyc`, `*.log`, `settings.local.json`, `auth.json`, `.credentials.json`, o cache
de plugins do Claude, os skills gstack/seo, `~\.agents\memory`, os plugins do OpenDeck. O
`.bashrc` também não volta: ele é gerado do `configs/common/.bashrc`.

Diferente do Linux, o `save_profile.ps1` **não espelha** as pastas de `configs/common`: elas
são compartilhadas com o Linux (hooks `.sh`, skills que o Defender apagou etc.), então o
Windows só acrescenta e atualiza (`robocopy /E /XO`) e lista o que existe só no repo
("N arquivo(s) só no repo"); apague à mão se for o caso. Arquivo do repo mais novo que o do
Windows (veio de um `git pull` e você ainda não rodou o setup) também é mantido, com aviso.
Só as pastas exclusivas do Windows (`win-setup/configs/windows/glazewm/scripts`) usam `/MIR`.
Revise o `git status` antes do commit.

## Notas

- **Hardlinks**: sem admin nem Modo Desenvolvedor, `CLAUDE.md` e os `AGENTS.md` são hardlinks
  para `~\.agents\AGENTS.md`. Editores que salvam trocando o arquivo (gravação atômica) quebram
  o link; rode a seção `claude` de novo, ou ligue o Modo Desenvolvedor para ter symlinks.
- **Cor de destaque, barra de tarefas, atalhos liberados** só aparecem depois de sair e entrar
  na sessão (ou com `-RestartExplorer`).
- **Agendamento de GPU** e **WSL** valem depois de reiniciar.
- **Widgets** (`TaskbarDa`): no Windows 11 24H2+ a chave é protegida e o script pode registrar
  "acesso negado"; desligue em Configurações > Personalização > Barra de tarefas.
- **Windows Defender** pode apagar arquivos de `configs/common/claude/skills-off/03-exploit-development`
  ao clonar (ex.: `payload_generator.py`). O `git status` mostra o arquivo como apagado:
  não faça commit dessa remoção (`git checkout -- <arquivo>` ou exclua a pasta do Defender).
  O `save_profile.ps1` não apaga nada em `configs/common`, então a falta do arquivo no Windows
  não vai para o repo (ele só aparece na lista "só no repo").
- **Plugins do Claude** precisam do `claude` no PATH: se ele acabou de ser instalado, abra um
  terminal novo e rode `.\setup.ps1 -Sections claude` de novo.
- **cc2**: a segunda conta não é restaurada; faça login uma vez com `cc2`.
- **AGENTS.md** é o mesmo do Linux (fala em CachyOS e `fish`); no Windows os agentes podem
  sugerir comandos de fish. Ajuste no repo se quiser um texto para os dois sistemas.
- **GlazeWM + AutoHotkey**: os dois usam hook de teclado. Atalhos que diferem só por um
  modificador extra (`Win+C` no GlazeWM, `Win+Alt+C` no AHK; o `Win+P` do AHK envia
  `Win+Shift+C`) não foram testados com os dois rodando: se o GlazeWM pegar o atalho errado,
  use `Win+Alt+P` (pausa) ou troque o atalho no `config.yaml`.

## Testes

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\run-tests.ps1            # tudo (~1,5 min)
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\run-tests.ps1 -Name Static,Profile
```

Pester 3.4 (o que vem no Windows) ou mais novo. Tudo roda em homes falsos e numa cópia do repo
em `%TEMP%\win-setup-tests`: nada de winget, registro ou rede. Veja `tests/README.md`.
