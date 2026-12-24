<#
.SYNOPSIS
    save_profile.ps1: equivalente Windows do save_profile.sh. Copia as configs vivas deste
    Windows de volta para o repo (para versionar e replicar com o setup.ps1).

.DESCRIPTION
    Pastas de configs/common (compartilhadas com o Linux) recebem robocopy /E: o Windows
    acrescenta e atualiza, mas nunca apaga o que só existe no repo (hooks .sh, arquivos que o
    Defender removeu); esses são listados. Só pastas exclusivas do Windows usam /MIR.
    Mesma lista de exclusões do Linux:
    node_modules, .venv, venv, ms-playwright, __pycache__, .git, .cache, *.pyc, *.log.
    Nunca salva: settings.local.json, auth.json, .credentials.json, cache de plugins do
    Claude, os skills gstack/seo, ~\.agents\memory, plugins do OpenDeck.

    O que é igual nos dois sistemas volta para configs/common (agents, skills, VS Code,
    OpenDeck, yt-dlp, wallpapers, .gitconfig). O que muda no Windows (caminhos, hooks em
    PowerShell) vai para win-setup/configs/windows.

.PARAMETER DryRun
    Mostra o que seria copiado e não escreve nada.
.PARAMETER SourceHome
    Home de onde ler (padrão: $env:USERPROFILE). Útil para testar com um home falso.
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [string]$SourceHome = $env:USERPROFILE,
    [string]$LogFile
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'lib\common.ps1')

$WinRoot = $PSScriptRoot
$RepoRoot = Split-Path -Parent $WinRoot
$CFG = Join-Path $RepoRoot 'configs'
$Common = Join-Path $CFG 'common'
$WinCfg = Join-Path $WinRoot 'configs\windows'

$RealHome = [IO.Path]::GetFullPath($env:USERPROFILE).TrimEnd('\')
$SourceHome = [IO.Path]::GetFullPath($SourceHome).TrimEnd('\')
$fake = -not [string]::Equals($SourceHome, $RealHome, [StringComparison]::OrdinalIgnoreCase)
$script:WS.DryRun = [bool]$DryRun
if ($fake) {
    $SrcAppData = Join-Path $SourceHome 'AppData\Roaming'
    $SrcLocalAppData = Join-Path $SourceHome 'AppData\Local'
    $SrcPictures = Join-Path $SourceHome 'Pictures'
} else {
    $SrcAppData = $env:APPDATA
    $SrcLocalAppData = $env:LOCALAPPDATA
    $SrcPictures = [Environment]::GetFolderPath('MyPictures')
}
$HomeFwd = $SourceHome -replace '\\', '/'
$HomeJsonBack = $SourceHome -replace '\\', '\\'

$logPath = Initialize-WSLog -Name 'save_profile' -Path $LogFile
$mode = ''
if ($DryRun) { $mode = ' (dry-run: nada é escrito)' }
Write-Host "Salvando a configuração de $SourceHome em $RepoRoot$mode..."
Write-Host "Log: $logPath"

function Save-File {
    # Copia um arquivo vivo para o repo se existir e for diferente.
    # -SkipOlder (destinos em configs/common): não troca um arquivo do repo mais novo que o do
    # Windows (ex.: atualizado por git pull e ainda não aplicado com o setup.ps1).
    param([string]$Source, [string]$Destination, [string]$Label, [switch]$SkipOlder)
    if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) { return }
    if (Test-SameContent $Source $Destination) { Write-Info "$Label sem mudanças."; return }
    if ($SkipOlder -and (Test-Path -LiteralPath $Destination -PathType Leaf) -and
        ((Get-Item -LiteralPath $Destination).LastWriteTimeUtc -gt (Get-Item -LiteralPath $Source).LastWriteTimeUtc)) {
        Write-Warn "$Label`: o repo é mais novo que o Windows (rode o setup.ps1 para aplicar); mantido."
        return
    }
    Invoke-FileAction "salvar $Source -> $Destination" {
        $parent = Split-Path -Parent $Destination
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        Copy-Item -LiteralPath $Source -Destination $Destination -Force
    } | Out-Null
    if (-not $DryRun) { Write-Info "$Label salvo." }
}

function Save-Text {
    # Salva um texto transformado (ex.: caminho do home trocado por __HOME__).
    param([string]$Content, [string]$Destination, [string]$Label)
    if ((Test-Path -LiteralPath $Destination) -and ((Read-TextFile $Destination) -eq $Content)) { Write-Info "$Label sem mudanças."; return }
    Write-TextFile -Path $Destination -Content $Content
    if (-not $DryRun) { Write-Info "$Label salvo." }
}

function Get-RepoExtras {
    # Arquivos que existem no repo e não no Windows (o que um /MIR apagaria). Só lista (robocopy /L).
    param([string]$Source, [string]$Destination, [string[]]$ExcludeDirs = @(), [string[]]$ExcludeFiles = @())
    if (-not (Test-Path -LiteralPath $Destination -PathType Container)) { return @() }
    $xd = @($ExcludeDirs) + $script:RobocopyExcludeDirs
    $xf = @($ExcludeFiles) + $script:RobocopyExcludeFiles
    $rargs = @($Source, $Destination, '/L', '/MIR', '/XJ', '/R:0', '/W:0', '/NJH', '/NJS', '/NP', '/FP', '/NDL', '/XD') + $xd + @('/XF') + $xf
    $out = & robocopy.exe @rargs
    $global:LASTEXITCODE = 0
    # Linha de arquivo extra: "*EXTRA File <tam> <caminho>" (texto traduzido no Windows em
    # português: "*Arquivo EXTRA"); o caminho é o último campo separado por tab.
    $destFull = [IO.Path]::GetFullPath($Destination).TrimEnd('\') + '\'
    return @($out | Where-Object { $_ -match '^\s*\*' -and $_ -match "`t" } | ForEach-Object {
        $p = ($_ -split "`t")[-1].Trim()
        if ($p.StartsWith($destFull, [StringComparison]::OrdinalIgnoreCase)) { $p = $p.Substring($destFull.Length) }
        $p
    } | Where-Object { $_ -and -not $_.EndsWith('\') })
}

function Save-Dir {
    # Destinos em configs/common são compartilhados com o Linux: o Windows só acrescenta e
    # atualiza (robocopy /E), nunca apaga. Um home novo do Windows (sem os hooks .sh, ou com
    # um arquivo que o Defender removeu) não pode limpar o que o Linux precisa. O que existe
    # só no repo é listado para você apagar à mão, se for o caso. -Mirror (/MIR, como o
    # rsync --delete do save_profile.sh) só para pastas que só o Windows usa (win-setup/).
    param([string]$Source, [string]$Destination, [string]$Label, [string[]]$ExcludeDirs = @(), [string[]]$ExcludeFiles = @(), [switch]$Mirror)
    if (-not (Test-Path -LiteralPath $Source -PathType Container)) { return }
    $ok = Invoke-Robocopy -Source $Source -Destination $Destination -Mirror:$Mirror -SkipOlder:(-not $Mirror) -ExcludeDirs $ExcludeDirs -ExcludeFiles $ExcludeFiles
    if (-not $Mirror) {
        $extras = @(Get-RepoExtras -Source $Source -Destination $Destination -ExcludeDirs $ExcludeDirs -ExcludeFiles $ExcludeFiles)
        if ($extras.Count -gt 0) {
            Write-Info ("{0}: {1} arquivo(s) só no repo (mantidos; podem ser do Linux). Ex.: {2}" -f $Label, $extras.Count, (($extras | Select-Object -First 3) -join ', '))
        }
    }
    if ($ok -and -not $DryRun) { Write-Info "$Label salvo." }
}

function ConvertTo-Placeholder([string]$Text) {
    # C:/Users/fulano e C:\\Users\\fulano (JSON) -> __HOME__, para o repo não depender do usuário
    $t = $Text.Replace($HomeFwd, '__HOME__')
    $t = $t.Replace($HomeJsonBack, '__HOME__')
    return $t
}

# ---------------------------------------------------------------- 1. shell e terminal
Write-Step 'Shell e terminal'
Save-File (Join-Path $SourceHome '.config\powershell\profile.ps1') (Join-Path $WinCfg 'powershell\profile.ps1') 'Perfil PowerShell'
$wt = Join-Path $SrcLocalAppData 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
# Cópia de referência do settings.json inteiro; o setup.ps1 mescla só nava-terminal.json.
Save-File $wt (Join-Path $WinCfg 'terminal\settings.live.json') 'Windows Terminal (settings.live.json)'
$ala = Join-Path $SrcAppData 'alacritty\alacritty.toml'
if (Test-Path -LiteralPath $ala) {
    $appFwd = $SrcAppData -replace '\\', '/'
    Save-Text ((Read-TextFile $ala).Replace($appFwd, '__APPDATA__')) (Join-Path $WinCfg 'alacritty\alacritty.toml') 'Alacritty'
}
Save-Dir (Join-Path $SrcAppData 'alacritty\themes') (Join-Path $Common 'alacritty\themes') 'Temas do Alacritty'
foreach ($w in @('wallpaper.jpg', 'wallpaper-pb.jpg')) {
    Save-File (Join-Path $SrcPictures $w) (Join-Path $Common "wallpapers\$w") "Wallpaper $w" -SkipOlder
}
# Scripts do usuário em ~\.local\bin: só os .ps1 escritos à mão (claude.exe e afins ficam de fora)
$bin = Join-Path $SourceHome '.local\bin'
if (Test-Path -LiteralPath $bin) {
    foreach ($f in @(Get-ChildItem -LiteralPath $bin -Filter '*.ps1' -File)) {
        Save-File $f.FullName (Join-Path $WinCfg "scripts\$($f.Name)") "Script $($f.Name)"
    }
}

# ---------------------------------------------------------------- 2. Claude Code
Write-Step 'Claude Code'
$claude = Join-Path $SourceHome '.claude'
$claudeDst = Join-Path $Common 'claude'
# ~\.agents: regras globais (memory/ nunca: é pessoal e o repo é público)
Save-Dir (Join-Path $SourceHome '.agents') (Join-Path $Common 'agents') '~\.agents (sem memory)' -ExcludeDirs @('memory', 'skills')
# settings.json do Windows: hooks em PowerShell e caminhos com __HOME__. settings.local.json nunca.
$settings = Join-Path $claude 'settings.json'
if (Test-Path -LiteralPath $settings) {
    Save-Text (ConvertTo-Placeholder (Read-TextFile $settings)) (Join-Path $WinCfg 'claude\settings.json') 'settings.json (Windows)'
}
Save-File (Join-Path $claude 'keybindings.json') (Join-Path $WinCfg 'claude\keybindings.json') 'keybindings.json (Windows)'
Save-Dir (Join-Path $claude 'hooks') (Join-Path $claudeDst 'hooks') 'hooks' -ExcludeFiles @('claude-notify.ps1')
Save-File (Join-Path $claude 'hooks\claude-notify.ps1') (Join-Path $WinCfg 'claude\hooks\claude-notify.ps1') 'claude-notify.ps1'
Save-Dir (Join-Path $claude 'agents') (Join-Path $claudeDst 'agents') 'agents'
Save-Dir (Join-Path $claude 'commands') (Join-Path $claudeDst 'commands') 'commands'
# gstack e seo são instalações grandes restauradas pelos instaladores; synced/ é do Claude Code
Save-Dir (Join-Path $claude 'skills') (Join-Path $claudeDst 'skills') 'skills (sem gstack/seo/synced)' -ExcludeDirs @('gstack', 'seo', 'synced')
Save-Dir (Join-Path $claude 'skills-off') (Join-Path $claudeDst 'skills-off') 'skills-off' -ExcludeDirs @('synced')
# Plugins: só os manifests (o cache de ~700 MB é baixado de novo). Caminhos do Windows: pasta windows.
foreach ($f in @('installed_plugins.json', 'known_marketplaces.json')) {
    Save-File (Join-Path $claude "plugins\$f") (Join-Path $WinCfg "claude\plugins\$f") "plugins/$f"
}
# Pin do gstack (mesmo formato do jq no save_profile.sh)
$gstack = Join-Path $claude 'skills\gstack'
if ((Test-Path -LiteralPath (Join-Path $gstack '.git')) -and (Test-Cmd 'git')) {
    $repo = (& git -C $gstack remote get-url origin).Trim()
    $commit = (& git -C $gstack rev-parse HEAD).Trim()
    $version = ''
    try { $version = (Read-TextFile (Join-Path $gstack 'package.json') | ConvertFrom-Json).version } catch { }
    $json = "{`n  `"gstack`": {`n    `"repo`": `"$repo`",`n    `"commit`": `"$commit`",`n    `"version`": `"$version`",`n    `"install`": `"git clone + bun install`"`n  }`n}`n"
    Save-Text $json (Join-Path $claudeDst 'external-skills.json') 'gstack (external-skills.json)'
}

# ---------------------------------------------------------------- 3. Antigravity / Codex
Write-Step 'Antigravity e Codex'
Save-Dir (Join-Path $SourceHome '.gemini\config\agents') (Join-Path $Common 'antigravity\agents') 'Subagents do Antigravity'
$agyHooks = Join-Path $SourceHome '.gemini\config\hooks.json'
if (Test-Path -LiteralPath $agyHooks) { Save-Text (ConvertTo-Placeholder (Read-TextFile $agyHooks)) (Join-Path $WinCfg 'antigravity\hooks.json') 'hooks.json do Antigravity (Windows)' }
$codex = Join-Path $SourceHome '.codex\config.toml'
if (Test-Path -LiteralPath $codex) { Save-Text (ConvertTo-Placeholder (Read-TextFile $codex)) (Join-Path $WinCfg 'codex\config.toml') 'Codex config.toml (Windows)' }
# ~\.codex\auth.json nunca é salvo.

# ---------------------------------------------------------------- 4. desktop
Write-Step 'Desktop (GlazeWM, AutoHotkey)'
Save-File (Join-Path $SourceHome '.glzr\glazewm\config.yaml') (Join-Path $WinCfg 'glazewm\config.yaml') 'GlazeWM config.yaml'
Save-Dir (Join-Path $SourceHome '.glzr\glazewm\scripts') (Join-Path $WinCfg 'glazewm\scripts') 'Scripts do GlazeWM' -Mirror
Save-File (Join-Path $SourceHome '.config\ahk\nava.ahk') (Join-Path $WinCfg 'ahk\nava.ahk') 'nava.ahk'

# ---------------------------------------------------------------- 5. apps
Write-Step 'Configs de apps'
$git = Join-Path $SourceHome '.gitconfig'
if (Test-Path -LiteralPath $git) {
    # As seções de credencial do gh são do Linux (/usr/bin/gh): ficam como estão no repo, mesmo
    # que o Windows use o gerenciador de credenciais dele. O resto do .gitconfig volta do Windows.
    $gcommon = Join-Path $Common '.gitconfig'
    $win = Split-GitGhCredential (Read-TextFile $git)
    $g = $win.Rest
    if (Test-Path -LiteralPath $gcommon) {
        $repo = Split-GitGhCredential (Read-TextFile $gcommon)
        if ($repo.Gh) { $g = $g + $repo.Newline + $repo.Gh }
        $g = ($g -replace "`r?`n", $repo.Newline) + $repo.Newline
    } else { $g = $g + $win.Newline }
    Save-Text $g $gcommon '.gitconfig'
}
$code = Join-Path $SrcAppData 'Code\User'
foreach ($f in @('settings.json', 'keybindings.json', 'mcp.json')) { Save-File (Join-Path $code $f) (Join-Path $Common "vscode\User\$f") "VS Code $f" -SkipOlder }
if (Test-Path -LiteralPath (Join-Path $code 'snippets')) {
    foreach ($s in @(Get-ChildItem -LiteralPath (Join-Path $code 'snippets') -Filter '*.json' -File)) {
        Save-File $s.FullName (Join-Path $Common "vscode\User\snippets\$($s.Name)") "VS Code snippet $($s.Name)" -SkipOlder
    }
}
Save-Dir (Join-Path $SrcAppData 'opendeck') (Join-Path $Common 'opendeck') 'OpenDeck (sem plugins/ e settings/)' -ExcludeDirs @('plugins', 'logs', 'settings')
# yt-dlp: é onde ficam credenciais; nunca copia para o repo público se tiver alguma
$ytdlp = Join-Path $SrcAppData 'yt-dlp\config'
if (Test-Path -LiteralPath $ytdlp) {
    $secret = Select-String -LiteralPath $ytdlp -Pattern '^\s*(-u|-p|--username|--password|--video-password|--ap-username|--ap-password|--netrc|--cookies|--proxy|--add-header)\b' -Quiet
    if ($secret) { Write-Warn 'yt-dlp config PULADO: tem credenciais.' }
    else { Save-File $ytdlp (Join-Path $Common 'yt-dlp\config') 'yt-dlp config' -SkipOlder }
}

# Deliberadamente NÃO salvo: .bashrc (gerado do configs/common/.bashrc pelo setup),
# btop.conf (fica na pasta do btop4win), perfis de navegador, credenciais (rclone, gcloud,
# ~\.codex\auth.json, ~\.claude\.credentials.json), ~\.claude\settings.local.json.

Write-Host '-------------------------------------------'
if ($script:WS.Warnings.Count -gt 0) {
    Write-Host "Avisos ($($script:WS.Warnings.Count)):" -ForegroundColor Yellow
    foreach ($w in $script:WS.Warnings) { Write-Host "  - $w" -ForegroundColor Yellow }
}
Write-Host "Backup concluído! Revise o 'git status' antes do push."
Write-WSLog '=== save_profile concluído ==='
exit 0
