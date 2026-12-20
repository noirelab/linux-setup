# TestHelpers.ps1 - funções comuns dos testes (Pester 3.4+, Windows PowerShell 5.1).
# Nada aqui mexe no sistema real: tudo roda em homes falsos e cópias do repo dentro de
# $WsTestRoot (variável WS_TEST_WORKDIR, ou %TEMP%\win-setup-tests).

$WsTestsDir = $PSScriptRoot
$WsWinRoot = Split-Path -Parent $WsTestsDir
$WsRepoRoot = Split-Path -Parent $WsWinRoot
$WsCommon = Join-Path $WsRepoRoot 'configs\common'
$WsWinCfg = Join-Path $WsWinRoot 'configs\windows'

$WsTestRoot = $env:WS_TEST_WORKDIR
if (-not $WsTestRoot) { $WsTestRoot = Join-Path $env:TEMP 'win-setup-tests' }
if (-not (Test-Path -LiteralPath $WsTestRoot)) { New-Item -ItemType Directory -Force -Path $WsTestRoot | Out-Null }

$WsPowerShell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

function New-WsTempDir([string]$Name) {
    $d = Join-Path $WsTestRoot ('{0}-{1}' -f $Name, [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    return $d
}

function Invoke-WsScript {
    # Roda um .ps1 num powershell.exe novo (-NoProfile) e devolve código de saída + saída.
    param([string]$Script, [string[]]$Arguments = @(), [hashtable]$Env = @{})
    $old = @{}
    foreach ($k in $Env.Keys) { $old[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $Env[$k]) }
    try {
        $out = & $WsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $Script @Arguments 2>&1 | Out-String
        $code = $LASTEXITCODE
    } finally {
        foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k, $old[$k]) }
    }
    return [pscustomobject]@{ ExitCode = $code; Output = $out }
}

function Invoke-WsSetup {
    # setup.ps1 (do repo ou de uma cópia) num home falso, sempre com log fora do %TEMP% real.
    # WS_GH_AUTH fixa se o gh conta como logado (padrão: sim), para o .gitconfig não depender da máquina.
    param([string]$TargetHome, [string[]]$Extra = @(), [string]$WinRoot = $WsWinRoot, [string]$GhAuth = '1')
    $log = Join-Path $WsTestRoot ('setup-{0}.log' -f [guid]::NewGuid().ToString('N').Substring(0, 8))
    $a = @('-TargetHome', $TargetHome, '-LogFile', $log) + $Extra
    $r = Invoke-WsScript -Script (Join-Path $WinRoot 'setup.ps1') -Arguments $a -Env @{ WS_GH_AUTH = $GhAuth }
    $r | Add-Member -NotePropertyName Log -NotePropertyValue $log
    return $r
}

function Get-WsSnapshot {
    # Caminho relativo -> "tamanho|hash|data" de todos os arquivos (e pastas) sob $Root.
    param([string]$Root)
    $map = @{}
    if (-not (Test-Path -LiteralPath $Root)) { return $map }
    $rootFull = (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\')
    foreach ($i in @(Get-ChildItem -LiteralPath $rootFull -Recurse -Force -ErrorAction SilentlyContinue)) {
        $rel = $i.FullName.Substring($rootFull.Length + 1)
        if ($i.PSIsContainer) { $map[$rel] = 'dir' }
        else {
            $h = (Get-FileHash -LiteralPath $i.FullName -Algorithm SHA256).Hash
            $map[$rel] = '{0}|{1}|{2}' -f $i.Length, $h, $i.LastWriteTimeUtc.Ticks
        }
    }
    return $map
}

function Compare-WsSnapshot {
    # Lista as diferenças: "+ novo", "- removido", "~ alterado".
    param([hashtable]$Before, [hashtable]$After, [switch]$IgnoreTime)
    $diff = @()
    foreach ($k in $After.Keys) {
        if (-not $Before.ContainsKey($k)) { $diff += "+ $k"; continue }
        $a = $Before[$k]; $b = $After[$k]
        if ($IgnoreTime) { $a = ($a -split '\|')[0..1] -join '|'; $b = ($b -split '\|')[0..1] -join '|' }
        if ($a -ne $b) { $diff += "~ $k" }
    }
    foreach ($k in $Before.Keys) { if (-not $After.ContainsKey($k)) { $diff += "- $k" } }
    return @($diff | Sort-Object)
}

function Read-WsJson([string]$Path) {
    return ([IO.File]::ReadAllText($Path) | ConvertFrom-Json)
}

function Test-WsBom([string]$Path) {
    $b = [IO.File]::ReadAllBytes($Path)
    return ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)
}

function New-WsFakeFonts([string]$HomeDir) {
    # Fontes falsas: o setup acha que já estão instaladas e não tenta baixar.
    $fd = Join-Path $HomeDir 'AppData\Local\Microsoft\Windows\Fonts'
    New-Item -ItemType Directory -Force -Path $fd | Out-Null
    foreach ($n in 'JetBrainsMonoNerdFont-Regular.ttf', 'FiraCodeNerdFont-Regular.ttf', 'CaskaydiaMonoNerdFont-Regular.ttf') {
        Set-Content -LiteralPath (Join-Path $fd $n) -Value 'x'
    }
}

function Copy-WsRepo([string]$Dest) {
    # Cópia do repo sem .git (configs + win-setup + raiz), para testar o save_profile.ps1.
    New-Item -ItemType Directory -Force -Path $Dest | Out-Null
    & robocopy.exe $WsRepoRoot $Dest /E /XD .git node_modules /R:0 /W:0 /NFL /NDL /NJH /NJS /NP | Out-Null
    $global:LASTEXITCODE = 0
    return $Dest
}

function Find-WsPython {
    foreach ($c in @(Get-Command python, py -CommandType Application -ErrorAction SilentlyContinue)) {
        $v = & $c.Source -c 'import sys; print(sys.version_info[0])' 2>$null
        if ($LASTEXITCODE -eq 0 -and "$v".Trim() -eq '3') { return $c.Source }
    }
    return $null
}

function Find-WsBash {
    foreach ($p in @("$env:ProgramFiles\Git\bin\bash.exe", "$env:ProgramFiles\Git\usr\bin\bash.exe")) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    return $null
}

function Test-SameContentForTest([string]$A, [string]$B) {
    return ((Get-FileHash -LiteralPath $A).Hash -eq (Get-FileHash -LiteralPath $B).Hash)
}
