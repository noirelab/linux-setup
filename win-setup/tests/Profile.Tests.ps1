# Profile.Tests.ps1 - o perfil PowerShell carrega limpo num powershell -NoProfile sem eza/bat/
# zoxide/conda no PATH, o conda fica sob demanda, cc/cc2 certos e o prompt renderiza.
. (Join-Path $PSScriptRoot 'TestHelpers.ps1')

Describe 'configs/windows/powershell/profile.ps1' {
    $profilePath = Join-Path $WsWinCfg 'powershell\profile.ps1'
    $probe = Join-Path $WsTestRoot 'profile-probe.ps1'
    $fakeHome = New-WsTempDir 'profile-home'
    # Roda num processo novo com PATH mínimo (sem eza, bat, rg, zoxide, conda) e HOME falso.
    $probeText = @'
param([string]$ProfilePath, [string]$FakeHome)
$ErrorActionPreference = 'Continue'
$env:Path = "$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
$env:USERPROFILE = $FakeHome
Set-Variable -Name HOME -Value $FakeHome -Force -Scope Global -ErrorAction SilentlyContinue
$Error.Clear()
$sw = [Diagnostics.Stopwatch]::StartNew()
. $ProfilePath
$sw.Stop()
$res = [ordered]@{}
$res.loadErrors = @($Error | ForEach-Object { $_.ToString() })
$res.loadMs = $sw.ElapsedMilliseconds
$res.lsBody = (Get-Command ls -CommandType Function -ErrorAction SilentlyContinue).Definition
$res.catBody = (Get-Command cat -CommandType Function -ErrorAction SilentlyContinue).Definition
$res.grepDefined = [bool](Get-Command grep -CommandType Function -ErrorAction SilentlyContinue)
$res.zDefined = [bool](Get-Command z -ErrorAction SilentlyContinue)
$res.condaType = [string](Get-Command conda -ErrorAction SilentlyContinue).CommandType
$res.condaModule = [bool](Get-Module Conda)
$res.condaExe = [string]$env:CONDA_EXE
$res.cdAlias = [bool](Test-Path Alias:cd)
foreach ($n in 'cc', 'cc2', 'cod', 'op', 'ead', 'extract', 'mkdirg', 'up', 'bd', 'gcom', 'lazyg', 'docker-clean', 'whatsmyip', 'ftext', 'openports', '..') {
    $res["fn_$n"] = [bool](Get-Command $n -CommandType Function -ErrorAction SilentlyContinue)
}
# cc / cc2 com um "claude" falso (função vence o executável)
$global:calls = @()
function global:claude { $global:calls += ,@([string]$env:CLAUDE_CONFIG_DIR, ($args -join ' ')) }
$env:CLAUDE_CONFIG_DIR = $null
cc -p oi
cc2 --resume
$res.ccArgs = $global:calls[0][1]
$res.ccEnv = $global:calls[0][0]
$res.cc2Args = $global:calls[1][1]
$res.cc2Env = $global:calls[1][0]
$res.envAfterCc2 = [string]$env:CLAUDE_CONFIG_DIR
# conda chamado sem instalação: avisa e continua sendo a função lazy
$res.condaWarn = (conda 3>&1 | Out-String).Trim()
$res.condaTypeAfter = [string](Get-Command conda -ErrorAction SilentlyContinue).CommandType
# prompt
Set-Location $FakeHome
$res.prompt = prompt
$res.promptOk = $true
$res | ConvertTo-Json -Depth 4
'@
    [IO.File]::WriteAllText($probe, $probeText, (New-Object Text.UTF8Encoding $true))
    $raw = & $WsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $probe -ProfilePath $profilePath -FakeHome $fakeHome 2>&1 | Out-String
    $j = $null
    try { $j = $raw.Substring($raw.IndexOf('{')) | ConvertFrom-Json } catch { }

    It 'o probe devolveu JSON' {
        if (-not $j) { $raw | Should Be '(JSON)' }
        $j | Should Not BeNullOrEmpty
    }
    It 'carrega sem nenhum erro' { ($j.loadErrors -join "`n") | Should BeNullOrEmpty }
    It 'carrega rápido (< 3 s, sem hook do conda)' { $j.loadMs | Should BeLessThan 3000 }
    It 'sem eza/bat: ls e cat caem no Get-ChildItem/Get-Content; grep e z não existem' {
        $j.lsBody | Should Match 'Get-ChildItem'
        $j.catBody | Should Match 'Get-Content'
        $j.grepDefined | Should Be $false
        $j.zDefined | Should Be $false
        $j.cdAlias | Should Be $false
    }
    It 'conda é lazy: função, nenhum módulo/hook carregado na abertura' {
        $j.condaType | Should Be 'Function'
        $j.condaModule | Should Be $false
        $j.condaExe | Should BeNullOrEmpty
    }
    It 'conda sem Miniconda: avisa e continua disponível' {
        $j.condaWarn | Should Match 'conda não encontrado'
        $j.condaTypeAfter | Should Be 'Function'
    }
    It 'funções do .bashrc/fish existem' {
        foreach ($n in 'cc', 'cc2', 'cod', 'op', 'ead', 'extract', 'mkdirg', 'up', 'bd', 'gcom', 'lazyg', 'docker-clean', 'whatsmyip', 'ftext', 'openports', '..') {
            "$n=$($j."fn_$n")" | Should Be "$n=True"
        }
    }
    It 'cc = claude --dangerously-skip-permissions, na conta padrão' {
        $j.ccArgs | Should Be '--dangerously-skip-permissions -p oi'
        $j.ccEnv | Should BeNullOrEmpty
    }
    It 'cc2 usa ~\.claude-conta2 e restaura o CLAUDE_CONFIG_DIR' {
        $j.cc2Args | Should Be '--dangerously-skip-permissions --resume'
        $j.cc2Env | Should Be (Join-Path $fakeHome '.claude-conta2')
        $j.envAfterCc2 | Should BeNullOrEmpty
    }
    It 'prompt renderiza: ~, seta ❯ e cores ANSI' {
        $j.prompt | Should Match '~'
        $j.prompt | Should Match ([string][char]0x276F)
        $j.prompt | Should Match ([regex]::Escape([string][char]27 + '[34m'))
    }
    It 'zoxide é iniciado por último (o init embrulha o prompt)' {
        $t = [IO.File]::ReadAllText($profilePath)
        $t.LastIndexOf('zoxide init powershell') | Should BeGreaterThan $t.IndexOf('function prompt')
    }
}
