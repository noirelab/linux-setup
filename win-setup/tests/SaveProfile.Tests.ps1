# SaveProfile.Tests.ps1 - save_profile.ps1 sempre numa CÓPIA do repo (nunca no repo real).
# Regra principal: o Windows nunca apaga nem estraga o que em configs/common é só do Linux.
. (Join-Path $PSScriptRoot 'TestHelpers.ps1')

$LinuxOnly = @('fish', 'kitty', 'systemd', 'scripts', 'tmux', 'wireplumber', 'easyeffects', 'icons', 'sounds', 'openlogi', 'codex', 'btop', 'mimeapps.list', 'claude\settings.json', 'claude\plugins', 'antigravity\hooks.json')

function Get-WsSubSnap([string]$Repo, [string[]]$Rel) {
    $m = @{}
    foreach ($r in $Rel) {
        $p = Join-Path $Repo "configs\common\$r"
        if (Test-Path -LiteralPath $p -PathType Leaf) { $m[$r] = (Get-FileHash -LiteralPath $p).Hash }
        else { foreach ($kv in (Get-WsSnapshot $p).GetEnumerator()) { $m["$r\$($kv.Key)"] = $kv.Value } }
    }
    return $m
}

Describe 'save_profile.ps1: ida e volta (setup -> save) numa cópia do repo' {
    $repo = Copy-WsRepo (New-WsTempDir 'repo-rt')
    $win = Join-Path $repo 'win-setup'
    $h = New-WsTempDir 'home-rt'
    New-WsFakeFonts $h
    $rs = Invoke-WsSetup -TargetHome $h -Extra @('-All') -WinRoot $win
    $cfgBefore = Get-WsSnapshot (Join-Path $repo 'configs')
    $winBefore = Get-WsSnapshot (Join-Path $win 'configs')

    It 'setup da cópia rodou' { $rs.ExitCode | Should Be 0 }

    It '-DryRun não escreve nada no repo' {
        $r = Invoke-WsScript -Script (Join-Path $win 'save_profile.ps1') -Arguments @('-DryRun', '-SourceHome', $h, '-LogFile', (Join-Path $WsTestRoot 'sp-dry.log'))
        $r.ExitCode | Should Be 0
        (Compare-WsSnapshot $cfgBefore (Get-WsSnapshot (Join-Path $repo 'configs'))) -join "`n" | Should BeNullOrEmpty
        (Compare-WsSnapshot $winBefore (Get-WsSnapshot (Join-Path $win 'configs'))) -join "`n" | Should BeNullOrEmpty
    }

    $r = Invoke-WsScript -Script (Join-Path $win 'save_profile.ps1') -Arguments @('-SourceHome', $h, '-LogFile', (Join-Path $WsTestRoot 'sp-rt.log'))
    It 'save real sai com 0' { $r.ExitCode | Should Be 0 }
    It 'configs/ inteiro fica igual (nada apagado, alterado ou criado)' {
        (Compare-WsSnapshot $cfgBefore (Get-WsSnapshot (Join-Path $repo 'configs')) -IgnoreTime) -join "`n" | Should BeNullOrEmpty
    }
    It 'win-setup/configs: só arquivos novos de referência, nada alterado; settings.json volta com __HOME__' {
        $d = @(Compare-WsSnapshot $winBefore (Get-WsSnapshot (Join-Path $win 'configs')) -IgnoreTime)
        $unexpected = @($d | Where-Object { $_ -notmatch '^\+ windows\\(terminal\\settings\.live\.json|alacritty(\\alacritty\.toml)?)$' })
        ($unexpected -join "`n") | Should BeNullOrEmpty
        [IO.File]::ReadAllText((Join-Path $win 'configs\windows\claude\settings.json')) | Should Match '__HOME__/\.claude/hooks'
    }
    It 'nunca salva segredos nem cache' {
        foreach ($bad in 'settings.local.json', 'auth.json', '.credentials.json') {
            @(Get-ChildItem -LiteralPath (Join-Path $repo 'configs') -Recurse -Force -Filter $bad -ErrorAction SilentlyContinue).Count | Should Be 0
        }
    }
}

Describe 'save_profile.ps1: home novo do Windows não apaga nada do Linux' {
    $repo = Copy-WsRepo (New-WsTempDir 'repo-fresh')
    $win = Join-Path $repo 'win-setup'
    $linuxBefore = Get-WsSubSnap $repo $LinuxOnly
    $skillsBefore = @(Get-ChildItem -LiteralPath (Join-Path $repo 'configs\common\claude\skills') -Recurse -File | ForEach-Object { $_.FullName.Substring($repo.Length) })
    $offBefore = @(Get-ChildItem -LiteralPath (Join-Path $repo 'configs\common\claude\skills-off') -Recurse -File | ForEach-Object { $_.FullName.Substring($repo.Length) })

    # Windows recém-instalado: Claude só com o hook do Windows, uma skill editada, uma nova,
    # AGENTS.md editado, um subagent novo e um skills-off sem metade dos arquivos (Defender).
    $h = New-WsTempDir 'home-fresh'
    $c = Join-Path $h '.claude'
    New-Item -ItemType Directory -Force -Path (Join-Path $c 'hooks'), (Join-Path $c 'skills\diagram'), (Join-Path $c 'skills\nova-skill'), (Join-Path $c 'skills-off'), (Join-Path $h '.agents'), (Join-Path $h '.gemini\config\agents') | Out-Null
    Set-Content -LiteralPath (Join-Path $c 'hooks\claude-notify.ps1') -Value '# windows'
    Set-Content -LiteralPath (Join-Path $c 'skills\diagram\SKILL.md') -Value 'editada no Windows'
    Set-Content -LiteralPath (Join-Path $c 'skills\nova-skill\SKILL.md') -Value 'nova'
    Set-Content -LiteralPath (Join-Path $h '.agents\AGENTS.md') -Value 'regras editadas no Windows'
    Set-Content -LiteralPath (Join-Path $h '.gemini\config\agents\novo-agent.md') -Value 'novo'
    $r = Invoke-WsScript -Script (Join-Path $win 'save_profile.ps1') -Arguments @('-SourceHome', $h, '-LogFile', (Join-Path $WsTestRoot 'sp-fresh.log'))

    It 'sai com 0' { $r.ExitCode | Should Be 0 }
    It 'pastas e arquivos só do Linux (fish, kitty, systemd, scripts, ...) ficam idênticos' {
        $after = Get-WsSubSnap $repo $LinuxOnly
        (Compare-WsSnapshot $linuxBefore $after -IgnoreTime) -join "`n" | Should BeNullOrEmpty
    }
    It 'o hook do Linux (herdr-agent-state.sh) continua no repo' {
        Test-Path -LiteralPath (Join-Path $repo 'configs\common\claude\hooks\herdr-agent-state.sh') | Should Be $true
        Test-Path -LiteralPath (Join-Path $repo 'configs\common\claude\hooks\claude-notify.ps1') | Should Be $false
    }
    It 'nenhuma skill nem arquivo de skills-off some' {
        foreach ($f in $skillsBefore + $offBefore) { Test-Path -LiteralPath (Join-Path $repo $f) | Should Be $true }
    }
    It 'o que mudou no Windows volta (skill editada, skill nova, AGENTS.md, subagent novo)' {
        (Get-Content -LiteralPath (Join-Path $repo 'configs\common\claude\skills\diagram\SKILL.md') -Raw).Trim() | Should Be 'editada no Windows'
        Test-Path -LiteralPath (Join-Path $repo 'configs\common\claude\skills\nova-skill\SKILL.md') | Should Be $true
        (Get-Content -LiteralPath (Join-Path $repo 'configs\common\agents\AGENTS.md') -Raw).Trim() | Should Be 'regras editadas no Windows'
        Test-Path -LiteralPath (Join-Path $repo 'configs\common\antigravity\agents\novo-agent.md') | Should Be $true
        @(Get-ChildItem -LiteralPath (Join-Path $repo 'configs\common\antigravity\agents') -Filter *.md).Count | Should BeGreaterThan 6
    }
    It 'avisa o que ficou só no repo' {
        $r.Output | Should Match 'só no repo'
    }
}

Describe 'save_profile.ps1: .gitconfig do Windows sem o gh não tira o gh do Linux' {
    $repo = Copy-WsRepo (New-WsTempDir 'repo-git')
    $win = Join-Path $repo 'win-setup'
    $gcommon = Join-Path $repo 'configs\common\.gitconfig'
    $before = [IO.File]::ReadAllText($gcommon)
    $h = New-WsTempDir 'home-git'
    $rs = Invoke-WsSetup -TargetHome $h -Extra @('-Sections', 'bashrc') -WinRoot $win -GhAuth '0'

    It 'sem mudança no Windows: o .gitconfig do repo fica idêntico' {
        $rs.ExitCode | Should Be 0
        $r = Invoke-WsScript -Script (Join-Path $win 'save_profile.ps1') -Arguments @('-SourceHome', $h, '-LogFile', (Join-Path $WsTestRoot 'sp-git.log'))
        $r.ExitCode | Should Be 0
        [IO.File]::ReadAllText($gcommon) | Should BeExactly $before
    }
    It 'mudança no Windows volta e as seções do gh do Linux continuam' {
        $p = Join-Path $h '.gitconfig'
        [IO.File]::WriteAllText($p, [IO.File]::ReadAllText($p).TrimEnd() + "`n[init]`n`tdefaultBranch = main`n")
        $r = Invoke-WsScript -Script (Join-Path $win 'save_profile.ps1') -Arguments @('-SourceHome', $h, '-LogFile', (Join-Path $WsTestRoot 'sp-git2.log'))
        $r.ExitCode | Should Be 0
        $t = [IO.File]::ReadAllText($gcommon)
        $t | Should Match 'defaultBranch = main'
        $t | Should Match '\[credential "https://github\.com"\]'
        $t | Should Match '\[credential "https://gist\.github\.com"\]'
        ([regex]::Matches($t, '!/usr/bin/gh auth git-credential')).Count | Should Be 2
        $t | Should Not Match '!gh auth'
    }
}

Describe 'save_profile.ps1: repo mais novo (git pull) não é revertido' {
    $repo = Copy-WsRepo (New-WsTempDir 'repo-newer')
    $win = Join-Path $repo 'win-setup'
    $h = New-WsTempDir 'home-newer'
    $code = Join-Path $h 'AppData\Roaming\Code\User'
    New-Item -ItemType Directory -Force -Path $code, (Join-Path $h '.claude\agents') | Out-Null
    Set-Content -LiteralPath (Join-Path $code 'settings.json') -Value '{"velho": true}'
    (Get-Item -LiteralPath (Join-Path $code 'settings.json')).LastWriteTime = (Get-Date).AddDays(-30)
    $agentFile = @(Get-ChildItem -LiteralPath (Join-Path $repo 'configs\common\claude\agents') -File | Select-Object -First 1)
    if ($agentFile.Count -gt 0) {
        Set-Content -LiteralPath (Join-Path $h ".claude\agents\$($agentFile[0].Name)") -Value 'velho'
        (Get-Item -LiteralPath (Join-Path $h ".claude\agents\$($agentFile[0].Name)")).LastWriteTime = (Get-Date).AddDays(-30)
    }
    $vsBefore = (Get-FileHash -LiteralPath (Join-Path $repo 'configs\common\vscode\User\settings.json')).Hash
    $r = Invoke-WsScript -Script (Join-Path $win 'save_profile.ps1') -Arguments @('-SourceHome', $h, '-LogFile', (Join-Path $WsTestRoot 'sp-newer.log'))

    It 'arquivo do repo mais novo que o do Windows é mantido (com aviso)' {
        $r.ExitCode | Should Be 0
        (Get-FileHash -LiteralPath (Join-Path $repo 'configs\common\vscode\User\settings.json')).Hash | Should Be $vsBefore
        $r.Output | Should Match 'repo é mais novo'
    }
    It 'pasta: arquivo mais velho no Windows não sobrescreve o do repo (/XO)' {
        if ($agentFile.Count -eq 0) { Set-TestInconclusive 'sem agents no repo'; return }
        (Get-Content -LiteralPath $agentFile[0].FullName.Replace($WsRepoRoot, $repo) -Raw) | Should Not Match '^velho'
    }
}
