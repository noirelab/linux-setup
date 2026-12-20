# Misc.Tests.ps1 - fix-bluetooth-audio.ps1 (-DryRun), glaze-ws.ps1 com dados falsos,
# limpeza-semanal.ps1 em pastas falsas e o hook claude-notify.ps1 (caminho sem toast).
. (Join-Path $PSScriptRoot 'TestHelpers.ps1')

Describe 'fix-bluetooth-audio.ps1 -DryRun' {
    $script = Join-Path $WsWinRoot 'fix-bluetooth-audio.ps1'
    It 'aparelho inexistente: mensagem clara, código 1, sem pedir elevação' {
        $r = Invoke-WsScript -Script $script -Arguments @('zz-aparelho-que-nao-existe-zz', '-DryRun')
        $r.ExitCode | Should Be 1
        $r.Output | Should Match "Nenhum dispositivo Bluetooth pareado com 'zz-aparelho-que-nao-existe-zz'"
        $r.Output | Should Not Match 'Pedindo elevação|Exception|CategoryInfo'
    }
    It 'sem argumento (JBL Go 5): sem JBL pareada dá a mesma mensagem; com JBL só lista as ações' {
        $jbl = @(Get-PnpDevice -Class Bluetooth -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -like '*JBL Go 5*' })
        $r = Invoke-WsScript -Script $script -Arguments @('-DryRun')
        if ($jbl.Count -eq 0) {
            $r.ExitCode | Should Be 1
            $r.Output | Should Match "Nenhum dispositivo Bluetooth pareado com 'JBL Go 5'"
        } else {
            $r.ExitCode | Should Be 0
            $r.Output | Should Match '\[dry-run\]'
        }
        $r.Output | Should Not Match 'Pedindo elevação'
    }
    It 'MAC mal formado é tratado como nome (não quebra)' {
        $r = Invoke-WsScript -Script $script -Arguments @('AA:BB', '-DryRun')
        $r.ExitCode | Should Be 1
        $r.Output | Should Match 'Nenhum dispositivo'
    }
}

Describe 'glaze-ws.ps1 com dados falsos (-MockDir)' {
    $mock = New-WsTempDir 'glaze-mock'
    # dois monitores; o da direita (x=1920) tem o foco e mostra a workspace 5
    $mon = '{"data":{"monitors":[{"id":"m2","x":1920,"y":0,"hasFocus":true},{"id":"m1","x":0,"y":0,"hasFocus":false}]}}'
    $ws = '{"data":{"workspaces":[{"name":"1","parentId":"m1","hasFocus":false,"isDisplayed":true,"children":[{}]},' +
          '{"name":"4","parentId":"m2","hasFocus":false,"isDisplayed":false,"children":[{}]},' +
          '{"name":"5","parentId":"m2","hasFocus":true,"isDisplayed":true,"children":[{}]}]}}'
    [IO.File]::WriteAllText((Join-Path $mock 'monitors.json'), $mon)
    [IO.File]::WriteAllText((Join-Path $mock 'workspaces.json'), $ws)
    $gw = Join-Path $WsWinCfg 'glazewm\scripts\glaze-ws.ps1'
    function Invoke-Gw([string[]]$a) { return (& $WsPowerShell -NoProfile -ExecutionPolicy Bypass -File $gw @a -MockDir $mock 2>&1 | Out-String).Trim() }

    It 'focus-rel 1 no monitor 2 -> workspace 4' { Invoke-Gw @('focus-rel', '1') | Should Be 'glazewm command focus --workspace 4' }
    It 'focus-rel 3 no monitor 2 -> workspace 6' { Invoke-Gw @('focus-rel', '3') | Should Be 'glazewm command focus --workspace 6' }
    It 'move-rel 2 move e segue' { (Invoke-Gw @('move-rel', '2')) -replace '\s+', ' ' | Should Be 'glazewm command move --workspace 5 glazewm command focus --workspace 5' }
    It 'move-step next da 5 -> 6; prev da 5 -> 4' {
        (Invoke-Gw @('move-step', 'next')) | Should Match 'move --workspace 6'
        (Invoke-Gw @('move-step', 'prev')) | Should Match 'move --workspace 4'
    }
    It 'focus-empty -> primeira vazia do monitor (6)' { Invoke-Gw @('focus-empty') | Should Be 'glazewm command focus --workspace 6' }
    It 'move-mon 1 -> workspace visível do monitor da esquerda (1)' { Invoke-Gw @('move-mon', '1') | Should Match 'move --workspace 1' }
    It 'move-mon 3 com dois monitores não faz nada' { Invoke-Gw @('move-mon', '3') | Should BeNullOrEmpty }
    It 'move-mon-step next dá a volta para o monitor 1' { Invoke-Gw @('move-mon-step', 'next') | Should Match 'move --workspace 1' }
}

Describe 'limpeza-semanal.ps1 em pastas falsas' {
    $fake = New-WsTempDir 'limpeza'
    $tmp = Join-Path $fake 'Temp'; $lad = Join-Path $fake 'Local'
    New-Item -ItemType Directory -Force -Path (Join-Path $tmp 'sub'), $lad | Out-Null
    $old = Join-Path $tmp 'sub\velho.txt'; $new = Join-Path $tmp 'novo.txt'
    Set-Content -LiteralPath $old -Value 'x'; Set-Content -LiteralPath $new -Value 'y'
    (Get-Item -LiteralPath $old).LastWriteTime = (Get-Date).AddDays(-20)
    $script = Join-Path $WsWinCfg 'scripts\limpeza-semanal.ps1'
    $envs = @{ TEMP = $tmp; TMP = $tmp; LOCALAPPDATA = $lad }

    It '-DryRun só lista' {
        $r = Invoke-WsScript -Script $script -Arguments @('-DryRun') -Env $envs
        $r.Output | Should Match 'velho\.txt'
        Test-Path -LiteralPath $old | Should Be $true
    }
    It 'real: apaga só o que tem mais de 7 dias e grava o log' {
        $r = Invoke-WsScript -Script $script -Env $envs
        Test-Path -LiteralPath $old | Should Be $false
        Test-Path -LiteralPath $new | Should Be $true
        Test-Path -LiteralPath (Join-Path $lad 'win-setup\limpeza-semanal.log') | Should Be $true
    }
}

Describe 'claude-notify.ps1' {
    $hook = Join-Path $WsWinCfg 'claude\hooks\claude-notify.ps1'
    It 'agy cancelado pelo usuário: devolve {} e sai com 0 sem toast' {
        $out = '{"terminationReason":"USER_CANCELED","cwd":"C:\\x"}' | & $WsPowerShell -NoProfile -ExecutionPolicy Bypass -File $hook -Agent agy 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0
        $out.Trim() | Should Be '{}'
    }
}

Describe 'Install-App com instalação de verdade (winget falso)' {
    # O home falso pula o winget, então este caminho só é exercitado aqui.
    $probe = Join-Path (New-WsTempDir 'install-app') 'probe.ps1'
    $code = @'
param([string]$Common, [string]$Json)
. $Common
function winget {
    if ($args[0] -eq 'export') { [IO.File]::WriteAllText($args[2], $Json); $global:LASTEXITCODE = 0 }
    elseif ($args[0] -eq 'list') { $global:LASTEXITCODE = 1 }
    else { $global:LASTEXITCODE = 0 }
}
$a = Install-App -Id 'Teste.Um' -Name 'Um'
$b = Install-App -Id 'Teste.Dois' -Name 'Dois'
$c = Test-WingetInstalled 'teste.um'
"RESULTADO $a $b $c"
'@
    [IO.File]::WriteAllText($probe, $code, (New-Object System.Text.UTF8Encoding $true))
    $common = Join-Path $WsWinRoot 'lib\common.ps1'

    foreach ($case in @(
            @{ Nome = 'vários pacotes já instalados'; Json = "{'Sources':[{'Packages':[{'PackageIdentifier':'A.A'},{'PackageIdentifier':'B.B'}]}]}" },
            @{ Nome = 'um pacote já instalado'; Json = "{'Sources':[{'Packages':[{'PackageIdentifier':'A.A'}]}]}" },
            @{ Nome = 'nenhum pacote instalado'; Json = "{'Sources':[]}" })) {
        It "instala dois apps seguidos e lembra deles: $($case.Nome)" {
            $r = Invoke-WsScript -Script $probe -Arguments @('-Common', $common, '-Json', $case.Json)
            $r.Output | Should Match 'RESULTADO True True True'
            $r.Output | Should Not Match 'tamanho fixo|fixed size|Exception|Exceção'
        }
    }
}
