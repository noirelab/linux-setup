# Perfil PowerShell do win-setup: porta do configs/common/.bashrc + fish/config.fish.
# Instalado em ~\.config\powershell\profile.ps1 e carregado pelos stubs em
# Documents\PowerShell (pwsh 7) e Documents\WindowsPowerShell (5.1). Salvo de volta
# no repo pelo save_profile.ps1. Compatível com 5.1 e 7.

try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }

$global:__WS_ESC = [char]27
# -ErrorAction Ignore: ferramenta ausente não deixa lixo no $Error
function Test-ProfileCmd([string]$n) { return [bool](Get-Command $n -CommandType Application -ErrorAction Ignore) }

#######################################################
# PATH / EXPORTS
#######################################################

foreach ($p in @((Join-Path $HOME '.local\bin'), (Join-Path $HOME '.bun\bin'), (Join-Path $HOME '.cargo\bin'), (Join-Path $HOME 'go\bin'))) {
    if ((Test-Path -LiteralPath $p) -and (($env:Path -split ';') -notcontains $p)) { $env:Path = "$p;$env:Path" }
}
if (Test-ProfileCmd 'code') { $env:EDITOR = 'code --wait' } else { $env:EDITOR = 'notepad' }

#######################################################
# PSREADLINE (histórico, completion estilo bash, Ctrl+f = zi)
#######################################################

if (Get-Module -ListAvailable -Name PSReadLine) {
    Import-Module PSReadLine -ErrorAction SilentlyContinue
    Set-PSReadLineOption -HistoryNoDuplicates -BellStyle None -ErrorAction SilentlyContinue
    # PredictionSource só existe no PSReadLine 2.1+ (o 5.1 vem com o 2.0)
    if ((Get-Command Set-PSReadLineOption).Parameters.ContainsKey('PredictionSource')) {
        try { Set-PSReadLineOption -PredictionSource History -ErrorAction Stop } catch { }
    }
    # show-all-if-ambiguous + completion-ignore-case
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
    Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
    # bind '"\C-f":"zi\n"' do .bashrc
    Set-PSReadLineKeyHandler -Chord 'Ctrl+f' -ScriptBlock {
        [Microsoft.PowerShell.PSConsoleReadLine]::RevertLine()
        [Microsoft.PowerShell.PSConsoleReadLine]::Insert('zi')
        [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
    }
}

#######################################################
# ALIASES (eza / bat / rg, só se a ferramenta existir)
#######################################################

# Aliases nativos têm precedência sobre funções: remove os que vamos substituir.
foreach ($a in 'ls', 'cat', 'cd', 'h') {
    if (Test-Path "Alias:$a") { Remove-Item "Alias:$a" -Force -ErrorAction SilentlyContinue }
}

if (Test-ProfileCmd 'eza') {
    function ls   { eza --icons=auto --group-directories-first @args }
    function la   { eza -a --icons=auto --group-directories-first @args }
    function ll   { eza -l --icons=auto --group-directories-first --git @args }
    function lla  { eza -la --icons=auto --group-directories-first --git @args }
    function lt   { eza --tree --level=2 --icons=auto @args }
} else {
    function ls   { Get-ChildItem @args }
    function la   { Get-ChildItem -Force @args }
    function ll   { Get-ChildItem -Force @args | Format-Table Mode, LastWriteTime, Length, Name -AutoSize }
    function lla  { Get-ChildItem -Force @args }
    function lt   { Get-ChildItem -Recurse -Depth 1 @args }
}

if (Test-ProfileCmd 'bat') {
    function cat { bat --paging=never @args }
} else {
    function cat { Get-Content @args }
}
if (Test-ProfileCmd 'rg') { function grep { rg @args } }


#######################################################
# NAVEGAÇÃO (auto-ls depois do cd, como no .bashrc)
#######################################################

$global:__WS_OLDPWD = $null
function cd {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Path)
    $dest = $HOME
    if ($Path -and $Path.Count -gt 0) { $dest = $Path -join ' ' }
    if ($dest -eq '-') {
        if (-not $global:__WS_OLDPWD) { Write-Warning 'cd: OLDPWD não definido'; return }
        $dest = $global:__WS_OLDPWD
    }
    $before = (Get-Location).Path
    Set-Location -Path $dest
    if ($?) { $global:__WS_OLDPWD = $before; ls }
}
function bd    { cd - }
function home  { cd $HOME }
function ..    { cd .. }
function ...   { cd ../.. }
function ....  { cd ../../.. }
function ..... { cd ../../../.. }
function up([int]$n = 1) { $d = (@('..') * [Math]::Max(1, $n)) -join '/'; cd $d }
function mkdirg([string]$d) { New-Item -ItemType Directory -Force -Path $d | Out-Null; cd $d }
function cpg([string]$a, [string]$b) { Copy-Item $a $b; if (Test-Path -LiteralPath $b -PathType Container) { cd $b } }
function mvg([string]$a, [string]$b) { Move-Item $a $b; if (Test-Path -LiteralPath $b -PathType Container) { cd $b } }
function pwdtail { ((Get-Location).Path -split '[\\/]' | Select-Object -Last 2) -join '\' }

#######################################################
# UTILITÁRIOS
#######################################################

function da { Get-Date -Format 'yyyy-MM-dd dddd HH:mm:ss K' }
function h([string]$pattern) {
    $file = $null
    try { $file = (Get-PSReadLineOption).HistorySavePath } catch { }
    if ($file -and (Test-Path -LiteralPath $file)) { Select-String -LiteralPath $file -Pattern $pattern | ForEach-Object { $_.Line } }
    else { Get-History | Where-Object { $_.CommandLine -match $pattern } }
}
function p([string]$pattern) { Get-Process | Where-Object { $_.ProcessName -match $pattern } }
function topcpu { Get-Process | Sort-Object CPU -Descending | Select-Object -First 10 Id, ProcessName, CPU, WS }
function f([string]$pattern) { Get-ChildItem -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { $_.FullName -match $pattern } | ForEach-Object { $_.FullName } }
function ftext([string]$pattern) {
    if (Test-ProfileCmd 'rg') { rg -i -n $pattern . }
    else { Get-ChildItem -Recurse -File -ErrorAction SilentlyContinue | Select-String -Pattern $pattern }
}
function openports { Get-NetTCPConnection -State Listen | Sort-Object LocalPort | Select-Object LocalAddress, LocalPort, OwningProcess }
function folders {
    Get-ChildItem -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
        $s = (Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        [pscustomobject]@{ MB = [Math]::Round(($s / 1MB), 1); Pasta = $_.Name }
    } | Sort-Object MB -Descending
}
function whatsmyip {
    Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' } | Select-Object InterfaceAlias, IPAddress
    try { 'Externo: ' + (Invoke-RestMethod -Uri 'https://ifconfig.me/ip' -TimeoutSec 5) } catch { }
}
Set-Alias -Name whatismyip -Value whatsmyip
function checkcommand([string]$n) { Get-Command $n -All }
function mx([string]$file) { Unblock-File -LiteralPath $file }  # chmod a+x mais próximo no Windows

#######################################################
# ARQUIVOS COMPACTADOS (extract / mktar / mkgz ...)
#######################################################

function extract {
    foreach ($archive in $args) {
        if (-not (Test-Path -LiteralPath $archive -PathType Leaf)) { Write-Host "'$archive' is not a valid file!"; continue }
        $n = $archive.ToLower()
        if ($n.EndsWith('.zip')) { Expand-Archive -LiteralPath $archive -DestinationPath . -Force }
        elseif ($n -match '\.(7z|rar)$') {
            if (Test-ProfileCmd '7z') { 7z x $archive } else { tar -xf $archive }
        }
        elseif ($n -match '\.(tar|tar\.gz|tgz|tar\.bz2|tbz2|tar\.xz|txz|gz|bz2|xz)$') { tar -xvf $archive }
        else { Write-Host "don't know how to extract '$archive'..." }
    }
}
function mktar([string]$out) { tar -cvf $out @($args) }
function mkgz([string]$out)  { tar -cvzf $out @($args) }
function mkbz2([string]$out) { tar -cvjf $out @($args) }
function untar([string]$f)   { tar -xvf $f }
function ungz([string]$f)    { tar -xvzf $f }
function unbz2([string]$f)   { tar -xvjf $f }

#######################################################
# DOCKER / GIT
#######################################################

function docker-clean {
    docker container prune -f
    docker image prune -f
    docker network prune -f
    docker volume prune -f
}
function gcom([string]$msg) { git add .; git commit -m $msg }
function lazyg([string]$msg) { git add .; git commit -m $msg; if ($LASTEXITCODE -eq 0) { git push } }

#######################################################
# AI CLIs
#######################################################

function cc { claude --dangerously-skip-permissions @args }
function cc2 {
    # Segunda conta do Claude: login e uso próprios em ~\.claude-conta2
    $old = $env:CLAUDE_CONFIG_DIR
    $env:CLAUDE_CONFIG_DIR = Join-Path $HOME '.claude-conta2'
    try { claude --dangerously-skip-permissions @args } finally { $env:CLAUDE_CONFIG_DIR = $old }
}
function cod { codex --sandbox workspace-write --ask-for-approval never @args }
function op { opencode --auto @args }

# ead: ssh maegor-dev (via tailscale), com atalho de port-forward (host/usuário no ~\.ssh\config)
function ead {
    $target = 'maegor-dev'
    $opts = @('-o', 'StrictHostKeyChecking=accept-new')
    if ($args.Count -eq 1) {
        $a = [string]$args[0]
        if ($a -match '^([^:]+):([0-9]+)$') {
            Write-Host "ead: encaminhando localhost:$($Matches[2]) -> $($Matches[1]):$($Matches[2]) em maegor-dev"
            ssh @opts -L "$($Matches[2]):$($Matches[1]):$($Matches[2])" $target
            return
        } elseif ($a -match '^[0-9]+$') {
            Write-Host "ead: encaminhando localhost:$a -> localhost:$a em maegor-dev"
            ssh @opts -L "${a}:localhost:${a}" $target
            return
        }
    }
    ssh @opts $target @args
}

#######################################################
# CONDA SOB DEMANDA (mesma otimização do fish: o hook custa ~1 s por terminal)
#######################################################
# Não rode `conda init powershell`: ele coloca o hook lento de volta no perfil.

function conda {
    $candidates = @(
        (Join-Path $HOME 'miniconda3\Scripts\conda.exe'),
        (Join-Path $env:LOCALAPPDATA 'miniconda3\Scripts\conda.exe'),
        (Join-Path $env:ProgramData 'miniconda3\Scripts\conda.exe'),
        (Join-Path $HOME 'anaconda3\Scripts\conda.exe')
    )
    $exe = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $exe) { Write-Warning 'conda não encontrado (instale o Miniconda3 em ~\miniconda3).'; return }
    # só agora: sem o conda instalado a função continua aqui para avisar de novo
    Remove-Item Function:\conda -ErrorAction SilentlyContinue
    $hook = (& $exe 'shell.powershell' 'hook') | Out-String
    # O hook importa o módulo Conda; -Global para ele sobreviver ao fim desta função.
    $hook = $hook -replace 'Import-Module ', 'Import-Module -Global '
    Invoke-Expression $hook
    conda @args
}

#######################################################
# PROMPT (visual do fish-pure-prompt, sem Starship)
#######################################################

function Get-WSGitBranch {
    $dir = (Get-Location).Path
    while ($dir) {
        $head = Join-Path $dir '.git\HEAD'
        if (Test-Path -LiteralPath $head -PathType Leaf) {
            $c = (Get-Content -LiteralPath $head -TotalCount 1)
            if ($c -match '^ref: refs/heads/(.+)$') { return $Matches[1] }
            return $c.Substring(0, [Math]::Min(7, $c.Length))
        }
        if (Test-Path -LiteralPath (Join-Path $dir '.git') -PathType Leaf) {
            # worktree/submódulo: deixa o git responder
            $b = git rev-parse --abbrev-ref HEAD 2>$null
            if ($LASTEXITCODE -eq 0) { return $b }
            return $null
        }
        $parent = Split-Path -Parent $dir
        if ($parent -eq $dir) { break }
        $dir = $parent
    }
    return $null
}

function prompt {
    $ok = $?
    $savedExit = $global:LASTEXITCODE
    $e = $global:__WS_ESC
    $path = (Get-Location).Path
    if ($path.StartsWith($HOME, [StringComparison]::OrdinalIgnoreCase)) { $path = '~' + $path.Substring($HOME.Length) }
    $line = "$e[34m$path$e[0m"
    $branch = Get-WSGitBranch
    if ($branch) {
        $dirty = ''
        $st = git status --porcelain --untracked-files=no 2>$null
        if ($st) { $dirty = '*' }
        $line += " $e[90m$branch$dirty$e[0m"
    }
    $last = Get-History -Count 1
    if ($last) {
        $secs = ($last.EndExecutionTime - $last.StartExecutionTime).TotalSeconds
        if ($secs -ge 5) { $line += " $e[33m$([int]$secs)s$e[0m" }
    }
    $envName = ''
    if ($env:CONDA_DEFAULT_ENV) { $envName = "$e[90m$($env:CONDA_DEFAULT_ENV)$e[0m " }
    $color = '35'
    if (-not $ok) { $color = '31' }
    $arrow = [char]0x276F
    $global:LASTEXITCODE = $savedExit
    return "`n$line`n$envName$e[${color}m$arrow$e[0m "
}

#######################################################
# ZOXIDE (por último: o init dele embrulha o prompt definido acima, como pede a doc)
#######################################################
# cd com memória (`z`, e `zi` para escolher via fzf)
if (Test-ProfileCmd 'zoxide') {
    Invoke-Expression (& { (zoxide init powershell | Out-String) })
}
