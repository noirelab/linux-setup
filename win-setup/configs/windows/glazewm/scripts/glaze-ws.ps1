# glaze-ws.ps1 - workspaces relativas ao monitor no GlazeWM (o "m~N", "r+1" e "emptym" do Hyprland).
# Chamado pelos binds do config.yaml e pelo nava.ahk:
#   glaze-ws.ps1 focus-rel N    foca a workspace N (1..3) do monitor atual        (Super+Ctrl+N)
#   glaze-ws.ps1 move-rel N     move a janela para a workspace N do monitor atual (Super+Ctrl+Shift+N)
#   glaze-ws.ps1 focus-step next|prev  workspace vizinha do monitor atual, incluindo vazias
#   glaze-ws.ps1 move-step next|prev   move a janela para a workspace vizinha (r+1 / r-1)
#   glaze-ws.ps1 focus-empty    primeira workspace vazia do monitor atual        (Super+Ctrl+Down)
#   glaze-ws.ps1 move-mon N     move a janela para o monitor N (1..3) e segue    (Super+Shift+N)
#   glaze-ws.ps1 move-mon-step next|prev  move a janela para o monitor vizinho  (Super+Shift+Scroll)
# (next/prev em vez de +1/-1: com powershell -File, "-1" vira nome de parâmetro)
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet('focus-rel', 'move-rel', 'focus-step', 'move-step', 'focus-empty', 'move-mon', 'move-mon-step')]
    [string]$Action,
    [Parameter(Position = 1)][string]$Arg = '1',
    [int]$PerMonitor = 3,
    [switch]$WhatIf,
    # testes: pasta com monitors.json e workspaces.json (saída do `glazewm query`); implica -WhatIf
    [string]$MockDir
)

$ErrorActionPreference = 'Stop'

switch -Regex ($Arg) {
    '^(next|\+)$' { $N = 1; break }
    '^(prev|-)$' { $N = -1; break }
    default { $N = 1; [void][int]::TryParse($Arg, [ref]$N) }
}

function Find-Glaze {
    $c = Get-Command glazewm -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return $c.Source }
    foreach ($p in @("$env:ProgramFiles\glzr.io\GlazeWM\cli\glazewm.exe", "$env:ProgramFiles\glzr.io\GlazeWM\glazewm.exe", "$env:LOCALAPPDATA\Programs\glzr.io\GlazeWM\glazewm.exe")) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    throw 'glazewm.exe não encontrado'
}

if ($MockDir) { $WhatIf = $true; $glaze = $null } else { $glaze = Find-Glaze }

function Invoke-GlazeQuery([string]$what) {
    if ($MockDir) { $raw = Get-Content -LiteralPath (Join-Path $MockDir "$what.json") -Raw }
    else { $raw = & $glaze query $what | Out-String }
    $j = $raw | ConvertFrom-Json
    if ($j.PSObject.Properties['data']) { return $j.data }
    return $j
}

function Invoke-Glaze([string[]]$cmd) {
    if ($WhatIf) { Write-Output ("glazewm command " + ($cmd -join ' ')); return }
    & $glaze command @cmd | Out-Null
}

$monitors = @((Invoke-GlazeQuery 'monitors').monitors | Sort-Object { [int]$_.x }, { [int]$_.y })
$workspaces = @((Invoke-GlazeQuery 'workspaces').workspaces)

$monIdx = 0
for ($i = 0; $i -lt $monitors.Count; $i++) { if ($monitors[$i].hasFocus) { $monIdx = $i } }
$base = $monIdx * $PerMonitor

$current = $workspaces | Where-Object { $_.hasFocus } | Select-Object -First 1
$curPos = 0
if ($current -and ($current.name -match '^\d+$')) { $curPos = ([int]$current.name - 1) % $PerMonitor }

function Get-Wrapped([int]$pos) { return (($pos % $PerMonitor) + $PerMonitor) % $PerMonitor }

switch ($Action) {
    'focus-rel' {
        $t = $base + [Math]::Min([Math]::Max($N, 1), $PerMonitor)
        Invoke-Glaze @('focus', '--workspace', "$t")
    }
    'move-rel' {
        $t = $base + [Math]::Min([Math]::Max($N, 1), $PerMonitor)
        Invoke-Glaze @('move', '--workspace', "$t")
        Invoke-Glaze @('focus', '--workspace', "$t")
    }
    'focus-step' {
        $t = $base + (Get-Wrapped ($curPos + $N)) + 1
        Invoke-Glaze @('focus', '--workspace', "$t")
    }
    'move-step' {
        $t = $base + (Get-Wrapped ($curPos + $N)) + 1
        Invoke-Glaze @('move', '--workspace', "$t")
        Invoke-Glaze @('focus', '--workspace', "$t")
    }
    'focus-empty' {
        for ($k = 1; $k -le $PerMonitor; $k++) {
            $name = "$($base + $k)"
            $ws = $workspaces | Where-Object { $_.name -eq $name } | Select-Object -First 1
            if (-not $ws -or @($ws.children).Count -eq 0) { Invoke-Glaze @('focus', '--workspace', $name); break }
        }
    }
    'move-mon' {
        $target = $N - 1
        if ($target -lt 0 -or $target -ge $monitors.Count) { return }
        $mon = $monitors[$target]
        $ws = $workspaces | Where-Object { $_.parentId -eq $mon.id -and $_.isDisplayed } | Select-Object -First 1
        $name = "$($target * $PerMonitor + 1)"
        if ($ws) { $name = $ws.name }
        Invoke-Glaze @('move', '--workspace', $name)
        Invoke-Glaze @('focus', '--workspace', $name)
    }
    'move-mon-step' {
        if ($monitors.Count -lt 2) { return }
        $target = ((($monIdx + $N) % $monitors.Count) + $monitors.Count) % $monitors.Count
        $mon = $monitors[$target]
        $ws = $workspaces | Where-Object { $_.parentId -eq $mon.id -and $_.isDisplayed } | Select-Object -First 1
        $name = "$($target * $PerMonitor + 1)"
        if ($ws) { $name = $ws.name }
        Invoke-Glaze @('move', '--workspace', $name)
        Invoke-Glaze @('focus', '--workspace', $name)
    }
}
