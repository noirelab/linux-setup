<#
.SYNOPSIS
    win-setup: equivalente Windows do setup.sh (linux-setup). Instala apps, atalhos,
    terminal, Claude Code e as otimizações, seção por seção (s/n).

.DESCRIPTION
    Seções, na mesma ordem do setup.sh:
      sistema      winget upgrade (opcional), Git, gh, 7zip, Node LTS, Python, VC++, jq
      jogos        Steam, Heroic (no lugar do Lutris), RTSS (MangoHud), Modo de Jogo, agendamento de GPU
      terminal     PowerShell 7, Windows Terminal (tema Nava), Nerd Fonts, eza/bat/rg/fzf/zoxide/btop...,
                   perfil PowerShell (porta do .bashrc/fish), Alacritty, yt-dlp, papéis de parede
      apps         Firefox, Discord, VS Code (+config), Spotify, PowerToys, OpenLogi, OpenDeck (+perfis)...
      claude       Claude Code, ~\.agents, skills, agents, hooks, settings.json do Windows, plugins, Antigravity, Codex
      dev          Docker Desktop (sem autostart), WSL2, Miniconda3 (conda sob demanda, sem conda init)
      otimizacoes  tema escuro + transparência + cor de destaque, Explorer, busca sem web, sem anúncios,
                   mouse sem aceleração, Alto desempenho, Sensor de Armazenamento semanal, apps de
                   inicialização, limpeza semanal, papel de parede e tela de bloqueio
      desktop      GlazeWM (Hyprland) + AutoHotkey (binds extras), inicialização automática, teclado
      bloqueio     hypridle: bloqueia em 5 min, desliga o monitor em 5,5 min
      bashrc       .bashrc (Git Bash) e .gitconfig

.PARAMETER All
    Responde sim para todas as seções (e para as perguntas internas usa o padrão seguro).
.PARAMETER Sections
    Só estas seções, sem perguntar. Ex.: -Sections terminal,apps
.PARAMETER DryRun
    Mostra cada ação e não muda nada.
.PARAMETER TargetHome
    Home de destino (padrão: $env:USERPROFILE). Com um home diferente (teste), só arquivos
    são escritos lá; registro, winget, powercfg e tarefas são pulados.
.PARAMETER IncludeGstack
    Com -All/-Sections, também clona o skill gstack (~1,6 GB).
.PARAMETER UpgradeAll
    Com -All/-Sections, também roda winget upgrade --all.
.PARAMETER RestartExplorer
    Com -All/-Sections, reinicia o Explorer no fim da seção otimizacoes.
.PARAMETER List
    Lista as seções e sai.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\setup.ps1
.EXAMPLE
    .\setup.ps1 -All -DryRun
.EXAMPLE
    .\setup.ps1 -Sections terminal,claude -TargetHome C:\temp\fakehome
#>
[CmdletBinding()]
param(
    [switch]$All,
    [string[]]$Sections,
    [switch]$DryRun,
    [string]$TargetHome = $env:USERPROFILE,
    [switch]$IncludeGstack,
    [switch]$UpgradeAll,
    [switch]$RestartExplorer,
    [string]$LogFile,
    [switch]$List
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'lib\common.ps1')

# ============================================================================ seções

$SectionOrder = @('sistema', 'jogos', 'terminal', 'apps', 'claude', 'dev', 'otimizacoes', 'desktop', 'bloqueio', 'bashrc')
$SectionTitles = @{
    'sistema'     = 'Atualizar o sistema e instalar as ferramentas base (Git, gh, 7zip, Node, Python)?'
    'jogos'       = 'Instalar os apps de jogos e as otimizações de jogo?'
    'terminal'    = 'Instalar o terminal (PowerShell 7, Windows Terminal, Nerd Fonts, CLI tools, perfil)?'
    'apps'        = 'Instalar os aplicativos (Firefox, Discord, VS Code, Spotify, PowerToys...)?'
    'claude'      = 'Instalar/restaurar o Claude Code (regras, skills, plugins, hooks)?'
    'dev'         = 'Instalar as ferramentas de dev (Docker Desktop, WSL2, Miniconda3)?'
    'otimizacoes' = 'Aplicar as otimizações do Windows (tema, Explorer, busca, energia, limpeza)?'
    'desktop'     = 'Configurar o desktop (GlazeWM + AutoHotkey, atalhos do Hyprland, inicialização)?'
    'bloqueio'    = 'Configurar bloqueio e desligamento de tela (equivalente ao hypridle)?'
    'bashrc'      = 'Instalar o .bashrc (Git Bash) e o .gitconfig?'
}

if ($List) {
    foreach ($s in $SectionOrder) { Write-Host ('{0,-12} {1}' -f $s, $SectionTitles[$s]) }
    exit 0
}

$SelectedSections = @()
if ($Sections) {
    foreach ($s in $Sections) { foreach ($p in ($s -split '[,; ]')) { if ($p.Trim()) { $SelectedSections += $p.Trim().ToLower() } } }
    $bad = @($SelectedSections | Where-Object { $SectionOrder -notcontains $_ })
    if ($bad.Count -gt 0) {
        Write-Host "Seção desconhecida: $($bad -join ', '). Use -List para ver as seções." -ForegroundColor Red
        exit 2
    }
}
$NonInteractive = ($All -or ($SelectedSections.Count -gt 0))

# ============================================================================ caminhos

$WinRoot = $PSScriptRoot
$RepoRoot = Split-Path -Parent $WinRoot
$Common = Join-Path $RepoRoot 'configs\common'
$WinCfg = Join-Path $WinRoot 'configs\windows'

$RealHome = [IO.Path]::GetFullPath($env:USERPROFILE).TrimEnd('\')
if (-not $TargetHome) { $TargetHome = $RealHome }
$TargetHome = [IO.Path]::GetFullPath($TargetHome).TrimEnd('\')
$script:WS.DryRun = [bool]$DryRun
$script:WS.FakeHome = -not [string]::Equals($TargetHome, $RealHome, [StringComparison]::OrdinalIgnoreCase)

if ($script:WS.FakeHome) {
    $TargetAppData = Join-Path $TargetHome 'AppData\Roaming'
    $TargetLocalAppData = Join-Path $TargetHome 'AppData\Local'
    $Docs = Join-Path $TargetHome 'Documents'
    $Pictures = Join-Path $TargetHome 'Pictures'
} else {
    $TargetAppData = $env:APPDATA
    $TargetLocalAppData = $env:LOCALAPPDATA
    $Docs = [Environment]::GetFolderPath('MyDocuments')
    $Pictures = [Environment]::GetFolderPath('MyPictures')
}
$HomeFwd = $TargetHome -replace '\\', '/'
$StartupDir = Join-Path $TargetAppData 'Microsoft\Windows\Start Menu\Programs\Startup'
$LocalBin = Join-Path $TargetHome '.local\bin'

$logPath = Initialize-WSLog -Name 'setup' -Path $LogFile

function Confirm-Section([string]$Key) {
    if ($SelectedSections.Count -gt 0) { return ($SelectedSections -contains $Key) }
    if ($All) { return $true }
    return (Read-YesNo $SectionTitles[$Key])
}

function Confirm-Sub([string]$Question, [bool]$Default) {
    if ($NonInteractive) { return $Default }
    return (Read-YesNo "  $Question")
}

function ConvertTo-SignedDword([uint32]$v) { return [BitConverter]::ToInt32([BitConverter]::GetBytes($v), 0) }
function New-Dword([int]$A, [int]$B1, [int]$B2, [int]$B3) {
    # Monta 0xAABBCCDD como DWORD com sinal (o registro do PowerShell espera Int32).
    $v = ([int64]$A -shl 24) -bor ([int64]$B1 -shl 16) -bor ([int64]$B2 -shl 8) -bor [int64]$B3
    return (ConvertTo-SignedDword ([uint32]$v))
}

function Initialize-Native {
    if ('WSNative' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WSNative {
    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool SystemParametersInfoStr(uint action, uint param, string vparam, uint winIni);
    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", SetLastError = true)]
    public static extern bool SystemParametersInfoInts(uint action, uint param, int[] vparam, uint winIni);
    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", SetLastError = true)]
    public static extern bool SystemParametersInfoPtr(uint action, uint param, IntPtr vparam, uint winIni);
}
'@
}

function Find-FirstPath([string[]]$Candidates) {
    foreach ($c in $Candidates) {
        $e = [Environment]::ExpandEnvironmentVariables($c)
        if (Test-Path -LiteralPath $e) { return $e }
    }
    return $null
}

# ============================================================================ 1. sistema

function Invoke-SectionSistema {
    Write-Step 'Atualizando o sistema e instalando as ferramentas base'
    if (Confirm-Sub 'Atualizar todos os apps instalados (winget upgrade --all)?' ([bool]$UpgradeAll)) {
        Invoke-SystemAction 'winget upgrade --all' {
            & winget upgrade --all --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Host
            $global:LASTEXITCODE = 0
        } | Out-Null
    }
    Install-App -Id 'Git.Git' -Name 'Git' -Probe @('git') | Out-Null
    Install-App -Id 'GitHub.cli' -Name 'GitHub CLI' -Probe @('gh', '%ProgramFiles%\GitHub CLI\gh.exe') | Out-Null
    Install-App -Id '7zip.7zip' -Name '7-Zip' -Probe @('%ProgramFiles%\7-Zip\7z.exe') | Out-Null
    Install-App -Id 'OpenJS.NodeJS.LTS' -Name 'Node.js LTS' -Probe @('node') | Out-Null
    # python no PATH pode ser só o atalho da Microsoft Store: testa o executável real
    Install-App -Id 'Python.Python.3.13' -Name 'Python 3.13' -Probe @('%LOCALAPPDATA%\Programs\Python\Python313\python.exe', '%ProgramFiles%\Python313\python.exe') | Out-Null
    Install-App -Id 'Microsoft.VCRedist.2015+.x64' -Name 'VC++ 2015+ x64' | Out-Null
    Install-App -Id 'jqlang.jq' -Name 'jq' -Probe @('jq') | Out-Null
    Update-SessionPath
}

# ============================================================================ 2. jogos

function Invoke-SectionJogos {
    Write-Step 'Apps de jogos (cachyos-gaming-meta / steam + lutris + mangohud)'
    Install-App -Id 'Valve.Steam' -Name 'Steam' -Probe @('%ProgramFiles(x86)%\Steam\steam.exe') | Out-Null
    Install-App -Id 'HeroicGamesLauncher.HeroicGamesLauncher' -Name 'Heroic (Epic/GOG, no lugar do Lutris)' -Probe @('%LOCALAPPDATA%\Programs\heroic\Heroic.exe') | Out-Null
    Install-App -Id 'Guru3D.RTSS' -Name 'RivaTuner Statistics Server (overlay, no lugar do MangoHud)' -Probe @('%ProgramFiles(x86)%\RivaTuner Statistics Server\RTSS.exe') | Out-Null
    Write-Info 'NVIDIA App não está no winget: baixe em https://www.nvidia.com/pt-br/software/nvidia-app/'

    Write-Step 'Otimizações de jogo'
    Set-RegValue 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1
    Set-RegValue 'HKCU:\Software\Microsoft\GameBar' 'AllowAutoGameMode' 1
    Set-RegValue 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' 0
    $hags = $null
    try { $hags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -ErrorAction Stop).HwSchMode } catch { }
    if ($hags -eq 2) { Write-Info 'Agendamento de GPU acelerado por hardware já ligado.' }
    else {
        Add-AdminAction 'Ligar o agendamento de GPU acelerado por hardware (vale depois de reiniciar)' "New-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -Value 2 -PropertyType DWord -Force | Out-Null"
    }
}

# ============================================================================ 3. terminal

function Install-NerdFonts {
    $fontDir = Join-Path $TargetLocalAppData 'Microsoft\Windows\Fonts'
    $fonts = @(
        @{ Zip = 'JetBrainsMono'; Prefix = 'JetBrainsMonoNerdFont' },
        @{ Zip = 'FiraCode';      Prefix = 'FiraCodeNerdFont' },
        @{ Zip = 'CascadiaMono';  Prefix = 'CaskaydiaMonoNerdFont' }
    )
    foreach ($f in $fonts) {
        $have = @()
        foreach ($d in @($fontDir, (Join-Path $env:SystemRoot 'Fonts'))) {
            if (Test-Path -LiteralPath $d) { $have += @(Get-ChildItem -LiteralPath $d -Filter "$($f.Prefix)-*.ttf" -ErrorAction SilentlyContinue) }
        }
        if ($have.Count -gt 0) { Write-Info "Fonte $($f.Prefix) já instalada."; continue }
        # O download é rede: com home falso (teste) não baixa nada, como o resto do sistema.
        if ($script:WS.FakeHome -and -not $script:WS.DryRun) { Write-Skip "baixar a Nerd Font $($f.Zip) (rede)"; continue }
        $copied = Invoke-FileAction "baixar e instalar a Nerd Font $($f.Zip) em $fontDir (por usuário, sem admin)" {
            try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
            $oldPP = $ProgressPreference
            $ProgressPreference = 'SilentlyContinue'
            $tmp = Join-Path $env:TEMP ('win-setup-font-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Force -Path $tmp | Out-Null
            try {
                $zip = Join-Path $tmp "$($f.Zip).zip"
                Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/$($f.Zip).zip" -OutFile $zip
                $x = Join-Path $tmp 'x'
                Expand-Archive -LiteralPath $zip -DestinationPath $x -Force
                if (-not (Test-Path -LiteralPath $fontDir)) { New-Item -ItemType Directory -Force -Path $fontDir | Out-Null }
                $out = @()
                foreach ($ttf in @(Get-ChildItem -LiteralPath $x -Recurse -Filter '*.ttf' | Where-Object { $_.Name -match ('^' + $f.Prefix + '(Mono)?-') })) {
                    $dst = Join-Path $fontDir $ttf.Name
                    Copy-Item -LiteralPath $ttf.FullName -Destination $dst -Force
                    $out += $dst
                }
                $out
            } finally {
                $ProgressPreference = $oldPP
                Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        if ($copied) {
            foreach ($p in @($copied)) {
                Set-RegValue 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts' ("{0} (TrueType)" -f [IO.Path]::GetFileNameWithoutExtension($p)) $p 'String'
            }
            Write-Info "$($f.Prefix): $(@($copied).Count) arquivos."
        } elseif ($script:WS.DryRun) {
            Write-Dry "registrar os .ttf de $($f.Prefix) em HKCU\Software\Microsoft\Windows NT\CurrentVersion\Fonts"
        }
    }
}

function Install-PowerShellProfile {
    Write-Step 'Perfil PowerShell (eza/bat/rg/zoxide, auto-ls, cc/cc2, prompt pure, conda sob demanda)'
    $src = Join-Path $WinCfg 'powershell\profile.ps1'
    $dst = Join-Path $TargetHome '.config\powershell\profile.ps1'
    Copy-RepoFile $src $dst
    $marker = '# win-setup: carrega o perfil versionado'
    $stub = $marker + " (win-setup/configs/windows/powershell/profile.ps1)`r`n" +
            "`$wsProfile = Join-Path `$HOME '.config\powershell\profile.ps1'`r`n" +
            "if (Test-Path -LiteralPath `$wsProfile) { . `$wsProfile }`r`n"
    foreach ($stubPath in @((Join-Path $Docs 'PowerShell\Microsoft.PowerShell_profile.ps1'), (Join-Path $Docs 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'))) {
        if (Test-Path -LiteralPath $stubPath) {
            $cur = Read-TextFile $stubPath
            if ($cur.TrimStart([char]0xFEFF) -eq $stub) { Write-Info "stub ok: $stubPath"; continue }
            if ($cur -notlike "*$marker*") { Backup-File $stubPath }
        }
        Write-TextFile -Path $stubPath -Content $stub -Bom
    }
    # Sem isso o 5.1 (Restricted por padrão) não carrega perfil nenhum.
    $pol = 'Undefined'
    try { $pol = [string](Get-ExecutionPolicy -Scope CurrentUser) } catch { }
    if ($pol -eq 'RemoteSigned' -or $pol -eq 'Unrestricted' -or $pol -eq 'Bypass') { Write-Info "ExecutionPolicy (CurrentUser) já é $pol." }
    else {
        Invoke-SystemAction 'Set-ExecutionPolicy RemoteSigned -Scope CurrentUser (para carregar o perfil)' {
            Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
        } | Out-Null
    }
}

function Update-WindowsTerminal {
    Write-Step 'Windows Terminal: tema Nava, fundo 62% com blur, Nerd Font, painéis (no lugar do tmux)'
    $wtDir = Join-Path $TargetLocalAppData 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState'
    $wtFile = Join-Path $wtDir 'settings.json'
    $frag = Read-TextFile (Join-Path $WinCfg 'terminal\nava-terminal.json') | ConvertFrom-Json
    $isNew = $false
    if (Test-Path -LiteralPath $wtFile) {
        try { $s = ConvertFrom-JsonLoose (Read-TextFile $wtFile) }
        catch { Write-Warn "settings.json do Windows Terminal não pôde ser lido ($($_.Exception.Message)); nada alterado."; return }
    } else {
        $isNew = $true
        $s = [pscustomobject]@{
            '$help'   = 'https://aka.ms/terminal-documentation'
            '$schema' = 'https://aka.ms/terminal-profiles-schema'
            'actions' = @()
            'keybindings' = @()
            'profiles' = [pscustomobject]@{ 'defaults' = [pscustomobject]@{}; 'list' = @() }
            'schemes' = @()
        }
    }

    foreach ($p in $frag.globals.PSObject.Properties) { Set-JsonProp $s $p.Name $p.Value }

    $pwshGuid = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'
    $winPsGuid = '{61c54bbd-c2c6-5271-96e7-009a87ff44bf}'
    $hasPwsh = (Test-Cmd 'pwsh') -or (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'))
    if ($hasPwsh -or $script:WS.DryRun) { Set-JsonProp $s 'defaultProfile' $pwshGuid }
    elseif (-not $s.PSObject.Properties['defaultProfile']) { Set-JsonProp $s 'defaultProfile' $winPsGuid }

    if (-not $s.PSObject.Properties['profiles']) { Set-JsonProp $s 'profiles' ([pscustomobject]@{ 'defaults' = [pscustomobject]@{}; 'list' = @() }) }
    if ($s.profiles -is [array]) { Set-JsonProp $s 'profiles' ([pscustomobject]@{ 'defaults' = [pscustomobject]@{}; 'list' = @($s.profiles) }) }
    if (-not $s.profiles.PSObject.Properties['defaults'] -or $null -eq $s.profiles.defaults) { Set-JsonProp $s.profiles 'defaults' ([pscustomobject]@{}) }
    foreach ($p in $frag.profileDefaults.PSObject.Properties) { Set-JsonProp $s.profiles.defaults $p.Name $p.Value }

    $names = @($frag.schemes | ForEach-Object { $_.name })
    $schemes = @()
    if ($s.PSObject.Properties['schemes']) { $schemes = @($s.schemes | Where-Object { $_ -and ($names -notcontains $_.name) }) }
    Set-JsonProp $s 'schemes' (@($schemes) + @($frag.schemes))

    $newFormat = $isNew -or [bool]$s.PSObject.Properties['keybindings']
    $unbind = @()
    if ($frag.PSObject.Properties['unbind']) { $unbind = @($frag.unbind) }
    $myKeys = @($frag.actions | ForEach-Object { $_.keys }) + $unbind
    $actions = @()
    if ($s.PSObject.Properties['actions']) {
        $actions = @($s.actions | Where-Object {
            $_ -and -not ($_.PSObject.Properties['id'] -and ([string]$_.id) -like 'User.nava.*') -and
            -not ($_.PSObject.Properties['keys'] -and ($myKeys -contains [string]$_.keys))
        })
    }
    if ($newFormat) {
        $kbs = @()
        if ($s.PSObject.Properties['keybindings']) {
            $kbs = @($s.keybindings | Where-Object { $_ -and ($myKeys -notcontains [string]$_.keys) -and -not (([string]$_.id) -like 'User.nava.*') })
        }
        foreach ($a in $frag.actions) {
            $actions += [pscustomobject]@{ 'command' = $a.command; 'id' = $a.id }
            $kbs += [pscustomobject]@{ 'id' = $a.id; 'keys' = $a.keys }
        }
        # id null desliga a tecla no terminal (ela vai direto para o app)
        foreach ($k in $unbind) { $kbs += [pscustomobject]@{ 'id' = $null; 'keys' = $k } }
        Set-JsonProp $s 'keybindings' @($kbs)
    } else {
        foreach ($a in $frag.actions) { $actions += [pscustomobject]@{ 'command' = $a.command; 'id' = $a.id; 'keys' = $a.keys } }
        foreach ($k in $unbind) { $actions += [pscustomobject]@{ 'command' = 'unbound'; 'keys' = $k } }
    }
    Set-JsonProp $s 'actions' @($actions)

    $json = $s | ConvertTo-Json -Depth 32
    if ((Test-Path -LiteralPath $wtFile) -and ((Read-TextFile $wtFile) -eq $json)) { Write-Info 'Windows Terminal já configurado.'; return }
    Backup-File $wtFile
    Write-TextFile -Path $wtFile -Content $json
    if ($isNew) { if (-not $script:WS.DryRun) { Write-Info 'settings.json novo criado (o Windows Terminal completa os perfis ao abrir).' } }
}

function Install-AlacrittyConfig {
    $dstDir = Join-Path $TargetAppData 'alacritty'
    $override = Join-Path $WinCfg 'alacritty\alacritty.toml'
    $themeSrc = Join-Path $Common 'alacritty\themes'
    if (Test-Path -LiteralPath $themeSrc) { Invoke-Robocopy $themeSrc (Join-Path $dstDir 'themes') | Out-Null }
    $appFwd = $TargetAppData -replace '\\', '/'
    if (Test-Path -LiteralPath $override) {
        $content = (Read-TextFile $override).Replace('__APPDATA__', $appFwd)
    } else {
        # Gera a versão Windows a partir do alacritty.toml do Linux (mesmo visual)
        $t = (Read-TextFile (Join-Path $Common 'alacritty\alacritty.toml')) -replace "`r`n", "`n"
        $t = $t.Replace('import = ["~/.config/alacritty/themes/noctalia.toml"]', ('import = ["{0}/alacritty/themes/noctalia.toml"]' -f '__APPDATA__'))
        $t = $t.Replace('family = "monospace"', 'family = "JetBrainsMono Nerd Font"')
        $t = $t.Replace('Alacritty@CachyOS', 'Alacritty@Windows')
        $t = ($t -split "`n" | Where-Object { $_ -notmatch '^WINIT_X11_SCALE_FACTOR' }) -join "`n"
        $shell = 'powershell.exe'
        if ((Test-Cmd 'pwsh') -or (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe')) -or $script:WS.DryRun) { $shell = 'pwsh.exe' }
        $t = $t.TrimEnd() + "`n`n# win-setup: shell do Windows`n[terminal.shell]`nprogram = `"$shell`"`nargs = [`"-NoLogo`"]`n"
        $content = $t.Replace('__APPDATA__', $appFwd)
    }
    $dst = Join-Path $dstDir 'alacritty.toml'
    if ((Test-Path -LiteralPath $dst) -and ((Read-TextFile $dst) -eq $content)) { Write-Info 'Alacritty já configurado.'; return }
    Backup-File $dst
    Write-TextFile -Path $dst -Content $content
    if (-not $script:WS.DryRun) { Write-Info "Alacritty: $dst" }
}

function Invoke-SectionTerminal {
    Write-Step 'Terminal e shell (kitty + fish -> Windows Terminal + PowerShell 7)'
    Install-App -Id 'Microsoft.PowerShell' -Name 'PowerShell 7' -Probe @('pwsh', '%ProgramFiles%\PowerShell\7\pwsh.exe') | Out-Null
    Install-App -Id 'Microsoft.WindowsTerminal' -Name 'Windows Terminal' -Probe @('wt') | Out-Null
    Install-App -Id 'Alacritty.Alacritty' -Name 'Alacritty' -Probe @('alacritty', '%ProgramFiles%\Alacritty\alacritty.exe') | Out-Null

    Write-Step 'Ferramentas de linha de comando'
    $cli = @(
        @('eza-community.eza', 'eza', 'eza'),
        @('sharkdp.bat', 'bat', 'bat'),
        @('BurntSushi.ripgrep.MSVC', 'ripgrep', 'rg'),
        @('junegunn.fzf', 'fzf', 'fzf'),
        @('ajeetdsouza.zoxide', 'zoxide', 'zoxide'),
        @('aristocratos.btop4win', 'btop', 'btop'),
        @('Fastfetch-cli.Fastfetch', 'fastfetch', 'fastfetch'),
        @('yt-dlp.yt-dlp', 'yt-dlp', 'yt-dlp'),
        @('Gyan.FFmpeg', 'ffmpeg', 'ffmpeg'),
        @('jqlang.jq', 'jq', 'jq')
    )
    foreach ($c in $cli) { Install-App -Id $c[0] -Name $c[1] -Probe @($c[2]) | Out-Null }
    Update-SessionPath

    Write-Step 'Nerd Fonts (JetBrains Mono, FiraCode, Caskaydia Mono)'
    Install-NerdFonts

    Install-PowerShellProfile
    Update-WindowsTerminal

    Write-Step 'Configs de apps de terminal'
    Install-AlacrittyConfig
    # yt-dlp: node como runtime JS, só mp4 em ~/Downloads (mesmo arquivo do Linux)
    Copy-RepoFile (Join-Path $Common 'yt-dlp\config') (Join-Path $TargetAppData 'yt-dlp\config')
    # btop4win lê btop.conf e themes\ da pasta do executável
    $btop = Get-Command btop -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($btop -and -not $script:WS.FakeHome) {
        $btopDir = Split-Path -Parent $btop.Source
        if (-not (Test-Path -LiteralPath (Join-Path $btopDir 'btop.conf'))) {
            Invoke-SystemAction "copiar btop.conf + tema noctalia para $btopDir" {
                Copy-Item -LiteralPath (Join-Path $Common 'btop\btop.conf') -Destination (Join-Path $btopDir 'btop.conf') -Force
                $td = Join-Path $btopDir 'themes'
                if (-not (Test-Path -LiteralPath $td)) { New-Item -ItemType Directory -Force -Path $td | Out-Null }
                Copy-Item -Path (Join-Path $Common 'btop\themes\*') -Destination $td -Force
            } | Out-Null
        } else { Write-Info "btop.conf já existe em $btopDir (mantido)." }
    } elseif ($script:WS.FakeHome) { Write-Skip 'btop.conf vai na pasta do btop4win (fora do home)' }
    else { Write-Info 'btop ainda não está no PATH: rode a seção de novo depois de abrir um terminal novo para copiar o btop.conf.' }

    Write-Step 'Papéis de parede e scripts'
    foreach ($w in @('wallpaper.jpg', 'wallpaper-pb.jpg')) {
        Copy-RepoFile (Join-Path $Common "wallpapers\$w") (Join-Path $Pictures $w) -NoBackup
    }
    if (Test-Path -LiteralPath (Join-Path $WinCfg 'scripts')) {
        foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $WinCfg 'scripts') -File)) {
            Copy-RepoFile $f.FullName (Join-Path $LocalBin $f.Name) -NoBackup
        }
    }
    Write-Info 'Tmux não tem versão nativa: use os painéis do Windows Terminal (Alt+Shift+= divide ao lado, Alt+Shift+- divide abaixo, Alt+setas troca, Alt+Z zoom). No WSL o tmux.conf do repo funciona.'
}

# ============================================================================ 4. apps

function Invoke-SectionApps {
    Write-Step 'Aplicativos'
    Install-App -Id 'Mozilla.Firefox.pt-BR' -Name 'Firefox' -Probe @('%ProgramFiles%\Mozilla Firefox\firefox.exe') | Out-Null
    Install-App -Id 'Discord.Discord' -Name 'Discord' -Probe @('%LOCALAPPDATA%\Discord\Update.exe') | Out-Null
    Install-App -Id 'Microsoft.VisualStudioCode' -Name 'VS Code' -Probe @('code', '%LOCALAPPDATA%\Programs\Microsoft VS Code\Code.exe') | Out-Null
    Install-App -Id 'Spotify.Spotify' -Name 'Spotify' -Probe @('%APPDATA%\Spotify\Spotify.exe') -NoElevated | Out-Null
    Install-App -Id 'Microsoft.PowerToys' -Name 'PowerToys (launcher, color picker)' -Probe @('%LOCALAPPDATA%\PowerToys\PowerToys.exe', '%ProgramFiles%\PowerToys\PowerToys.exe') | Out-Null
    Install-App -Id 'AprilNEA.OpenLogi' -Name 'OpenLogi (MX Master)' -Probe @('%LOCALAPPDATA%\Programs\OpenLogi\openlogi-agent.exe') | Out-Null
    Install-App -Id 'nekename.OpenDeck' -Name 'OpenDeck (Stream Deck)' -Probe @('%ProgramFiles%\OpenDeck\opendeck.exe', '%LOCALAPPDATA%\OpenDeck\opendeck.exe') | Out-Null
    # Já usados neste Windows (winget export): ficam no setup para a próxima máquina
    Install-App -Id 'Obsidian.Obsidian' -Name 'Obsidian' -Probe @('%LOCALAPPDATA%\Programs\Obsidian\Obsidian.exe') | Out-Null
    Install-App -Id 'Notepad++.Notepad++' -Name 'Notepad++' -Probe @('%ProgramFiles%\Notepad++\notepad++.exe') | Out-Null
    Install-App -Id 'VideoLAN.VLC' -Name 'VLC' -Probe @('%ProgramFiles%\VideoLAN\VLC\vlc.exe') | Out-Null
    Install-App -Id 'AntibodySoftware.WizTree' -Name 'WizTree' -Probe @('%ProgramFiles%\WizTree\WizTree64.exe') | Out-Null
    Install-App -Id 'TheDocumentFoundation.LibreOffice' -Name 'LibreOffice' -Probe @('%ProgramFiles%\LibreOffice\program\soffice.exe') | Out-Null
    Install-App -Id 'OpenRGB.OpenRGB' -Name 'OpenRGB (iluminação, no lugar do teclado-cor)' | Out-Null

    Write-Step 'VS Code: settings, keybindings, mcp, snippets'
    $codeUser = Join-Path $TargetAppData 'Code\User'
    foreach ($f in @('settings.json', 'keybindings.json', 'mcp.json')) {
        $src = Join-Path $Common "vscode\User\$f"
        if (Test-Path -LiteralPath $src) { Copy-RepoFile $src (Join-Path $codeUser $f) }
    }
    $snip = Join-Path $Common 'vscode\User\snippets'
    if (Test-Path -LiteralPath $snip) { Invoke-Robocopy $snip (Join-Path $codeUser 'snippets') | Out-Null }

    Write-Step 'OpenLogi: botão de gesto = tocar/pausar (o media-toggle do Linux)'
    # Mesma semente de configs/common/openlogi/config.toml (o agente completa o resto na 1ª vez),
    # com o comando do Linux trocado por uma tecla de mídia Play/Pause (VK 179).
    $olCfg = Join-Path $TargetHome '.config\openlogi\config.toml'
    $olSeed = Join-Path $Common 'openlogi\config.toml'
    if (Test-Path -LiteralPath $olCfg) { Write-Info "OpenLogi já configurado ($olCfg mantido)." }
    elseif (Test-Path -LiteralPath $olSeed) {
        $serial = $null
        $olCli = Find-FirstPath @('%LOCALAPPDATA%\Programs\OpenLogi\bin\openlogi.exe')
        if ($script:WS.FakeHome) { Write-Skip 'openlogi list (procura o serial do mouse)' }
        elseif ($olCli) {
            try { $o = (& $olCli list 2>$null) -join "`n"; if ($o -match 'serial=([0-9A-Za-z]+)') { $serial = $Matches[1].ToLower() } } catch { }
            $global:LASTEXITCODE = 0
        }
        if ($serial) {
            $winCmd = "'powershell.exe -NoProfile -WindowStyle Hidden -Command `"(New-Object -ComObject WScript.Shell).SendKeys([char]179)`"'"
            $seed = (Read-TextFile $olSeed).Replace('serial:__SERIAL__', "serial:$serial").Replace('"$HOME/.local/bin/media-toggle"', $winCmd)
            Write-TextFile -Path $olCfg -Content (($seed -replace "`r`n", "`n"))
        } elseif (-not $script:WS.FakeHome) {
            Write-Info 'OpenLogi: nenhum mouse encontrado com `openlogi list`; ligue o MX Master e rode a seção apps de novo para o botão de gesto.'
        }
    }

    Write-Step 'OpenDeck: perfis e configurações de plugins (plugins/ não vêm do repo)'
    $od = Join-Path $Common 'opendeck'
    if (Test-Path -LiteralPath $od) { Invoke-Robocopy $od (Join-Path $TargetAppData 'opendeck') -ExcludeDirs @('plugins') | Out-Null }

    # Navegador padrão: o Windows não deixa um script trocar; só abre a tela certa.
    $prog = ''
    try { $prog = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice' -ErrorAction Stop).ProgId } catch { }
    if ($prog -like 'FirefoxURL*') { Write-Info 'Firefox já é o navegador padrão.' }
    else {
        Write-Info "Navegador padrão atual: '$prog'. O Windows bloqueia a troca por script: escolha o Firefox em Configurações > Aplicativos > Aplicativos padrão."
        Invoke-SystemAction 'abrir Configurações > Aplicativos padrão' { Start-Process 'ms-settings:defaultapps' } | Out-Null
    }
    Write-Info 'Nemo -> Explorador de Arquivos, gnome-text-editor -> Bloco de Notas, gnome-calculator -> Calculadora (nativos).'
}

# ============================================================================ 5. claude

function Invoke-SectionClaude {
    Write-Step 'Restaurando o Claude Code'
    $claudeSrc = Join-Path $Common 'claude'
    $claudeDir = Join-Path $TargetHome '.claude'

    $claudeExe = Join-Path $LocalBin 'claude.exe'
    if ((Test-Cmd 'claude') -or (Test-Path -LiteralPath $claudeExe)) { Write-Info 'Claude Code já instalado.' }
    else {
        Invoke-SystemAction 'instalar o Claude Code (irm https://claude.ai/install.ps1 | iex)' {
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command 'irm https://claude.ai/install.ps1 | iex' | Out-Host
            $global:LASTEXITCODE = 0
        } | Out-Null
        Update-SessionPath
        if ((Test-Path -LiteralPath $LocalBin) -and (($env:Path -split ';') -notcontains $LocalBin)) { $env:Path = "$LocalBin;$env:Path" }
    }

    foreach ($d in @($claudeDir, (Join-Path $claudeDir 'skills'), (Join-Path $claudeDir 'hooks'))) { New-Dir $d }

    # Regras globais: um AGENTS.md em ~\.agents, ligado em todos os agentes.
    $agentsSrc = Join-Path $Common 'agents'
    $agentsDir = Join-Path $TargetHome '.agents'
    if (Test-Path -LiteralPath $agentsSrc) {
        foreach ($d in @((Join-Path $agentsDir 'memory'), (Join-Path $agentsDir 'skills'), (Join-Path $TargetHome '.codex'), (Join-Path $TargetHome '.gemini\config'))) { New-Dir $d }
        foreach ($md in @(Get-ChildItem -LiteralPath $agentsSrc -Filter '*.md' -File)) {
            Copy-RepoFile $md.FullName (Join-Path $agentsDir $md.Name) -NoBackup
        }
        $agentsMd = Join-Path $agentsDir 'AGENTS.md'
        foreach ($link in @((Join-Path $claudeDir 'CLAUDE.md'), (Join-Path $TargetHome '.codex\AGENTS.md'), (Join-Path $TargetHome '.gemini\config\AGENTS.md'), (Join-Path $TargetHome '.gemini\AGENTS.md'))) {
            New-FileLink -Link $link -Target $agentsMd
        }
        $mem = Join-Path $agentsDir 'memory\MEMORY.md'
        if (-not (Test-Path -LiteralPath $mem)) {
            $memText = @'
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
'@
            Write-TextFile -Path $mem -Content (($memText -replace "`r`n", "`n") + "`n")
        }
        Write-Info '~\.agents ligado no Claude, Codex e Antigravity.'
    }

    # settings.json do Windows (hooks em PowerShell; os hooks Linux de orca/herdr/claude-hop ficam de fora)
    $tpl = Join-Path $WinCfg 'claude\settings.json'
    $settings = (Read-TextFile $tpl).Replace('__HOME__', $HomeFwd)
    $settingsDst = Join-Path $claudeDir 'settings.json'
    if ((Test-Path -LiteralPath $settingsDst) -and ((Read-TextFile $settingsDst) -eq $settings)) { Write-Info 'settings.json já atualizado.' }
    else { Backup-File $settingsDst; Write-TextFile -Path $settingsDst -Content $settings }
    # Ctrl+V cola print, como no Linux (no Windows o padrão do Claude Code é Alt+V);
    # o Windows Terminal repassa o Ctrl+V porque o setup tira a tecla dele (seção terminal)
    Copy-RepoFile (Join-Path $WinCfg 'claude\keybindings.json') (Join-Path $claudeDir 'keybindings.json')

    foreach ($d in @('hooks', 'agents', 'commands', 'skills', 'skills-off')) {
        $src = Join-Path $claudeSrc $d
        if (Test-Path -LiteralPath $src) { Invoke-Robocopy $src (Join-Path $claudeDir $d) | Out-Null }
    }
    $winHooks = Join-Path $WinCfg 'claude\hooks'
    if (Test-Path -LiteralPath $winHooks) {
        foreach ($f in @(Get-ChildItem -LiteralPath $winHooks -File)) { Copy-RepoFile $f.FullName (Join-Path $claudeDir "hooks\$($f.Name)") -NoBackup }
    }
    Write-Info 'Skills, hooks, agents, commands e settings copiados.'

    # Notificação nativa do Claude desligada (os hooks já notificam na hora). Feche o Claude antes.
    $cj = Join-Path $TargetHome '.claude.json'
    if (Test-Path -LiteralPath $cj) {
        $t = Read-TextFile $cj
        $n = $t
        if ($t -match '"preferredNotifChannel"\s*:\s*"[^"]*"') {
            $n = [regex]::Replace($t, '"preferredNotifChannel"\s*:\s*"[^"]*"', '"preferredNotifChannel": "notifications_disabled"')
        } elseif ($t.Trim() -eq '{}') {
            $n = '{"preferredNotifChannel": "notifications_disabled"}'
        } else {
            $n = ([regex]'^\s*\{').Replace($t, "{`n  `"preferredNotifChannel`": `"notifications_disabled`",", 1)
        }
        if ($n -ne $t) { Backup-File $cj; Write-TextFile -Path $cj -Content $n; if (-not $script:WS.DryRun) { Write-Info '.claude.json: preferredNotifChannel = notifications_disabled' } }
    }

    # Plugins: marketplaces do manifest + só os plugins que o settings.json habilita
    $pluginsDir = Join-Path $WinCfg 'claude\plugins'
    if (-not (Test-Path -LiteralPath (Join-Path $pluginsDir 'known_marketplaces.json'))) { $pluginsDir = Join-Path $claudeSrc 'plugins' }
    $km = Join-Path $pluginsDir 'known_marketplaces.json'
    if ((Test-Path -LiteralPath $km) -and ((Test-Cmd 'claude') -or $script:WS.DryRun -or $script:WS.FakeHome)) {
        $kmj = Read-TextFile $km | ConvertFrom-Json
        foreach ($p in $kmj.PSObject.Properties) {
            $srcInfo = $p.Value.source
            if ($srcInfo -and $srcInfo.source -eq 'github') {
                $repo = $srcInfo.repo
                Invoke-SystemAction "claude plugin marketplace add $repo" {
                    & claude plugin marketplace add $repo 2>&1 | Out-Null
                    if ($LASTEXITCODE -eq 0) { Write-Info "marketplace: $repo" }
                    $global:LASTEXITCODE = 0
                } | Out-Null
            }
        }
        $sj = $settings | ConvertFrom-Json
        if ($sj.PSObject.Properties['enabledPlugins']) {
            foreach ($p in $sj.enabledPlugins.PSObject.Properties) {
                if ($p.Value -eq $true) {
                    $plugin = $p.Name
                    Invoke-SystemAction "claude plugin install $plugin --scope user" {
                        & claude plugin install $plugin --scope user 2>&1 | Out-Null
                        if ($LASTEXITCODE -eq 0) { Write-Info "plugin: $plugin" } else { Write-Warn "plugin $plugin não instalou" }
                        $global:LASTEXITCODE = 0
                    } | Out-Null
                }
            }
        }
    } else {
        Write-Warn 'claude não está no PATH (abra um terminal novo) ou sem manifest de plugins: plugins pulados. Rode a seção claude de novo.'
    }
    Write-Info 'Telegram (/tg) não portado: depende de tmux + bun em sessão de fundo (veja o README).'

    # Antigravity (agy): skills ligadas uma a uma (junction), subagents convertidos, hook Stop
    $gConfig = Join-Path $TargetHome '.gemini\config'
    $gSkills = Join-Path $gConfig 'skills'
    $aSkills = Join-Path $agentsDir 'skills'
    foreach ($d in @($gSkills, (Join-Path $gConfig 'agents'), $aSkills)) { New-Dir $d }
    Remove-DanglingLinks $gSkills
    Remove-DanglingLinks $aSkills
    $liveSkills = Join-Path $claudeDir 'skills'
    $skillSrcDir = $liveSkills
    if (-not (Test-Path -LiteralPath $liveSkills)) { $skillSrcDir = Join-Path $claudeSrc 'skills' }
    foreach ($s in @(Get-ChildItem -LiteralPath $skillSrcDir -Directory -ErrorAction SilentlyContinue)) {
        if ($s.Name -eq 'synced' -or $s.Name -eq 'gstack') { continue }
        if (-not (Test-Path -LiteralPath (Join-Path $s.FullName 'SKILL.md'))) { continue }
        $target = Join-Path $liveSkills $s.Name
        New-DirLink -Link (Join-Path $gSkills $s.Name) -Target $target
        if (-not (Test-IsReparsePoint $s.FullName) -and -not (Test-Path -LiteralPath (Join-Path $aSkills $s.Name))) {
            New-DirLink -Link (Join-Path $aSkills $s.Name) -Target $target
        }
    }
    $agyAgents = Join-Path $Common 'antigravity\agents'
    if (Test-Path -LiteralPath $agyAgents) {
        foreach ($f in @(Get-ChildItem -LiteralPath $agyAgents -Filter '*.md' -File)) { Copy-RepoFile $f.FullName (Join-Path $gConfig "agents\$($f.Name)") -NoBackup }
    }
    $agyHooks = Join-Path $WinCfg 'antigravity\hooks.json'
    if (Test-Path -LiteralPath $agyHooks) {
        $h = (Read-TextFile $agyHooks).Replace('__HOME__', $HomeFwd)
        $hDst = Join-Path $gConfig 'hooks.json'
        if (-not ((Test-Path -LiteralPath $hDst) -and ((Read-TextFile $hDst) -eq $h))) { Write-TextFile -Path $hDst -Content $h }
    }
    Write-Info 'Antigravity: skills ligadas, subagents e hook Stop copiados.'

    # Codex: só cria se não existir (o Codex grava projetos confiáveis nele)
    $codexDst = Join-Path $TargetHome '.codex\config.toml'
    if (-not (Test-Path -LiteralPath $codexDst)) { Copy-RepoFile (Join-Path $WinCfg 'codex\config.toml') $codexDst -NoBackup }
    else { Write-Info 'Codex config.toml já existe (mantido).' }

    # gstack: repo próprio, grande demais para versionar aqui
    $ext = Join-Path $claudeSrc 'external-skills.json'
    $gstackDir = Join-Path $claudeDir 'skills\gstack'
    if ((Test-Path -LiteralPath $ext) -and -not (Test-Path -LiteralPath $gstackDir)) {
        if (Confirm-Sub 'Clonar o skill gstack (~1,6 GB depois de instalado)?' ([bool]$IncludeGstack)) {
            $g = Read-TextFile $ext | ConvertFrom-Json
            $repo = $g.gstack.repo
            $commit = $g.gstack.commit
            Invoke-SystemAction "git clone $repo (commit $commit)" {
                & git clone $repo $gstackDir | Out-Host
                & git -C $gstackDir checkout $commit 2>$null | Out-Host
                if (Test-Cmd 'bun') { Push-Location $gstackDir; & bun install | Out-Host; Pop-Location }
                else { Write-Warn 'bun não instalado: rode `bun install` em ~\.claude\skills\gstack depois (winget install Oven-sh.Bun).' }
                $global:LASTEXITCODE = 0
            } | Out-Null
        }
    }
    Write-Info 'claude-preview e claude-hop dependem do kitty (splits por socket): não portados no Windows.'
}

# ============================================================================ 6. dev

function Invoke-SectionDev {
    Write-Step 'Docker Desktop (sob demanda, como o docker.socket)'
    Install-App -Id 'Docker.DockerDesktop' -Name 'Docker Desktop' -Probe @('%ProgramFiles%\Docker\Docker\Docker Desktop.exe') | Out-Null
    $ds = Join-Path $TargetAppData 'Docker\settings-store.json'
    if (Test-Path -LiteralPath $ds) {
        try {
            $j = Read-TextFile $ds | ConvertFrom-Json
            if ($j.PSObject.Properties['AutoStart'] -and $j.AutoStart -eq $false) { Write-Info 'Docker Desktop já não inicia com o Windows.' }
            else {
                Set-JsonProp $j 'AutoStart' $false
                Backup-File $ds
                Write-TextFile -Path $ds -Content ($j | ConvertTo-Json -Depth 32)
            }
        } catch { Write-Warn "settings-store.json do Docker ilegível: $($_.Exception.Message)" }
    } else {
        # O Docker Desktop guarda só o que difere do padrão neste arquivo.
        Write-TextFile -Path $ds -Content "{`n  `"AutoStart`": false`n}`n"
    }
    Remove-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'Docker Desktop'
    Write-Info 'GPU no Docker: o backend WSL2 já expõe a NVIDIA (docker run --gpus all); não precisa do nvidia-container-toolkit.'

    Write-Step 'WSL2'
    $wslOk = $false
    if (Test-Cmd 'wsl') {
        & wsl.exe --status 2>&1 | Out-Null
        $wslOk = ($LASTEXITCODE -eq 0)
        $global:LASTEXITCODE = 0
    }
    if ($wslOk) { Write-Info 'WSL já habilitado.' }
    else { Add-AdminAction 'Habilitar o WSL2 (wsl --install --no-distribution; reinicie depois)' 'wsl.exe --install --no-distribution' }

    Write-Step 'Miniconda3 em ~\miniconda3 (sem conda init: o perfil carrega o conda na primeira chamada)'
    $condaDir = Join-Path $RealHome 'miniconda3'
    Install-App -Id 'Anaconda.Miniconda3' -Name 'Miniconda3' -Probe @((Join-Path $condaDir 'Scripts\conda.exe')) `
        -ExtraArgs @('--override', "/InstallationType=JustMe /AddToPath=0 /RegisterPython=0 /S /D=$condaDir") | Out-Null
    Write-Info 'Não rode `conda init powershell`: ele põe o hook lento de volta no perfil.'
}

# ============================================================================ 7. otimizações

function Get-AccentPalette([string]$Hex) {
    $Hex = $Hex.TrimStart('#')
    $r = [Convert]::ToInt32($Hex.Substring(0, 2), 16)
    $g = [Convert]::ToInt32($Hex.Substring(2, 2), 16)
    $b = [Convert]::ToInt32($Hex.Substring(4, 2), 16)
    $factors = @(0.55, 0.35, 0.18, 0.0, -0.18, -0.35, -0.55, -0.7)
    $bytes = New-Object byte[] 32
    $colors = @()
    for ($i = 0; $i -lt 8; $i++) {
        $f = $factors[$i]
        $c = @($r, $g, $b) | ForEach-Object {
            if ($f -ge 0) { [int][Math]::Round($_ + (255 - $_) * $f) } else { [int][Math]::Round($_ * (1 + $f)) }
        }
        $bytes[$i * 4] = [byte]$c[0]; $bytes[$i * 4 + 1] = [byte]$c[1]; $bytes[$i * 4 + 2] = [byte]$c[2]; $bytes[$i * 4 + 3] = 0
        $colors += , $c
    }
    return @{ Bytes = $bytes; Colors = $colors }
}

function Set-StartupDisabled {
    # Mesma coisa que desligar em Gerenciador de Tarefas > Aplicativos de inicialização.
    $patterns = @('Steam', 'electron.app.CurseForge', 'Overwolf', 'RiotClient', 'TaskBarHero', 'Battle.net', 'OneDrive',
        'Spotify', 'Discord', 'EpicGamesLauncher', 'Docker Desktop', 'MicrosoftEdgeAutoLaunch_*', 'com.squirrel.Teams.Teams', 'CurseForge')
    $approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
    $names = @()
    try { $names += @((Get-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction Stop).GetValueNames()) } catch { }
    $done = @()
    foreach ($n in ($names | Sort-Object -Unique)) {
        $hit = $false
        foreach ($p in $patterns) { if ($n -like $p) { $hit = $true } }
        if (-not $hit) { continue }
        $cur = $null
        try { $cur = (Get-ItemProperty -LiteralPath $approved -Name $n -ErrorAction Stop).$n } catch { }
        if ($cur -and $cur.Length -gt 0 -and ($cur[0] -band 1) -eq 1) { $done += "$n (já desligado)"; continue }
        Set-RegValue $approved $n ([byte[]](3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)) 'Binary'
        $done += $n
    }
    if ($done.Count -gt 0) { Write-Info ("Inicialização desligada: " + ($done -join ', ')) }
    else { Write-Info 'Nenhum app da lista de inicialização encontrado.' }
}

function Invoke-SectionOtimizacoes {
    Write-Step 'Tema escuro, transparência e cor de destaque (palette Obsidiana)'
    $pers = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    Set-RegValue $pers 'AppsUseLightTheme' 0
    Set-RegValue $pers 'SystemUsesLightTheme' 0
    Set-RegValue $pers 'EnableTransparency' 1
    Set-RegValue $pers 'ColorPrevalence' 0
    Set-RegValue 'HKCU:\Control Panel\Desktop' 'AutoColorization' '0' 'String'
    $accentHex = '#8fa8f5'   # mPrimary da palette Obsidiana (nava-tema azul)
    $pal = Get-AccentPalette $accentHex
    $base = $pal.Colors[3]; $start = $pal.Colors[5]
    $abgr = New-Dword 255 $base[2] $base[1] $base[0]
    $abgrStart = New-Dword 255 $start[2] $start[1] $start[0]
    $argb = New-Dword 196 $base[0] $base[1] $base[2]
    $acc = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
    Set-RegValue $acc 'AccentPalette' $pal.Bytes 'Binary'
    Set-RegValue $acc 'AccentColorMenu' $abgr
    Set-RegValue $acc 'StartColorMenu' $abgrStart
    $dwm = 'HKCU:\Software\Microsoft\Windows\DWM'
    Set-RegValue $dwm 'AccentColor' $abgr
    Set-RegValue $dwm 'ColorizationColor' $argb
    Set-RegValue $dwm 'ColorizationAfterglow' $argb
    Set-RegValue $dwm 'ColorPrevalence' 0

    Write-Step 'Explorador e barra de tarefas'
    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Set-RegValue $adv 'HideFileExt' 0                    # mostrar extensões
    Set-RegValue $adv 'Hidden' 1                         # mostrar ocultos
    Set-RegValue $adv 'LaunchTo' 1                       # abrir em Este Computador
    Set-RegValue $adv 'ShowTaskViewButton' 0
    Set-RegValue $adv 'TaskbarMn' 0                      # chat
    Set-RegValue $adv 'ShowCopilotButton' 0
    Set-RegValue $adv 'DisablePreviewDesktop' 1
    Set-RegValue $adv 'Start_TrackProgs' 0
    Set-RegValue $adv 'Start_IrisRecommendations' 0      # recomendações no Iniciar
    Set-RegValue $adv 'Start_AccountNotifications' 0
    Set-RegValue $adv 'ShowSyncProviderNotifications' 0  # anúncios no Explorer
    Set-RegValue $adv 'Start_Layout' 1                   # mais fixados no Iniciar
    $da = $null
    try { $da = (Get-ItemProperty $adv -Name TaskbarDa -ErrorAction Stop).TaskbarDa } catch { }
    if ($da -ne 0) {
        # Widgets: no 24H2+ esta chave é protegida (UCPD) e pode dar acesso negado.
        Set-RegValue $adv 'TaskbarDa' 0
    }

    Write-Step 'Busca do Iniciar sem resultados da web/Bing'
    $search = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
    Set-RegValue $search 'BingSearchEnabled' 0
    Set-RegValue $search 'SearchboxTaskbarMode' 0
    $polVal = $null
    try { $polVal = (Get-ItemProperty 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' -Name DisableSearchBoxSuggestions -ErrorAction Stop).DisableSearchBoxSuggestions } catch { }
    if ($polVal -ne 1) {
        Add-AdminAction 'Política DisableSearchBoxSuggestions = 1 (busca do Iniciar sem web)' "New-Item -Path 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' -Force | Out-Null; New-ItemProperty -Path 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' -Name DisableSearchBoxSuggestions -Value 1 -PropertyType DWord -Force | Out-Null"
    } else { Write-Info 'Sugestões da web na busca já desligadas.' }

    Write-Step 'Sem anúncios, sugestões e apps instalados sozinhos'
    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    foreach ($n in @('SubscribedContent-338389Enabled', 'SubscribedContent-338387Enabled', 'SubscribedContent-310093Enabled',
            'SubscribedContent-338388Enabled', 'SubscribedContent-338393Enabled', 'SubscribedContent-353694Enabled',
            'SubscribedContent-353696Enabled', 'SubscribedContent-353698Enabled', 'SubscribedContent-88000326Enabled',
            'SystemPaneSuggestionsEnabled', 'SilentInstalledAppsEnabled', 'SoftLandingEnabled',
            'RotatingLockScreenEnabled', 'RotatingLockScreenOverlayEnabled')) {
        Set-RegValue $cdm $n 0
    }
    Set-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0
    Set-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0

    Write-Step 'Mouse sem aceleração (accel_profile = flat) e repetição de teclado rápida'
    $mouse = 'HKCU:\Control Panel\Mouse'
    Set-RegValue $mouse 'MouseSpeed' '0' 'String'
    Set-RegValue $mouse 'MouseThreshold1' '0' 'String'
    Set-RegValue $mouse 'MouseThreshold2' '0' 'String'
    Invoke-SystemAction 'aplicar mouse sem aceleração agora (SPI_SETMOUSE)' {
        Initialize-Native
        [void][WSNative]::SystemParametersInfoInts(4, 0, [int[]](0, 0, 0), 3)
    } | Out-Null
    Write-Step 'Foco segue o mouse (janela sob o cursor fica ativa, sem subir para frente e sem atraso)'
    Invoke-SystemAction 'ativar foco ao passar o mouse (SPI_SETACTIVEWINDOWTRACKING)' {
        Initialize-Native
        [void][WSNative]::SystemParametersInfoPtr(0x1001, 0, [IntPtr]1, 3)  # ativa
        [void][WSNative]::SystemParametersInfoPtr(0x100D, 0, [IntPtr]0, 3)  # não traz a janela para frente
        [void][WSNative]::SystemParametersInfoPtr(0x2003, 0, [IntPtr]0, 3)  # atraso 0 ms
    } | Out-Null
    Set-RegValue 'HKCU:\Control Panel\Keyboard' 'KeyboardDelay' '1' 'String'
    Set-RegValue 'HKCU:\Control Panel\Keyboard' 'KeyboardSpeed' '31' 'String'

    Write-Step 'Plano de energia Alto desempenho'
    $hp = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    $active = (& powercfg /getactivescheme 2>$null) -join ' '
    if ($active -match $hp) { Write-Info 'Alto desempenho já ativo.' }
    else {
        $plans = (& powercfg /list 2>$null) -join ' '
        if ($plans -notmatch $hp) {
            Invoke-SystemAction "powercfg /duplicatescheme $hp $hp (plano escondido em alguns PCs)" { & powercfg /duplicatescheme $hp $hp | Out-Null } | Out-Null
        }
        $okHp = Invoke-SystemAction "powercfg /setactive $hp" { & powercfg /setactive $hp | Out-Null; $r = ($LASTEXITCODE -eq 0); $global:LASTEXITCODE = 0; $r }
        if ($okHp -eq $false) { Add-AdminAction 'Ativar o plano Alto desempenho' "powercfg /setactive $hp" }
    }

    Write-Step 'Sensor de Armazenamento semanal (no lugar do paccache.timer)'
    $sp = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy'
    Set-RegValue $sp '01' 1       # ligado
    Set-RegValue $sp '2048' 7     # roda toda semana
    Set-RegValue $sp '04' 1       # temporários dos apps
    Set-RegValue $sp '08' 1       # lixeira
    Set-RegValue $sp '256' 30     # ... arquivos com mais de 30 dias
    Set-RegValue $sp '32' 0       # Downloads: nunca
    Set-RegValue $sp '512' 0

    Write-Step 'Limpeza semanal agendada (temporários do usuário com mais de 7 dias)'
    $cleanSrc = Join-Path $WinCfg 'scripts\limpeza-semanal.ps1'
    $cleanDst = Join-Path $LocalBin 'limpeza-semanal.ps1'
    Copy-RepoFile $cleanSrc $cleanDst -NoBackup
    $taskName = 'win-setup limpeza semanal'
    $existing = $null
    try { $existing = Get-ScheduledTask -TaskName $taskName -ErrorAction Stop } catch { }
    if ($existing) { Write-Info "Tarefa '$taskName' já existe." }
    else {
        Invoke-SystemAction "tarefa agendada '$taskName' (domingo 12:00)" {
            $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f $cleanDst)
            $trg = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At '12:00'
            $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
            $pr = New-ScheduledTaskPrincipal -UserId ('{0}\{1}' -f $env:USERDOMAIN, $env:USERNAME) -LogonType Interactive -RunLevel Limited
            Register-ScheduledTask -TaskName $taskName -Action $act -Trigger $trg -Settings $set -Principal $pr -Force | Out-Null
            Write-Info "Tarefa '$taskName' criada."
        } | Out-Null
    }

    Write-Step 'Apps de inicialização (o que não precisa subir junto com o Windows)'
    Set-StartupDisabled

    Write-Step 'Papel de parede preto e branco e tela de bloqueio'
    $wp = Join-Path $Pictures 'wallpaper-pb.jpg'
    if (-not (Test-Path -LiteralPath $wp)) { Copy-RepoFile (Join-Path $Common 'wallpapers\wallpaper-pb.jpg') $wp -NoBackup }
    Set-RegValue 'HKCU:\Control Panel\Desktop' 'WallPaper' $wp 'String'
    Set-RegValue 'HKCU:\Control Panel\Desktop' 'WallpaperStyle' '10' 'String'
    Set-RegValue 'HKCU:\Control Panel\Desktop' 'TileWallpaper' '0' 'String'
    Invoke-SystemAction "aplicar papel de parede agora ($wp)" {
        Initialize-Native
        [void][WSNative]::SystemParametersInfoStr(20, 0, $wp, 3)
    } | Out-Null
    $csp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
    $curLock = $null
    try { $curLock = (Get-ItemProperty $csp -Name LockScreenImagePath -ErrorAction Stop).LockScreenImagePath } catch { }
    if ($curLock -eq $wp) { Write-Info 'Tela de bloqueio já usa o papel de parede.' }
    else {
        $wpq = $wp -replace "'", "''"
        Add-AdminAction 'Tela de bloqueio com o mesmo papel de parede (como o Hyprlock)' ("New-Item -Path '$csp' -Force | Out-Null; " +
            "New-ItemProperty -Path '$csp' -Name LockScreenImagePath -Value '$wpq' -PropertyType String -Force | Out-Null; " +
            "New-ItemProperty -Path '$csp' -Name LockScreenImageUrl -Value '$wpq' -PropertyType String -Force | Out-Null; " +
            "New-ItemProperty -Path '$csp' -Name LockScreenImageStatus -Value 1 -PropertyType DWord -Force | Out-Null")
    }

    if (Confirm-Sub 'Reiniciar o Explorer agora para aplicar tema e barra de tarefas?' ([bool]$RestartExplorer)) {
        Invoke-SystemAction 'reiniciar o Explorer' { Stop-Process -Name explorer -Force } | Out-Null
    } else {
        Write-Info 'Cor de destaque, Explorer e barra de tarefas aparecem depois de sair e entrar na sessão (ou reiniciar o Explorer).'
    }
}

# ============================================================================ 8. desktop

function Invoke-SectionDesktop {
    Write-Step 'GlazeWM (tiling, no lugar do Hyprland) e AutoHotkey v2 (binds extras)'
    Install-App -Id 'glzr-io.glazewm' -Name 'GlazeWM' -Probe @('%ProgramFiles%\glzr.io\GlazeWM\glazewm.exe') | Out-Null
    Install-App -Id 'AutoHotkey.AutoHotkey' -Name 'AutoHotkey v2' -Probe @('%ProgramFiles%\AutoHotkey\v2\AutoHotkey64.exe', '%LOCALAPPDATA%\Programs\AutoHotkey\v2\AutoHotkey64.exe') | Out-Null
    Update-SessionPath

    $glzDir = Join-Path $TargetHome '.glzr\glazewm'
    Copy-RepoFile (Join-Path $WinCfg 'glazewm\config.yaml') (Join-Path $glzDir 'config.yaml')
    Copy-RepoFile (Join-Path $WinCfg 'glazewm\scripts\glaze-ws.ps1') (Join-Path $glzDir 'scripts\glaze-ws.ps1') -NoBackup
    $ahkDst = Join-Path $TargetHome '.config\ahk\nava.ahk'
    Copy-RepoFile (Join-Path $WinCfg 'ahk\nava.ahk') $ahkDst -NoBackup

    Write-Step 'Inicialização automática (autostart.lua)'
    $glazeExe = Find-FirstPath @('%ProgramFiles%\glzr.io\GlazeWM\glazewm.exe', '%LOCALAPPDATA%\Programs\glzr.io\GlazeWM\glazewm.exe')
    if (-not $glazeExe) { $glazeExe = Join-Path $env:ProgramFiles 'glzr.io\GlazeWM\glazewm.exe' }
    New-Shortcut -Path (Join-Path $StartupDir 'GlazeWM.lnk') -Target $glazeExe -Arguments 'start'
    $ahkExe = Find-FirstPath @('%ProgramFiles%\AutoHotkey\v2\AutoHotkey64.exe', '%LOCALAPPDATA%\Programs\AutoHotkey\v2\AutoHotkey64.exe')
    if (-not $ahkExe) { $ahkExe = Join-Path $env:ProgramFiles 'AutoHotkey\v2\AutoHotkey64.exe' }
    New-Shortcut -Path (Join-Path $StartupDir 'nava-ahk.lnk') -Target $ahkExe -Arguments ('"{0}"' -f $ahkDst)
    # opendeck.service sobe escondido (--hide); o OpenDeck do Windows aceita o mesmo argumento
    $odExe = Find-FirstPath @('%ProgramFiles%\OpenDeck\opendeck.exe', '%LOCALAPPDATA%\OpenDeck\opendeck.exe', '%LOCALAPPDATA%\Programs\OpenDeck\opendeck.exe')
    if ($odExe) { New-Shortcut -Path (Join-Path $StartupDir 'OpenDeck.lnk') -Target $odExe -Arguments '--hide' -WindowStyle 7 }
    else { Write-Info 'OpenDeck não encontrado: rode a seção apps e depois esta de novo para o autostart dele.' }
    Write-Info 'OpenLogi já se registra sozinho na inicialização. Spotify fica desligado (escolha feita neste Windows).'

    Write-Step 'RGB: atalho liga/desliga na área de trabalho e apagado no login'
    $rgbDst = Join-Path $LocalBin 'rgb.ps1'
    Copy-RepoFile (Join-Path $WinCfg 'scripts\rgb.ps1') $rgbDst -NoBackup
    $desktopDir = [Environment]::GetFolderPath('Desktop')
    if ($script:WS.FakeHome) { $desktopDir = Join-Path $TargetHome 'Desktop' }
    $rgbArgs = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f $rgbDst
    New-Shortcut -Path (Join-Path $desktopDir 'Luzes RGB.lnk') -Target (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -Arguments $rgbArgs -WindowStyle 7
    $rgbTask = 'win-setup rgb no login'
    $existing = $null
    try { $existing = Get-ScheduledTask -TaskName $rgbTask -ErrorAction Stop } catch { }
    if ($existing) { Write-Info "Tarefa '$rgbTask' já existe." }
    else {
        Invoke-SystemAction "tarefa agendada '$rgbTask' (ao entrar no Windows)" {
            $user = '{0}\{1}' -f $env:USERDOMAIN, $env:USERNAME
            $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "$rgbArgs -Acao desligar"
            $trg = New-ScheduledTaskTrigger -AtLogOn -User $user
            $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
            $pr = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
            Register-ScheduledTask -TaskName $rgbTask -Action $act -Trigger $trg -Settings $set -Principal $pr -Force | Out-Null
            Write-Info "Tarefa '$rgbTask' criada."
        } | Out-Null
    }

    Write-Step 'Atalhos do Windows que o GlazeWM/AutoHotkey assumem'
    # Win+C/D/F/G/J/M/P/Q/S/T/W/Z deixam de ser do Windows (Win+E, V, L, X, ., Tab continuam nativos)
    Set-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'DisabledHotkeys' 'CDFGJMPQSTWZ' 'String'
    # Print abre o recorte (Ferramenta de Captura), como o screenshot.sh
    Set-RegValue 'HKCU:\Control Panel\Keyboard' 'PrintScreenKeyForSnippingEnabled' 1
    Write-Info 'Super+Space -> PowerToys Run (deixe o atalho do PowerToys Run em Alt+Space e desligue o atalho Win+Alt+Space da Command Palette, que é o flutuar do GlazeWM).'

    # bransi = ABNT2 num teclado físico ANSI: o layout do Windows é o ABNT2 em todos os idiomas
    # (nenhum layout americano para a troca por janela cair nele) e o nava.ahk faz a tecla do /
    Write-Step 'Teclado: só o pt-BR ABNT2 (layout bransi; a tecla do / fica no nava.ahk)'
    $need = $false
    try {
        $langs = Get-WinUserLanguageList
        if (-not ($langs | Where-Object { $_.LanguageTag -eq 'pt-BR' })) { $need = $true }
        foreach ($lang in $langs) {
            if (@($lang.InputMethodTips | Where-Object { $_ -notlike '*:00000416' }).Count -gt 0) { $need = $true }
        }
        if ((Get-WinDefaultInputMethodOverride).InputMethodTip -ne '0416:00000416') { $need = $true }
    } catch { $need = $true }
    if ($need) {
        Invoke-SystemAction 'deixar só o layout ABNT2 em todos os idiomas' {
            $l = Get-WinUserLanguageList
            if (-not ($l | Where-Object { $_.LanguageTag -eq 'pt-BR' })) { $l.Add('pt-BR') }
            foreach ($lang in $l) {
                $prefix = (@($lang.InputMethodTips)[0] -split ':')[0]
                if ($lang.LanguageTag -eq 'pt-BR' -or -not $prefix) { $prefix = '0416' }
                $lang.InputMethodTips.Clear()
                $lang.InputMethodTips.Add("${prefix}:00000416")
            }
            Set-WinUserLanguageList $l -Force
            Set-WinDefaultInputMethodOverride -InputTip '0416:00000416'
        } | Out-Null
    } else { Write-Info 'Teclado já só com o ABNT2.' }
    Write-Info 'Para ligar agora: abra o atalho GlazeWM e o nava-ahk na pasta Inicializar (ou faça logoff).'
}

# ============================================================================ 9. bloqueio

function Get-PowerValue([string]$Sub, [string]$Setting) {
    $out = (& powercfg /q SCHEME_CURRENT $Sub $Setting 2>$null)
    $global:LASTEXITCODE = 0
    $vals = @()
    foreach ($l in $out) { if ($l -match ':\s*0x([0-9a-fA-F]{8})\s*$') { $vals += [Convert]::ToInt32($Matches[1], 16) } }
    # as duas últimas linhas são AC e DC
    if ($vals.Count -ge 2) { return @($vals[$vals.Count - 2], $vals[$vals.Count - 1]) }
    return @(-1, -1)
}

function Invoke-SectionBloqueio {
    Write-Step 'Bloqueio (hypridle: bloqueia em 5 min, monitor desliga em 5,5 min)'
    $desk = 'HKCU:\Control Panel\Desktop'
    Set-RegValue $desk 'ScreenSaveActive' '1' 'String'
    Set-RegValue $desk 'ScreenSaveTimeOut' '300' 'String'
    Set-RegValue $desk 'ScreenSaverIsSecure' '1' 'String'
    Set-RegValue $desk 'SCRNSAVE.EXE' (Join-Path $env:SystemRoot 'System32\scrnsave.scr') 'String'
    $v = Get-PowerValue 'SUB_VIDEO' 'VIDEOIDLE'
    if ($v[0] -eq 330 -and $v[1] -eq 330) { Write-Info 'Monitor já desliga em 330 s.' }
    else {
        $okPc = Invoke-SystemAction 'powercfg: desligar o monitor em 330 s (AC e bateria)' {
            $bad = 0
            & powercfg /setacvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE 330 | Out-Null; if ($LASTEXITCODE -ne 0) { $bad++ }
            & powercfg /setdcvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE 330 | Out-Null; if ($LASTEXITCODE -ne 0) { $bad++ }
            & powercfg /setactive SCHEME_CURRENT | Out-Null; if ($LASTEXITCODE -ne 0) { $bad++ }
            $global:LASTEXITCODE = 0
            ($bad -eq 0)
        }
        if ($okPc -eq $false) {
            Add-AdminAction 'powercfg: desligar o monitor em 330 s (AC e bateria)' 'powercfg /setacvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE 330; powercfg /setdcvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE 330; powercfg /setactive SCHEME_CURRENT'
        }
    }
    Write-Info 'O escurecimento aos 2,5 min (brightnessctl) não tem equivalente em monitor de desktop. Win+L bloqueia na hora.'
}

# ============================================================================ 10. bashrc

function Invoke-SectionBashrc {
    Write-Step '.bashrc para o Git Bash'
    $t = (Read-TextFile (Join-Path $Common '.bashrc')) -replace "`r`n", "`n"
    $t = $t.Replace('eval "$(zoxide init bash)"', 'command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash)"')
    $t = $t.Replace('. "$HOME/.cargo/env"', '[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"')
    $t = $t.TrimEnd() + "`n`n# --- win-setup (Git Bash no Windows) ---`n" +
        '[ -f "$HOME/miniconda3/etc/profile.d/conda.sh" ] && . "$HOME/miniconda3/etc/profile.d/conda.sh"' + "`n"
    $dst = Join-Path $TargetHome '.bashrc'
    if ((Test-Path -LiteralPath $dst) -and ((Read-TextFile $dst) -eq $t)) { Write-Info '.bashrc já atualizado.' }
    else {
        Backup-File $dst
        Write-TextFile -Path $dst -Content $t
        if (-not $script:WS.DryRun) { Write-Info '.bashrc atualizado.' }
    }

    Write-Step '.gitconfig'
    # O .gitconfig comum troca o gerenciador de credenciais pelo gh. Sem o gh logado isso deixa o
    # git sem senha no push, então nesse caso as seções do gh saem e o do Windows continua valendo.
    $gc = Read-TextFile (Join-Path $Common '.gitconfig')
    $useGh = Test-GhLoggedIn
    if ($useGh) { $g = $gc.Replace('!/usr/bin/gh auth git-credential', '!gh auth git-credential') }
    else {
        $parts = Split-GitGhCredential $gc
        $g = $parts.Rest + $parts.Newline
    }
    $gdst = Join-Path $TargetHome '.gitconfig'
    if ((Test-Path -LiteralPath $gdst) -and ((Read-TextFile $gdst) -eq $g)) { Write-Info '.gitconfig já atualizado.' }
    else {
        Backup-File $gdst
        Write-TextFile -Path $gdst -Content $g
        if (-not $script:WS.DryRun) { Write-Info '.gitconfig atualizado.' }
    }
    if ($useGh) { Write-Info 'Credenciais do GitHub pelo gh (gh auth git-credential).' }
    else { Write-Info 'gh não está logado: o GitHub usa o gerenciador de credenciais do Windows. Para usar o gh, rode gh auth login e depois esta seção de novo.' }
}

# ============================================================================ main

Write-Host ''
Write-Host '=== win-setup (equivalente Windows do linux-setup) ===' -ForegroundColor Blue
$modeText = 'normal'
if ($script:WS.DryRun) { $modeText = 'DRY-RUN (nada é alterado)' }
Write-Host ("Modo: {0} | Home: {1}{2} | Admin: {3}" -f $modeText, $TargetHome, $(if ($script:WS.FakeHome) { ' (falso: só arquivos)' } else { '' }), (Test-IsAdmin))
Write-Host "Log: $logPath"
Write-WSLog "Repo: $RepoRoot | Home: $TargetHome | FakeHome: $($script:WS.FakeHome) | DryRun: $($script:WS.DryRun)"

$functions = @{
    'sistema' = 'Invoke-SectionSistema'; 'jogos' = 'Invoke-SectionJogos'; 'terminal' = 'Invoke-SectionTerminal'
    'apps' = 'Invoke-SectionApps'; 'claude' = 'Invoke-SectionClaude'; 'dev' = 'Invoke-SectionDev'
    'otimizacoes' = 'Invoke-SectionOtimizacoes'; 'desktop' = 'Invoke-SectionDesktop'
    'bloqueio' = 'Invoke-SectionBloqueio'; 'bashrc' = 'Invoke-SectionBashrc'
}
$ran = @()
foreach ($key in $SectionOrder) {
    if (-not (Confirm-Section $key)) { continue }
    Write-Section $key
    try { & $functions[$key]; $ran += $key }
    catch { Write-Err "seção $key interrompida: $($_.Exception.Message) ($($_.InvocationInfo.ScriptLineNumber))" }
}

Invoke-AdminQueue

Write-Host ''
Write-Host '=== Setup concluído ===' -ForegroundColor Blue
Write-Host ("Seções: {0}" -f $(if ($ran.Count) { $ran -join ', ' } else { 'nenhuma' }))
if ($script:WS.Warnings.Count -gt 0) {
    Write-Host "Avisos ($($script:WS.Warnings.Count)):" -ForegroundColor Yellow
    foreach ($w in $script:WS.Warnings) { Write-Host "  - $w" -ForegroundColor Yellow }
}
Write-Host "Log completo: $logPath"
if (-not $script:WS.DryRun) { Write-Host 'Reinicie o computador (ou saia e entre na sessão) para tudo valer.' }
Write-WSLog '=== setup concluído ==='
exit 0
