# Static.Tests.ps1 - checagens sem executar o setup: parse, sintaxe 5.1/7, BOM, JSON/TOML/YAML,
# AutoHotkey, comandos do GlazeWM e auditoria do -DryRun (toda ação com efeito passa pelos helpers).
. (Join-Path $PSScriptRoot 'TestHelpers.ps1')

$AllPs1 = @(Get-ChildItem -LiteralPath $WsWinRoot -Recurse -Filter *.ps1 | Where-Object { $_.FullName -notlike "$WsTestRoot*" })

Describe 'Scripts PowerShell' {
    foreach ($f in $AllPs1) {
        It "$($f.Name): parse sem erros" {
            $errs = $null; $tokens = $null
            [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errs)
            @($errs).Count | Should Be 0
        }
        It "$($f.Name): UTF-8 com BOM se tiver acento (senão o 5.1 lê como ANSI)" {
            $bytes = [IO.File]::ReadAllBytes($f.FullName)
            $nonAscii = $false
            foreach ($b in $bytes) { if ($b -gt 127) { $nonAscii = $true; break } }
            if ($nonAscii) { Test-WsBom $f.FullName | Should Be $true }
        }
        It "$($f.Name): sem sintaxe só do PowerShell 7 (??, ?., ternário, &&, ||)" {
            $errs = $null; $tokens = $null
            [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errs)
            $bad = @($tokens | Where-Object { $_.Kind -in 'QuestionQuestion', 'QuestionQuestionEquals', 'QuestionDot', 'QuestionLBracket', 'AndAnd', 'OrOr' })
            $bad.Count | Should Be 0
        }
        It "$($f.Name): sem parâmetros/APIs que quebram no 5.1 ou no 7" {
            if ($f.DirectoryName -eq $WsTestsDir) { return }   # os testes citam os padrões
            $text = [IO.File]::ReadAllText($f.FullName)
            # só no 7: -Parallel, -AsHashtable, utf8NoBOM, $IsWindows; só no 5.1: Get-WmiObject, ConvertTo-SecureString -AsPlainText sem -Force não importa
            $text | Should Not Match 'ForEach-Object\s+-Parallel|-AsHashtable|utf8NoBOM|\$IsWindows|\$IsLinux|Get-WmiObject|Invoke-WebRequest[^\r\n]*-SkipCertificateCheck'
        }
    }
}

Describe 'Arquivos de configuração' {
    It 'todos os .json do win-setup são JSON válido e sem BOM' {
        foreach ($j in @(Get-ChildItem -LiteralPath (Join-Path $WsWinRoot 'configs') -Recurse -Filter *.json)) {
            { [IO.File]::ReadAllText($j.FullName) | ConvertFrom-Json } | Should Not Throw
            Test-WsBom $j.FullName | Should Be $false
        }
    }
    It 'claude/settings.json usa __HOME__ e não tem /home/noirelab' {
        $t = [IO.File]::ReadAllText((Join-Path $WsWinCfg 'claude\settings.json'))
        $t | Should Match '__HOME__/\.claude/hooks/claude-notify\.ps1'
        $t | Should Not Match '/home/noirelab'
    }
    $py = Find-WsPython
    It 'codex/config.toml é TOML válido (tomllib)' {
        if (-not $py) { Set-TestInconclusive 'python 3 ausente'; return }
        & $py -I -c "import sys,tomllib; tomllib.load(open(sys.argv[1],'rb'))" (Join-Path $WsWinCfg 'codex\config.toml')
        $LASTEXITCODE | Should Be 0
    }
    It 'alacritty.toml gerado do Linux continua TOML válido' {
        if (-not $py) { Set-TestInconclusive 'python 3 ausente'; return }
        & $py -I -c "import sys,tomllib; tomllib.load(open(sys.argv[1],'rb'))" (Join-Path $WsCommon 'alacritty\alacritty.toml')
        $LASTEXITCODE | Should Be 0
    }
}

Describe 'GlazeWM config.yaml (v3)' {
    $py = Find-WsPython
    $yaml = Join-Path $WsWinCfg 'glazewm\config.yaml'
    $cfg = $null
    if ($py) { $cfg = (& $py -I (Join-Path $WsTestsDir 'yaml_subset.py') $yaml | Out-String) | ConvertFrom-Json }

    It 'é YAML válido (parser do subconjunto usado)' {
        if (-not $py) { Set-TestInconclusive 'python 3 ausente'; return }
        $cfg | Should Not BeNullOrEmpty
    }
    It 'só usa chaves de topo conhecidas do GlazeWM v3' {
        if (-not $cfg) { Set-TestInconclusive 'sem parse'; return }
        $known = 'general', 'gaps', 'window_effects', 'window_behavior', 'workspaces', 'window_rules', 'binding_modes', 'keybindings'
        foreach ($k in $cfg.PSObject.Properties.Name) { $known -contains $k | Should Be $true }
        $gen = 'startup_commands', 'shutdown_commands', 'config_reload_commands', 'focus_follows_cursor', 'toggle_workspace_on_refocus', 'cursor_jump', 'hide_method', 'show_all_in_taskbar'
        foreach ($k in $cfg.general.PSObject.Properties.Name) { $gen -contains $k | Should Be $true }
        @('cloak', 'hide', 'place_in_corner') -contains $cfg.general.hide_method | Should Be $true
        @('monitor_focus', 'window_focus') -contains $cfg.general.cursor_jump.trigger | Should Be $true
        foreach ($w in $cfg.workspaces) {
            foreach ($k in $w.PSObject.Properties.Name) { @('name', 'display_name', 'bind_to_monitor', 'keep_alive') -contains $k | Should Be $true }
        }
        foreach ($side in 'focused_window', 'other_windows') {
            @('square', 'rounded', 'small_rounded') -contains $cfg.window_effects.$side.corner_style.style | Should Be $true
        }
    }
    It '9 workspaces, 3 por monitor (NUM_WPM = 3)' {
        if (-not $cfg) { Set-TestInconclusive 'sem parse'; return }
        @($cfg.workspaces).Count | Should Be 9
        foreach ($m in 0, 1, 2) { @($cfg.workspaces | Where-Object { $_.bind_to_monitor -eq $m }).Count | Should Be 3 }
    }

    # Comandos e flags do GlazeWM v3 (packages/wm-common/src/app_command.rs)
    $flags = @{
        'close' = @(); 'ignore' = @(); 'toggle-minimized' = @(); 'set-minimized' = @(); 'toggle-tiling' = @(); 'set-tiling' = @()
        'toggle-tiling-direction' = @(); 'wm-exit' = @(); 'wm-redraw' = @(); 'wm-reload-config' = @(); 'wm-toggle-pause' = @()
        'focus' = @('--direction', '--container-id', '--workspace-in-direction', '--workspace', '--monitor', '--next-active-workspace', '--prev-active-workspace', '--next-workspace', '--prev-workspace', '--next-active-workspace-on-monitor', '--prev-active-workspace-on-monitor', '--recent-workspace')
        'move' = @('--direction', '--workspace-in-direction', '--workspace', '--next-active-workspace', '--prev-active-workspace', '--next-workspace', '--prev-workspace', '--next-active-workspace-on-monitor', '--prev-active-workspace-on-monitor', '--recent-workspace')
        'move-workspace' = @('--direction'); 'resize' = @('--width', '--height'); 'size' = @('--width', '--height')
        'set-floating' = @('--shown-on-top', '--centered', '--x-pos', '--y-pos', '--width', '--height')
        'toggle-floating' = @('--shown-on-top', '--centered'); 'set-fullscreen' = @('--shown-on-top', '--maximized')
        'toggle-fullscreen' = @('--shown-on-top', '--maximized'); 'wm-cycle-focus' = @('--omit-floating', '--omit-fullscreen', '--omit-minimized', '--omit-tiling')
        'wm-enable-binding-mode' = @('--name'); 'wm-disable-binding-mode' = @('--name'); 'shell-exec' = @('--hide-window')
    }
    $keyNames = @('shift', 'lshift', 'rshift', 'control', 'lctrl', 'rctrl', 'alt', 'lalt', 'ralt', 'lwin', 'rwin', 'space', 'escape', 'back', 'tab', 'enter',
        'left', 'right', 'up', 'down', 'page_up', 'page_down', 'insert', 'delete', 'end', 'home', 'print_screen', 'multiply', 'add', 'subtract', 'decimal', 'divide',
        'num_lock', 'scroll_lock', 'caps_lock', 'volume_up', 'volume_down', 'volume_mute', 'media_next_track', 'media_prev_track', 'media_stop', 'media_play_pause',
        'oem_semicolon', 'oem_question', 'oem_tilde', 'oem_open_brackets', 'oem_pipe', 'oem_close_brackets', 'oem_quotes', 'oem_8', 'oem_102', 'oem_plus', 'oem_comma', 'oem_minus', 'oem_period')

    It 'todo comando existe no GlazeWM v3, com flags válidas' {
        if (-not $cfg) { Set-TestInconclusive 'sem parse'; return }
        $all = @()
        foreach ($kb in @($cfg.keybindings) + @($cfg.binding_modes | ForEach-Object { $_.keybindings })) { $all += @($kb.commands) }
        foreach ($r in $cfg.window_rules) { $all += @($r.commands) }
        foreach ($c in $all) {
            $parts = @($c -split '\s+')
            $flags.ContainsKey($parts[0]) | Should Be $true
            if ($parts[0] -eq 'shell-exec') { continue }
            foreach ($p in $parts | Where-Object { $_ -like '--*' }) { $flags[$parts[0]] -contains (($p -split '=')[0]) | Should Be $true }
        }
    }
    It 'todo atalho usa nomes de tecla do GlazeWM (sem caractere literal como / ou =)' {
        if (-not $cfg) { Set-TestInconclusive 'sem parse'; return }
        foreach ($kb in @($cfg.keybindings) + @($cfg.binding_modes | ForEach-Object { $_.keybindings })) {
            foreach ($b in @($kb.bindings)) {
                foreach ($k in ($b -split '\+')) {
                    ($k -match '^([a-z]|[0-9]|f([1-9]|1[0-9]|2[0-4])|numpad[0-9])$' -or $keyNames -contains $k) | Should Be $true
                }
            }
        }
    }
    It 'nenhum atalho repetido' {
        if (-not $cfg) { Set-TestInconclusive 'sem parse'; return }
        $b = @($cfg.keybindings | ForEach-Object { $_.bindings })
        @($b | Group-Object | Where-Object { $_.Count -gt 1 }).Count | Should Be 0
    }
    It 'os scripts chamados pelos atalhos existem e as ações do glaze-ws.ps1 são válidas' {
        $t = [IO.File]::ReadAllText($yaml)
        $actions = @([regex]::Matches($t, 'glaze-ws\.ps1 ([a-z-]+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        $actions.Count | Should BeGreaterThan 0
        $valid = 'focus-rel', 'move-rel', 'focus-step', 'move-step', 'focus-empty', 'move-mon', 'move-mon-step'
        foreach ($a in $actions) { $valid -contains $a | Should Be $true }
        Test-Path -LiteralPath (Join-Path $WsWinCfg 'glazewm\scripts\glaze-ws.ps1') | Should Be $true
    }
}

Describe 'AutoHotkey nava.ahk' {
    $ahk = @("$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe", "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe") | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    It 'carrega sem erro de sintaxe (/iLib: só valida, não roda o script)' {
        if (-not $ahk) { Set-TestInconclusive 'AutoHotkey v2 não instalado'; return }
        $out = Join-Path $WsTestRoot 'ahk-ilib.out'
        $err = Join-Path $WsTestRoot 'ahk-ilib.err'
        $p = Start-Process -FilePath $ahk -ArgumentList @('/ErrorStdOut', '/iLib', "`"$out`"", "`"$(Join-Path $WsWinCfg 'ahk\nava.ahk')`"") -Wait -PassThru -NoNewWindow -RedirectStandardError $err
        $p.ExitCode | Should Be 0
    }
    It 'as ações chamadas no glaze-ws.ps1 pelo AHK são válidas' {
        $t = [IO.File]::ReadAllText((Join-Path $WsWinCfg 'ahk\nava.ahk'))
        $valid = 'focus-rel', 'move-rel', 'focus-step', 'move-step', 'focus-empty', 'move-mon', 'move-mon-step'
        foreach ($m in [regex]::Matches($t, 'GlazeHelper\("([a-z-]+)')) { $valid -contains $m.Groups[1].Value | Should Be $true }
    }
    It 'faz a tecla do / do bransi (scancode 035: / ?, AltGr ; :)' {
        $t = [IO.File]::ReadAllText((Join-Path $WsWinCfg 'ahk\nava.ahk'))
        $t | Should Match '(?m)^SC035::SendText "/"'
        $t | Should Match '(?m)^\+SC035::SendText "\?"'
        $t | Should Match '(?m)^<\^>!SC035::SendText ";"'
        $t | Should Match '(?m)^<\^>!\+SC035::SendText ":"'
    }
    It 'Shift direito e ponto do numpad do bransi (: ; e .)' {
        $t = [IO.File]::ReadAllText((Join-Path $WsWinCfg 'ahk\nava.ahk'))
        $t | Should Match '(?m)^RShift::SendText ":"'
        $t | Should Match '(?m)^<\+RShift::SendText ";"'
        $t | Should Match '(?m)^NumpadDot::SendText "\."'
    }
}

Describe 'Auditoria do -DryRun (AST)' {
    # Todo comando com efeito colateral tem que estar num scriptblock passado a Invoke-FileAction /
    # Invoke-SystemAction (que respeitam -DryRun e o home falso), ou numa função da lista abaixo,
    # com o motivo. O código de Add-AdminAction é string: só roda no Invoke-AdminQueue.
    $sideEffect = @('Set-ItemProperty', 'New-ItemProperty', 'Remove-ItemProperty', 'New-Item', 'Copy-Item', 'Move-Item', 'Remove-Item',
        'Set-Content', 'Add-Content', 'Out-File', 'reg', 'reg.exe', 'powercfg', 'powercfg.exe', 'winget', 'winget.exe', 'Start-Process', 'Stop-Process',
        'Register-ScheduledTask', 'Unregister-ScheduledTask', 'Set-ExecutionPolicy', 'Set-WinUserLanguageList', 'Restart-Service', 'Disable-PnpDevice',
        'Enable-PnpDevice', 'robocopy', 'robocopy.exe', 'Invoke-WebRequest', 'Expand-Archive', 'git', 'claude', 'bun', 'wsl.exe', 'powershell.exe', 'Set-Location', 'Push-Location')
    $sideMethods = @('WriteAllText', 'AppendAllText', 'WriteAllBytes', 'Delete', 'Save', 'SystemParametersInfoStr', 'SystemParametersInfoInts', 'Move', 'Copy')
    # função -> comandos permitidos fora dos helpers (com o motivo)
    $allow = @{
        'Initialize-WSLog'       = @('New-Item')                       # pasta do log em %TEMP%\win-setup ou -LogFile
        'Write-WSLog'            = @('AppendAllText')                  # o próprio log
        'Get-WingetInstalledIds' = @('winget', 'Remove-Item')          # winget export (leitura) para um temp e apaga o temp
        'Test-WingetInstalled'   = @('winget')                         # winget list (leitura); pulado com -DryRun/home falso
        'Invoke-AdminQueue'      = @('New-Item', 'WriteAllText', 'Start-Process') # só depois do return do -DryRun/home falso
        'Get-RepoExtras'         = @('robocopy.exe')                   # robocopy /L: só lista
        'Get-PowerValue'         = @('powercfg')                       # powercfg /q: leitura
    }
    $readOnlyArgs = @{ 'powercfg' = '^/(getactivescheme|list|q)$'; 'wsl' = '^--status$'; 'git' = '^-C$' }

    foreach ($file in @('setup.ps1', 'save_profile.ps1', 'lib\common.ps1')) {
        It "$file`: ações com efeito só via helpers DryRun-aware" {
            $path = Join-Path $WsWinRoot $file
            $errs = $null; $tokens = $null
            $ast = [Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errs)
            $violations = @()
            $nodes = $ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -or $n -is [Management.Automation.Language.InvokeMemberExpressionAst] }, $true)
            foreach ($n in $nodes) {
                if ($n -is [Management.Automation.Language.CommandAst]) {
                    $name = $n.GetCommandName()
                    if (-not $name -or $sideEffect -notcontains $name) { continue }
                    $firstArg = ''
                    if ($n.CommandElements.Count -gt 1) { $firstArg = $n.CommandElements[1].Extent.Text }
                    $key = $name -replace '\.exe$', ''
                    if ($readOnlyArgs.ContainsKey($key) -and $firstArg -match $readOnlyArgs[$key]) {
                        if ($key -ne 'git') { continue }
                        # git -C <dir> remote get-url / rev-parse: leitura
                        if ($n.Extent.Text -match 'remote get-url|rev-parse') { continue }
                    }
                } else {
                    $name = $n.Member.Extent.Text
                    if ($sideMethods -notcontains $name) { continue }
                    # .Delete/.Save/.Copy/.Move só de IO.File/IO.Directory/atalho; ignore coleções
                    if ($name -in 'Delete', 'Copy', 'Move' -and $n.Expression.Extent.Text -notmatch 'IO\.(File|Directory)') { continue }
                }
                $ok = $false
                $p = $n.Parent
                $fn = $null
                while ($p) {
                    if (-not $ok -and $p -is [Management.Automation.Language.ScriptBlockExpressionAst] -and $p.Parent -is [Management.Automation.Language.CommandAst]) {
                        $helper = $p.Parent.GetCommandName()
                        if ($helper -in 'Invoke-FileAction', 'Invoke-SystemAction') { $ok = $true }
                    }
                    if (-not $fn -and $p -is [Management.Automation.Language.FunctionDefinitionAst]) { $fn = $p.Name }
                    $p = $p.Parent
                }
                if (-not $ok -and $fn -and $allow.ContainsKey($fn) -and $allow[$fn] -contains $name) { $ok = $true }
                if (-not $ok) { $violations += ('{0}:{1} {2} (função {3})' -f $file, $n.Extent.StartLineNumber, $name, $fn) }
            }
            ($violations -join "`n") | Should BeNullOrEmpty
        }
    }
    It 'Invoke-AdminQueue sai antes de escrever/elevar com -DryRun e com home falso' {
        $t = [IO.File]::ReadAllText((Join-Path $WsWinRoot 'lib\common.ps1'))
        $body = [regex]::Match($t, '(?s)function Invoke-AdminQueue \{.*?\n\}').Value
        $iDry = $body.IndexOf('if ($script:WS.DryRun)')
        $iFake = $body.IndexOf('if ($script:WS.FakeHome)')
        $iWrite = $body.IndexOf('WriteAllText')
        $iDry | Should BeGreaterThan 0
        $iFake | Should BeGreaterThan 0
        $iWrite | Should BeGreaterThan $iFake
        $iWrite | Should BeGreaterThan $iDry
    }
}
