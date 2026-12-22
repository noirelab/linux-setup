# Testes do win-setup

## Suíte automática

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\run-tests.ps1 [-WorkDir <pasta>] [-Name Static,Setup,SaveProfile,Profile,Misc] [-Clean]
```

| Arquivo | O que cobre |
|---|---|
| `Static.Tests.ps1` | parse de todos os .ps1, BOM, sintaxe só do PS 7, JSON/TOML, YAML do GlazeWM (`yaml_subset.py`) com chaves, comandos, flags e nomes de tecla do GlazeWM v3, AHK com `/iLib` (valida sem rodar), e auditoria por AST de que toda ação com efeito passa por `Invoke-FileAction`/`Invoke-SystemAction` |
| `Setup.Tests.ps1` | `-Sections` inválida = código 2, `-List`, `-All -DryRun` sem mudar nada (home falso, repo e %TEMP%), implantação real num home falso (arquivos, JSON do Claude/WT, esquema Nava Brasa = `noctalia.conf`, links, junctions, .bashrc com `bash -n`) e idempotência (2ª execução sem nenhuma mudança) |
| `SaveProfile.Tests.ps1` | ida e volta setup -> save numa cópia do repo (`configs/` intacto), home novo do Windows não apaga nada do Linux, repo mais novo não é revertido |
| `Profile.Tests.ps1` | perfil num `powershell -NoProfile` sem eza/bat/zoxide/conda: sem erros, conda lazy, `cc`/`cc2`, prompt |
| `Misc.Tests.ps1` | `fix-bluetooth-audio.ps1 -DryRun` sem JBL, `glaze-ws.ps1` com `-MockDir`, `limpeza-semanal.ps1` em pastas falsas, `claude-notify.ps1` (caminho sem toast) |

Não rode como administrador. Testes que dependem de python 3 ou do AutoHotkey ficam inconclusivos sem eles.

## Receitas manuais

Notas para testar sem mexer no sistema real. Todas as receitas usam um **home falso**: com
`-TargetHome` diferente de `$env:USERPROFILE`, o setup só escreve arquivos dentro dele e pula
(com `[home falso] pulado: ...`) registro, winget, powercfg, tarefas agendadas, rede e a fila
de admin. Com `-DryRun`, nada é escrito em lugar nenhum (só o log em `%TEMP%\win-setup`).

```powershell
$fake = "$env:TEMP\ws-fake"
# 1. parse de todos os .ps1 (0 erros esperado)
Get-ChildItem ..\ -Recurse -Filter *.ps1 | % { $e=$null; [void][Management.Automation.Language.Parser]::ParseFile($_.FullName,[ref]$null,[ref]$e); "$($_.Name): $($e.Count)" }
# 2. dry-run completo
powershell -NoProfile -ExecutionPolicy Bypass -File ..\setup.ps1 -All -DryRun -TargetHome $fake
# 3. execução real só de arquivos no home falso (fontes: crie arquivos falsos para não baixar)
$fd = "$fake\AppData\Local\Microsoft\Windows\Fonts"; mkdir $fd -Force | Out-Null
'JetBrainsMonoNerdFont-Regular.ttf','FiraCodeNerdFont-Regular.ttf','CaskaydiaMonoNerdFont-Regular.ttf' | % { Set-Content "$fd\$_" x }
powershell -NoProfile -ExecutionPolicy Bypass -File ..\setup.ps1 -All -TargetHome $fake
# 4. rodar de novo: idempotente (nenhum backup novo, nenhum link refeito)
powershell -NoProfile -ExecutionPolicy Bypass -File ..\setup.ps1 -All -TargetHome $fake
Get-ChildItem $fake -Recurse -Force -Filter '*.backup.*'   # deve vir vazio
# 5. save_profile lendo do home falso (dry-run para não mexer no repo)
powershell -NoProfile -ExecutionPolicy Bypass -File ..\save_profile.ps1 -DryRun -SourceHome $fake
# 6. helper de workspaces do GlazeWM com dados falsos
..\configs\windows\glazewm\scripts\glaze-ws.ps1 focus-rel 2 -MockDir <pasta com monitors.json e workspaces.json>
# 7. Bluetooth sem desligar nada
powershell -NoProfile -ExecutionPolicy Bypass -File ..\fix-bluetooth-audio.ps1 -DryRun
```

Também rode os passos 2 e 3 no PowerShell 7 (`pwsh`), se instalado.

## O que cada seção deve fazer

Caminhos relativos ao `TargetHome` (`~`). `APPDATA`/`LOCALAPPDATA` = `~\AppData\Roaming` /
`~\AppData\Local` quando o home é falso.

### sistema
- winget: `Git.Git`, `GitHub.cli`, `7zip.7zip`, `OpenJS.NodeJS.LTS`, `Python.Python.3.13`,
  `Microsoft.VCRedist.2015+.x64`, `jqlang.jq`. Já instalado (winget export ou executável) =
  "já instalado", sem chamar o winget.
- `winget upgrade --all` só se perguntado e aceito, ou com `-UpgradeAll`.

### jogos
- winget: `Valve.Steam`, `HeroicGamesLauncher.HeroicGamesLauncher`, `Guru3D.RTSS`.
- HKCU\Software\Microsoft\GameBar: `AutoGameModeEnabled=1`, `AllowAutoGameMode=1`, `UseNexusForGameBarEnabled=0`.
- HKLM GraphicsDrivers `HwSchMode=2` vai para a fila de admin só se ainda não for 2.

### terminal
- winget: PowerShell 7, Windows Terminal, Alacritty e as CLI (eza, bat, ripgrep, fzf, zoxide,
  btop4win, fastfetch, yt-dlp, ffmpeg, jq).
- Fontes: `LOCALAPPDATA\Microsoft\Windows\Fonts\{JetBrainsMono,FiraCode,CaskaydiaMono}NerdFont*-*.ttf`
  + valores em HKCU\...\Fonts. Pula se já houver um arquivo com o prefixo (pasta do usuário ou C:\Windows\Fonts).
- `~\.config\powershell\profile.ps1` = `configs/windows/powershell/profile.ps1`.
- `~\Documents\PowerShell\Microsoft.PowerShell_profile.ps1` e `~\Documents\WindowsPowerShell\...`:
  stub de 3 linhas que começa com `# win-setup: carrega o perfil versionado`, UTF-8 com BOM.
  Perfil existente que não é o stub ganha `.backup.<data>`.
- ExecutionPolicy CurrentUser = RemoteSigned (sistema; pulado no home falso).
- `LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json`:
  esquemas "Nava Azul" e "Nava Brasa" (sem duplicar em reexecução), `profiles.defaults` com
  `colorScheme=Nava Azul`, `opacity=62`, `useAcrylic=true`, `padding=25`, `historySize=20000`,
  fonte `JetBrainsMono Nerd Font` 11; `focusFollowMouse=true`; ações `User.nava.*` e, no
  formato novo, `keybindings` com `alt+shift+plus`, `alt+shift+minus` etc., sem duplicar teclas;
  `ctrl+v` desligado no terminal (`id: null` no formato novo, `unbound` no antigo);
  perfis existentes preservados; `defaultProfile` = PowerShell 7 se o pwsh existir.
  Sem settings.json: cria um mínimo.
- `APPDATA\alacritty\alacritty.toml` com `import` absoluto para `themes/noctalia.toml`,
  `JetBrainsMono Nerd Font`, sem `WINIT_X11_SCALE_FACTOR`, com `[terminal.shell]`; `themes\noctalia.toml` copiado.
- `APPDATA\yt-dlp\config` = `configs/common/yt-dlp/config`.
- `~\Pictures\wallpaper.jpg`, `~\Pictures\wallpaper-pb.jpg`; `~\.local\bin\limpeza-semanal.ps1`.

### apps
- winget: Firefox pt-BR, Discord, VS Code, Spotify (recusa se elevado), PowerToys, OpenLogi,
  OpenDeck, Obsidian, Notepad++, VLC, WizTree, LibreOffice, OpenRGB.
- `APPDATA\Code\User\{settings,keybindings,mcp}.json` e `snippets\` = `configs/common/vscode/User`.
- `APPDATA\opendeck\` = `configs/common/opendeck` (sem `plugins`).
- Se o Firefox não for o padrão (UserChoice https), abre `ms-settings:defaultapps` (sistema).

### claude
- `~\.agents\AGENTS.md` (cópia do repo) e hardlinks/symlinks dele em `~\.claude\CLAUDE.md`,
  `~\.codex\AGENTS.md`, `~\.gemini\config\AGENTS.md`, `~\.gemini\AGENTS.md`. Arquivo comum
  diferente que já existia vira `.bak`. `~\.agents\memory\MEMORY.md` criado se faltar.
- `~\.claude\settings.json` = `configs/windows/claude/settings.json` com `__HOME__` -> home com `/`
  (JSON válido, sem BOM). Hooks Stop/Notification chamam `claude-notify.ps1`.
- `~\.claude\keybindings.json`: `ctrl+v` = `chat:imagePaste` no contexto `Chat`.
- `~\.claude\{hooks,agents,skills,skills-off}` copiados; `hooks\claude-notify.ps1` presente.
- `~\.claude.json`, se existir: `"preferredNotifChannel": "notifications_disabled"`.
- Plugins (sistema): `claude plugin marketplace add` x8 (github) e `claude plugin install`
  `rust-analyzer-lsp@claude-plugins-official` e `watch@claude-video`.
- `~\.gemini\config\skills\<skill>` e `~\.agents\skills\<skill>`: junctions para
  `~\.claude\skills\<skill>` (só skills com SKILL.md; sem synced/gstack).
- `~\.gemini\config\agents\*.md` e `~\.gemini\config\hooks.json` (com o home no lugar de `__HOME__`).
- `~\.codex\config.toml` criado só se não existir.
- gstack só com `-IncludeGstack` ou "s" na pergunta (sistema).

### dev
- winget: Docker Desktop, Miniconda3 (`--override ... /D=<home real>\miniconda3`, sem AddToPath).
- `APPDATA\Docker\settings-store.json` com `"AutoStart": false` (cria ou edita); remove
  `HKCU\...\Run\Docker Desktop`.
- WSL: se `wsl --status` falhar, `wsl --install --no-distribution` vai para a fila de admin.

### otimizacoes
- HKCU Personalize: `AppsUseLightTheme=0`, `SystemUsesLightTheme=0`, `EnableTransparency=1`.
- Accent: `AccentPalette` (32 bytes), `AccentColorMenu` = 0xFFF5A88F (ABGR de #8fa8f5),
  DWM `AccentColor`, `ColorizationColor`.
- Explorer Advanced: `HideFileExt=0`, `Hidden=1`, `LaunchTo=1`, `ShowTaskViewButton=0`,
  `TaskbarMn=0`, `ShowCopilotButton=0`, `Start_IrisRecommendations=0`, ... `TaskbarDa=0` (pode dar acesso negado no 24H2+).
- Search: `BingSearchEnabled=0`, `SearchboxTaskbarMode=0`; política `DisableSearchBoxSuggestions=1` via fila de admin se faltar.
- ContentDeliveryManager: 14 valores = 0; AdvertisingInfo `Enabled=0`.
- Mouse: `MouseSpeed/MouseThreshold1/MouseThreshold2 = "0"` + SPI_SETMOUSE; teclado `KeyboardDelay=1`, `KeyboardSpeed=31`.
- Foco segue o mouse: SPI_SETACTIVEWINDOWTRACKING ligado, SPI_SETACTIVEWNDTRKZORDER desligado (não sobe a janela) e atraso 0 (SPI_SETACTIVEWNDTRKTIMEOUT). Pulado no home falso e no `-DryRun`.
- powercfg: plano 8c5e7fda-... ativo (duplica se não existir; admin se o setactive falhar).
- StorageSense StoragePolicy: `01=1`, `2048=7`, `04=1`, `08=1`, `256=30`, `32=0`, `512=0`.
- Tarefa agendada "win-setup limpeza semanal" (domingo 12:00, usuário atual, sem elevação).
- StartupApproved\Run: os apps da lista que existirem em HKCU\Run ficam com o 1º byte 03 (desligado).
- Wallpaper: `HKCU\Control Panel\Desktop\WallPaper` = `~\Pictures\wallpaper-pb.jpg`, estilo 10 (preencher)
  + SPI_SETDESKWALLPAPER; tela de bloqueio (PersonalizationCSP, HKLM) na fila de admin.

### desktop
- winget: GlazeWM, AutoHotkey.
- `~\.glzr\glazewm\config.yaml`, `~\.glzr\glazewm\scripts\glaze-ws.ps1`, `~\.config\ahk\nava.ahk`.
- `APPDATA\Microsoft\Windows\Start Menu\Programs\Startup\GlazeWM.lnk` (`glazewm.exe start`),
  `nava-ahk.lnk` (`AutoHotkey64.exe "<~>\.config\ahk\nava.ahk"`), `OpenDeck.lnk --hide` se o OpenDeck existir.
- `DisabledHotkeys=CDFGJMPQSTWZ`, `PrintScreenKeyForSnippingEnabled=1`.
- Todos os idiomas ficam só com o layout ABNT2 (`<idioma>:00000416`), e o padrão é `0416:00000416`.
- `nava.ahk` remapeia o scancode 035 para `/` `?` (AltGr: `;` `:`), o Shift direito para `:` (com Shift esquerdo, `;`) e o `NumpadDot` para `.`, como o xkb `bransi`.
- Checagem do AHK sem rodar: `AutoHotkey64.exe /ErrorStdOut /iLib <saída> nava.ahk` (código 0; o `/iLib` existe em todo v2, o `/Validate` só nas versões novas).

### bloqueio
- HKCU Desktop: `ScreenSaveActive=1`, `ScreenSaveTimeOut=300`, `ScreenSaverIsSecure=1`,
  `SCRNSAVE.EXE=C:\Windows\System32\scrnsave.scr`.
- powercfg `VIDEOIDLE` = 330 (AC e DC) no plano atual; admin se não tiver permissão.

### bashrc
- `~\.bashrc` = `configs/common/.bashrc` com finais de linha LF, `zoxide init` e `.cargo/env`
  protegidos, e o bloco `# --- win-setup (Git Bash no Windows) ---` no fim. `bash -n ~/.bashrc` deve passar.
- `~\.gitconfig`: com o gh logado, `!gh auth git-credential` no lugar de `!/usr/bin/gh auth git-credential`; sem o gh logado, sem as seções de credencial (`WS_GH_AUTH=1` ou `0` força a resposta nos testes).

## save_profile.ps1
- `-DryRun` não escreve nada no repo.
- Com `-SourceHome <home falso>` depois do passo 3, só deve mostrar "sem mudanças" para o que
  o setup copiou sem transformar; `settings.json` do Claude volta com `__HOME__`.
- Nunca copia `settings.local.json`, `auth.json`, `.credentials.json`, `memory\`, `gstack\`,
  `seo\`, `synced\`, `plugins\` do OpenDeck, `node_modules`, `.venv`.

## Limitações conhecidas do teste
- GlazeWM e o AHK não são executados (isso trocaria os atalhos da máquina); só o YAML é
  revisado e o AHK é validado com `/validate`.
- O `fix-bluetooth-audio.ps1` real desliga dispositivos: teste só com `-DryRun`.
