# lib/common.ps1 - helpers compartilhados por setup.ps1, save_profile.ps1 e fix-bluetooth-audio.ps1
# Compatível com Windows PowerShell 5.1 e PowerShell 7 (sem ??, ?:, && ou ||).
#
# Três tipos de ação, para o -DryRun e o -TargetHome falso funcionarem:
#   Invoke-FileAction   - mexe só em arquivos dentro do TargetHome (roda com home falso)
#   Invoke-SystemAction - registro, winget, powercfg, tarefas, rede (pula com home falso)
#   Add-AdminAction     - precisa de administrador: entra numa fila e roda num único UAC no fim
# Com -DryRun nenhuma das três executa nada: só imprime o que faria.

Set-StrictMode -Version 2.0

$script:WS = @{
    DryRun        = $false
    FakeHome      = $false
    LogFile       = $null
    AdminQueue    = New-Object System.Collections.ArrayList
    Warnings      = New-Object System.Collections.ArrayList
    WingetCache   = $null
    DryDirs       = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
}

# ---------------------------------------------------------------- logging

function Write-WSLog {
    param([string]$Message)
    if ($script:WS.LogFile) {
        try {
            $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
            [System.IO.File]::AppendAllText($script:WS.LogFile, $line + [Environment]::NewLine, (New-Object System.Text.UTF8Encoding $false))
        } catch { }
    }
}

function Initialize-WSLog {
    param([string]$Name, [string]$Path)
    if (-not $Path) {
        $dir = Join-Path $env:TEMP 'win-setup'
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        $Path = Join-Path $dir ('{0}-{1}.log' -f $Name, (Get-Date -Format 'yyyyMMdd-HHmmss'))
    } else {
        $parent = Split-Path -Parent $Path
        if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    }
    $script:WS.LogFile = $Path
    Write-WSLog "=== $Name iniciado (PowerShell $($PSVersionTable.PSVersion)) ==="
    return $Path
}

function Write-Section { param([string]$Text) Write-Host ''; Write-Host "=== $Text ===" -ForegroundColor Blue; Write-WSLog "=== $Text ===" }
function Write-Step    { param([string]$Text) Write-Host "[+] $Text" -ForegroundColor Green; Write-WSLog "[+] $Text" }
function Write-Info    { param([string]$Text) Write-Host "    - $Text"; Write-WSLog "    - $Text" }
function Write-Warn    {
    param([string]$Text)
    Write-Host "    ! $Text" -ForegroundColor Yellow
    Write-WSLog "    ! $Text"
    [void]$script:WS.Warnings.Add($Text)
}
function Write-Err     { param([string]$Text) Write-Host "    x $Text" -ForegroundColor Red; Write-WSLog "    x $Text"; [void]$script:WS.Warnings.Add($Text) }
function Write-Dry     { param([string]$Text) Write-Host "    [dry-run] $Text" -ForegroundColor DarkCyan; Write-WSLog "    [dry-run] $Text" }
function Write-Skip    { param([string]$Text) Write-Host "    [home falso] pulado: $Text" -ForegroundColor DarkGray; Write-WSLog "    [home falso] pulado: $Text" }

# ---------------------------------------------------------------- ambiente

function Test-IsAdmin {
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        return (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Test-Cmd {
    param([string]$Name)
    return [bool](Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue)
}

function Update-SessionPath {
    # Depois de um winget install, o PATH novo só existe no registro.
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Test-DevModeOn {
    try {
        $v = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -Name AllowDevelopmentWithoutDevLicense -ErrorAction Stop
        return ($v.AllowDevelopmentWithoutDevLicense -eq 1)
    } catch { return $false }
}

# ---------------------------------------------------------------- execução

function Invoke-FileAction {
    # Ação que só escreve dentro do TargetHome / repo. Roda com home falso, nunca com -DryRun.
    param([string]$Description, [scriptblock]$Action)
    if ($script:WS.DryRun) { Write-Dry $Description; return $null }
    Write-WSLog "    run: $Description"
    try { return (& $Action) } catch { Write-Err "$Description falhou: $($_.Exception.Message)"; return $null }
}

function Invoke-SystemAction {
    # Ação que muda o sistema (registro, winget, powercfg, rede). Pulada com -DryRun e com home falso.
    param([string]$Description, [scriptblock]$Action)
    if ($script:WS.DryRun) { Write-Dry $Description; return $null }
    if ($script:WS.FakeHome) { Write-Skip $Description; return $null }
    Write-WSLog "    run: $Description"
    try { return (& $Action) } catch { Write-Err "$Description falhou: $($_.Exception.Message)"; return $null }
}

function Add-AdminAction {
    # Código (string, autocontido) que precisa de administrador. Roda tudo num único UAC no fim.
    param([string]$Description, [string]$Code)
    [void]$script:WS.AdminQueue.Add([pscustomobject]@{ Description = $Description; Code = $Code })
    if ($script:WS.DryRun) { Write-Dry "(admin) $Description" }
    else { Write-Info "(admin, na fila) $Description" }
}

function Invoke-AdminQueue {
    $q = $script:WS.AdminQueue
    if ($q.Count -eq 0) { return }
    Write-Section "Ações que precisam de administrador ($($q.Count))"
    if ($script:WS.DryRun) {
        foreach ($a in $q) { Write-Dry "(admin) $($a.Description)" }
        return
    }
    if ($script:WS.FakeHome) {
        foreach ($a in $q) { Write-Skip "(admin) $($a.Description)" }
        return
    }
    if (Test-IsAdmin) {
        foreach ($a in $q) {
            Write-Step $a.Description
            try { Invoke-Expression $a.Code } catch { Write-Err "$($a.Description): $($_.Exception.Message)" }
        }
        return
    }
    # Um script temporário com todas as ações, executado elevado (um único prompt do UAC).
    $dir = Join-Path $env:TEMP 'win-setup'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $file = Join-Path $dir ('admin-{0}.ps1' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('$ErrorActionPreference = "Continue"')
    [void]$sb.AppendLine(('$log = "{0}"' -f $script:WS.LogFile))
    [void]$sb.AppendLine('function L($m){ try { Add-Content -LiteralPath $log -Value ("{0} [admin] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $m) -Encoding UTF8 } catch {} ; Write-Host $m }')
    foreach ($a in $q) {
        $desc = $a.Description -replace "'", "''"
        [void]$sb.AppendLine("L '[+] $desc'")
        [void]$sb.AppendLine('try {')
        [void]$sb.AppendLine($a.Code)
        [void]$sb.AppendLine("} catch { L ('    x falhou: ' + `$_.Exception.Message) }")
    }
    [void]$sb.AppendLine('L "Ações de administrador concluídas."')
    [void]$sb.AppendLine('Start-Sleep -Seconds 3')
    [System.IO.File]::WriteAllText($file, $sb.ToString(), (New-Object System.Text.UTF8Encoding $true))
    Write-Info "Pedindo elevação (UAC) para $($q.Count) ação(ões). Script: $file"
    try {
        $p = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$file`"") -Verb RunAs -Wait -PassThru
        if ($p.ExitCode -ne 0) { Write-Warn "O script elevado terminou com código $($p.ExitCode) (veja o log)." }
    } catch {
        Write-Warn "Elevação cancelada ou falhou: $($_.Exception.Message). Rode de novo como administrador: $file"
    }
}

# ---------------------------------------------------------------- prompts

function Read-YesNo {
    param([string]$Question)
    while ($true) {
        $a = Read-Host "$Question (s/n)"
        if ($null -eq $a) { return $false }
        switch -Regex ($a.Trim()) {
            '^(s|sim|y|yes)$' { return $true }
            '^(n|nao|não|no)$' { return $false }
            default { Write-Host '    Responda s ou n.' }
        }
    }
}

# ---------------------------------------------------------------- arquivos

function New-Dir {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path) { return }
    if ($script:WS.DryRun) {
        # no dry-run a pasta nunca passa a existir: anuncia cada uma só uma vez
        if ($script:WS.DryDirs.Contains($Path)) { return }
        [void]$script:WS.DryDirs.Add($Path)
    }
    Invoke-FileAction "criar pasta $Path" { New-Item -ItemType Directory -Force -Path $Path | Out-Null } | Out-Null
}

function Write-TextFile {
    # Escreve texto em UTF-8. JSON/YAML/TOML sem BOM (Node e serde não aceitam BOM); .ps1 com BOM (5.1).
    param([string]$Path, [string]$Content, [switch]$Bom)
    Invoke-FileAction "escrever $Path" {
        $parent = Split-Path -Parent $Path
        if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding ([bool]$Bom)))
    } | Out-Null
}

function Read-TextFile {
    param([string]$Path)
    return [System.IO.File]::ReadAllText($Path)
}

# ---------------------------------------------------------------- .gitconfig (helper do gh)

function Split-GitGhCredential {
    # Separa do .gitconfig as seções [credential "https://github.com"] e de gist.github.com
    # (as que trocam o gerenciador de credenciais pelo gh). Rest: o resto; Gh: só essas seções.
    param([string]$Text)
    $nl = "`n"
    if ($Text -match "`r`n") { $nl = "`r`n" }
    $rest = New-Object System.Collections.Generic.List[string]
    $gh = New-Object System.Collections.Generic.List[string]
    $inGh = $false
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -match '^\s*\[') { $inGh = ($line -match '^\s*\[credential\s+"https://(gist\.)?github\.com/?"\]') }
        if ($inGh) { $gh.Add($line) } else { $rest.Add($line) }
    }
    return [pscustomobject]@{
        Rest    = ($rest -join $nl).TrimEnd()
        Gh      = ($gh -join $nl).TrimEnd()
        Newline = $nl
    }
}

function Test-GhLoggedIn {
    # gh instalado e logado? WS_GH_AUTH=1/0 força a resposta (testes, home falso).
    if ($env:WS_GH_AUTH -eq '1') { return $true }
    if ($env:WS_GH_AUTH -eq '0') { return $false }
    if (-not (Test-Cmd 'gh')) { return $false }
    & gh auth status *> $null
    $ok = ($LASTEXITCODE -eq 0)
    $global:LASTEXITCODE = 0
    return $ok
}

function Backup-File {
    # Guarda uma cópia com data antes de sobrescrever (mesma ideia do .bashrc.backup do setup.sh).
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    $bak = '{0}.backup.{1}' -f $Path, (Get-Date -Format 'yyyyMMdd-HHmmss')
    Invoke-FileAction "backup $Path -> $bak" { Copy-Item -LiteralPath $Path -Destination $bak -Force } | Out-Null
}

function Test-SameContent {
    param([string]$A, [string]$B)
    if (-not (Test-Path -LiteralPath $A -PathType Leaf) -or -not (Test-Path -LiteralPath $B -PathType Leaf)) { return $false }
    return ((Get-FileHash -LiteralPath $A -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $B -Algorithm SHA256).Hash)
}

function Copy-RepoFile {
    # Copia um arquivo do repo para o destino, com backup se o destino for diferente.
    param([string]$Source, [string]$Destination, [switch]$NoBackup)
    if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) { Write-Warn "não encontrado no repo: $Source"; return }
    if (Test-SameContent $Source $Destination) { Write-Info "já atualizado: $Destination"; return }
    if (-not $NoBackup) { Backup-File $Destination }
    Invoke-FileAction "copiar $Source -> $Destination" {
        $parent = Split-Path -Parent $Destination
        if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        Copy-Item -LiteralPath $Source -Destination $Destination -Force
    } | Out-Null
}

$script:RobocopyExcludeDirs  = @('node_modules', '.venv', 'venv', 'ms-playwright', '__pycache__', '.git', '.cache')
$script:RobocopyExcludeFiles = @('*.pyc', '*.log', 'settings.local.json', 'auth.json', '.credentials.json')

function Invoke-Robocopy {
    # Mirror (=/MIR, como rsync --delete) ou merge (=/E, como cp -r). /XJ não segue junctions (--safe-links).
    param(
        [string]$Source, [string]$Destination,
        [switch]$Mirror,
        [string[]]$ExcludeDirs = @(), [string[]]$ExcludeFiles = @(),
        [switch]$NoDefaultExcludes,
        [switch]$SkipOlder
    )
    if (-not (Test-Path -LiteralPath $Source -PathType Container)) { return $false }
    $xd = @($ExcludeDirs); $xf = @($ExcludeFiles)
    if (-not $NoDefaultExcludes) { $xd += $script:RobocopyExcludeDirs; $xf += $script:RobocopyExcludeFiles }
    $rargs = @($Source, $Destination)
    if ($Mirror) { $rargs += '/MIR' } else { $rargs += '/E' }
    # /XO: não troca um arquivo do destino que é mais novo (ex.: repo depois de um git pull)
    if ($SkipOlder) { $rargs += '/XO' }
    $rargs += @('/XJ', '/R:1', '/W:1', '/NFL', '/NDL', '/NJH', '/NJS', '/NP')
    if ($xd.Count -gt 0) { $rargs += '/XD'; $rargs += $xd }
    if ($xf.Count -gt 0) { $rargs += '/XF'; $rargs += $xf }
    $mode = 'merge'
    if ($Mirror) { $mode = 'mirror' }
    $ok = Invoke-FileAction "robocopy ($mode) $Source -> $Destination" {
        & robocopy.exe @rargs | Out-Null
        $code = $LASTEXITCODE
        $global:LASTEXITCODE = 0
        if ($code -ge 8) { throw "robocopy saiu com código $code" }
        $true
    }
    return [bool]$ok
}

function Test-IsReparsePoint {
    param([string]$Path)
    try {
        $i = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        return [bool]($i.Attributes -band [IO.FileAttributes]::ReparsePoint)
    } catch { return $false }
}

function New-FileLink {
    # Equivalente ao ln -sfn de arquivo: symlink se der (admin ou Modo Desenvolvedor),
    # senão hardlink (mesmo volume), senão cópia. Arquivo comum já existente vira .bak.
    param([string]$Link, [string]$Target)
    $parent = Split-Path -Parent $Link
    New-Dir $parent
    if (Test-Path -LiteralPath $Link) {
        $item = Get-Item -LiteralPath $Link -Force
        if ($item.LinkType -eq 'SymbolicLink' -or $item.LinkType -eq 'HardLink') {
            $already = $false
            if ($item.LinkType -eq 'SymbolicLink') {
                $t = @($item.Target)[0]
                if ($t -and ([IO.Path]::GetFullPath($t) -eq [IO.Path]::GetFullPath($Target))) { $already = $true }
            } elseif (Test-SameContent $Link $Target) {
                # hardlink: mesmo conteúdo e mesmo arquivo (contagem de links > 1)
                $already = $true
            }
            if ($already) { Write-Info "link ok: $Link"; return }
            Invoke-FileAction "remover link antigo $Link" { Remove-Item -LiteralPath $Link -Force } | Out-Null
        } elseif (Test-SameContent $Link $Target) {
            # cópia idêntica (fallback de uma execução anterior): troca por link
            Invoke-FileAction "trocar cópia por link $Link" { Remove-Item -LiteralPath $Link -Force } | Out-Null
        } else {
            Invoke-FileAction "$Link movido para $Link.bak" { Move-Item -LiteralPath $Link -Destination "$Link.bak" -Force } | Out-Null
        }
    }
    Invoke-FileAction "link $Link -> $Target" {
        $done = $false
        if ((Test-IsAdmin) -or (Test-DevModeOn)) {
            try { New-Item -ItemType SymbolicLink -Path $Link -Target $Target -ErrorAction Stop | Out-Null; $done = $true; Write-Info "symlink: $Link" } catch { }
        }
        if (-not $done) {
            try { New-Item -ItemType HardLink -Path $Link -Target $Target -ErrorAction Stop | Out-Null; $done = $true; Write-Info "hardlink: $Link" } catch { }
        }
        if (-not $done) { Copy-Item -LiteralPath $Target -Destination $Link -Force; Write-Info "cópia (sem link possível): $Link" }
    } | Out-Null
}

function New-DirLink {
    # Equivalente ao ln -sfn de pasta: junction (não precisa de admin).
    param([string]$Link, [string]$Target)
    New-Dir (Split-Path -Parent $Link)
    if (Test-Path -LiteralPath $Link) {
        if (Test-IsReparsePoint $Link) {
            $item = Get-Item -LiteralPath $Link -Force
            $t = @($item.Target)[0]
            if ($t -and ([IO.Path]::GetFullPath($t).TrimEnd('\') -eq [IO.Path]::GetFullPath($Target).TrimEnd('\'))) { return }
            Invoke-FileAction "remover junction antiga $Link" { [IO.Directory]::Delete($Link) } | Out-Null
        } else {
            Write-Info "já existe pasta real em $Link (mantida)"
            return
        }
    }
    Invoke-FileAction "junction $Link -> $Target" { New-Item -ItemType Junction -Path $Link -Target $Target -ErrorAction Stop | Out-Null } | Out-Null
}

function Remove-DanglingLinks {
    # find -xtype l -delete
    param([string]$Dir)
    if (-not (Test-Path -LiteralPath $Dir)) { return }
    foreach ($i in @(Get-ChildItem -LiteralPath $Dir -Force -ErrorAction SilentlyContinue)) {
        if (-not ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        $t = @($i.Target)[0]
        if ($t -and -not (Test-Path -LiteralPath $t)) {
            Invoke-FileAction "remover link quebrado $($i.FullName)" { if ($i.PSIsContainer) { [IO.Directory]::Delete($i.FullName) } else { Remove-Item -LiteralPath $i.FullName -Force } } | Out-Null
        }
    }
}

function New-Shortcut {
    # Atalho .lnk (pasta Inicializar, menu Iniciar).
    param([string]$Path, [string]$Target, [string]$Arguments = '', [string]$WorkingDir = '', [int]$WindowStyle = 1)
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        # idempotente: só regrava o .lnk se alvo, argumentos ou estilo mudaram (ler não altera nada)
        try {
            $cur = (New-Object -ComObject WScript.Shell).CreateShortcut($Path)
            if ($cur.TargetPath -eq $Target -and $cur.Arguments -eq $Arguments -and $cur.WindowStyle -eq $WindowStyle -and
                (-not $WorkingDir -or $cur.WorkingDirectory -eq $WorkingDir)) { Write-Info "atalho ok: $Path"; return }
        } catch { }
    }
    Invoke-FileAction "atalho $Path -> $Target $Arguments" {
        $parent = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        $sh = New-Object -ComObject WScript.Shell
        $lnk = $sh.CreateShortcut($Path)
        $lnk.TargetPath = $Target
        $lnk.Arguments = $Arguments
        if ($WorkingDir) { $lnk.WorkingDirectory = $WorkingDir }
        $lnk.WindowStyle = $WindowStyle
        $lnk.Save()
    } | Out-Null
}

# ---------------------------------------------------------------- registro

function Set-RegValue {
    # Idempotente: só escreve (e só relata mudança) quando o valor é diferente.
    param(
        [string]$Path, [string]$Name, $Value,
        [ValidateSet('DWord', 'String', 'ExpandString', 'Binary', 'QWord', 'MultiString')][string]$Type = 'DWord'
    )
    $current = $null
    try { $current = (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop).$Name } catch { }
    $same = $false
    if ($null -ne $current) {
        if ($Type -eq 'Binary') { $same = ((@($current) -join ',') -eq (@($Value) -join ',')) }
        else { $same = ("$current" -eq "$Value") }
    }
    $shown = $Value
    if ($Type -eq 'Binary') { $shown = (@($Value) | ForEach-Object { '{0:x2}' -f $_ }) -join ' ' }
    if ($same) { Write-WSLog "    reg ok: $Path\$Name = $shown"; return }
    Invoke-SystemAction "reg $Path\$Name = $shown ($Type)" {
        if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
        Write-Info "$Name = $shown"
    } | Out-Null
}

function Remove-RegValue {
    param([string]$Path, [string]$Name)
    try { $null = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop } catch { return }
    Invoke-SystemAction "remover reg $Path\$Name" { Remove-ItemProperty -LiteralPath $Path -Name $Name -Force } | Out-Null
}

# ---------------------------------------------------------------- winget

function Get-WingetInstalledIds {
    # Um único `winget export` (só leitura) em vez de um `winget list` por pacote.
    if ($null -ne $script:WS.WingetCache) { return , $script:WS.WingetCache }
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    if (Test-Cmd 'winget') {
        $tmp = Join-Path $env:TEMP ('win-setup-winget-{0}.json' -f [guid]::NewGuid().ToString('N'))
        try {
            & winget export -o $tmp --accept-source-agreements --disable-interactivity 2>$null | Out-Null
            if (Test-Path -LiteralPath $tmp) {
                $j = Get-Content -LiteralPath $tmp -Raw | ConvertFrom-Json
                foreach ($s in @($j.Sources)) { foreach ($p in @($s.Packages)) { [void]$set.Add($p.PackageIdentifier) } }
            }
        } catch { } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; $global:LASTEXITCODE = 0 }
    }
    $script:WS.WingetCache = $set
    # a vírgula impede o PowerShell de desmontar o HashSet num array de tamanho fixo
    return , $set
}

function Test-WingetInstalled {
    param([string]$Id)
    $set = Get-WingetInstalledIds
    if ($set.Contains($Id)) { return $true }
    # dry-run e home falso não instalam nada: não vale gastar um `winget list` por pacote
    if ($script:WS.DryRun -or $script:WS.FakeHome) { return $false }
    if (-not (Test-Cmd 'winget')) { return $false }
    & winget list --id $Id -e --accept-source-agreements --disable-interactivity 2>$null | Out-Null
    $ok = ($LASTEXITCODE -eq 0)
    $global:LASTEXITCODE = 0
    return $ok
}

function Install-App {
    # winget install idempotente. -Probe: caminhos/comandos que provam que o app já existe
    # (ex.: Firefox instalado fora do winget). -NoElevated: pacotes que recusam rodar como admin (Spotify).
    param(
        [string]$Id, [string]$Name = '',
        [string[]]$Probe = @(), [string[]]$ExtraArgs = @(),
        [switch]$NoElevated
    )
    if (-not $Name) { $Name = $Id }
    foreach ($p in $Probe) {
        if ($p -match '[\\/]') { if (Test-Path -LiteralPath ([Environment]::ExpandEnvironmentVariables($p))) { Write-Info "$Name já instalado ($p)"; return $true } }
        elseif (Test-Cmd $p) { Write-Info "$Name já instalado ($p no PATH)"; return $true }
    }
    if (Test-WingetInstalled $Id) { Write-Info "$Name já instalado (winget: $Id)"; return $true }
    if ($NoElevated -and (Test-IsAdmin)) {
        Write-Warn "$Name não instala com o PowerShell elevado. Rode depois, sem admin: winget install --id $Id -e"
        return $false
    }
    $wargs = @('install', '--id', $Id, '-e', '--silent', '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity') + $ExtraArgs
    $res = Invoke-SystemAction "winget $($wargs -join ' ')" {
        if (-not (Test-Cmd 'winget')) { throw 'winget não encontrado (instale o App Installer pela Microsoft Store)' }
        & winget @wargs | Out-Host
        $code = $LASTEXITCODE
        $global:LASTEXITCODE = 0
        # 0x8A15002B (-1978335189): já instalado / nada a atualizar
        if ($code -eq 0 -or $code -eq -1978335189 -or $code -eq -1978335135) { Write-Info "$Name instalado."; $true }
        else { Write-Warn ("winget {0} saiu com código {1} (0x{2:X8})" -f $Id, $code, $code); $false }
    }
    if ($res) { [void](Get-WingetInstalledIds).Add($Id) }
    return [bool]$res
}

# ---------------------------------------------------------------- JSON

function Set-JsonProp {
    # Add-Member -Force que funciona em PSCustomObject vindo do ConvertFrom-Json (5.1 e 7).
    param($Object, [string]$Name, $Value)
    if ($Object.PSObject.Properties[$Name]) { $Object.$Name = $Value }
    else { $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force }
}

function ConvertFrom-JsonLoose {
    # settings.json do Windows Terminal pode ter comentários; tenta direto, depois sem // e /* */.
    param([string]$Text)
    try { return ($Text | ConvertFrom-Json -ErrorAction Stop) } catch { }
    $noBlock = [regex]::Replace($Text, '/\*[\s\S]*?\*/', '')
    $lines = $noBlock -split "`r?`n" | Where-Object { $_ -notmatch '^\s*//' }
    $clean = ($lines -join "`n")
    $clean = [regex]::Replace($clean, ',(\s*[}\]])', '$1')
    return ($clean | ConvertFrom-Json -ErrorAction Stop)
}
