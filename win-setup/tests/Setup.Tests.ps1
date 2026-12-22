# Setup.Tests.ps1 - setup.ps1 em homes falsos: argumentos, -DryRun, implantação real dos
# arquivos e idempotência. Com -TargetHome falso o setup pula registro/winget/rede sozinho.
. (Join-Path $PSScriptRoot 'TestHelpers.ps1')

function New-WsSeededHome([string]$Name) {
    # Home falso com coisas que já existiam: WT com comentários, perfil e esquema do usuário e
    # um atalho antigo no formato velho; perfil do PowerShell escrito à mão; .claude.json.
    $h = New-WsTempDir $Name
    New-WsFakeFonts $h
    $wt = Join-Path $h 'AppData\Local\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState'
    New-Item -ItemType Directory -Force -Path $wt | Out-Null
    $seed = @'
// settings do usuário (com comentários, como o WT grava)
{
    "$schema": "https://aka.ms/terminal-profiles-schema",
    "defaultProfile": "{61c54bbd-c2c6-5271-96e7-009a87ff44bf}",
    /* bloco */
    "actions": [
        { "command": { "action": "copy", "singleLine": false }, "keys": "ctrl+shift+c" },
        { "command": "unbound", "keys": "ctrl+w" }
    ],
    "profiles": {
        "defaults": { "fontSize": 10 },
        "list": [
            { "guid": "{61c54bbd-c2c6-5271-96e7-009a87ff44bf}", "name": "Windows PowerShell", "commandline": "powershell.exe" },
            { "guid": "{11111111-2222-3333-4444-555555555555}", "name": "Meu perfil", "commandline": "cmd.exe" }
        ]
    },
    "schemes": [ { "name": "Meu Esquema", "background": "#000000", "foreground": "#FFFFFF" } ]
}
'@
    [IO.File]::WriteAllText((Join-Path $wt 'settings.json'), $seed)
    $wp = Join-Path $h 'Documents\WindowsPowerShell'
    New-Item -ItemType Directory -Force -Path $wp | Out-Null
    [IO.File]::WriteAllText((Join-Path $wp 'Microsoft.PowerShell_profile.ps1'), "Set-Alias gg git`r`n")
    [IO.File]::WriteAllText((Join-Path $h '.claude.json'), "{`n  `"numStartups`": 3`n}`n")
    return $h
}

Describe 'setup.ps1: argumentos' {
    It 'seção inválida -> código 2 e mensagem' {
        $h = New-WsTempDir 'args'
        $r = Invoke-WsSetup -TargetHome $h -Extra @('-Sections', 'terminal,naoexiste')
        $r.ExitCode | Should Be 2
        $r.Output | Should Match 'naoexiste'
        @(Get-ChildItem -LiteralPath $h -Force).Count | Should Be 0
    }
    It '-List lista as 10 seções e sai com 0' {
        $r = Invoke-WsScript -Script (Join-Path $WsWinRoot 'setup.ps1') -Arguments @('-List')
        $r.ExitCode | Should Be 0
        foreach ($s in 'sistema', 'jogos', 'terminal', 'apps', 'claude', 'dev', 'otimizacoes', 'desktop', 'bloqueio', 'bashrc') { $r.Output | Should Match "(?m)^$s\s" }
    }
}

Describe 'setup.ps1 -All -DryRun' {
    $h = New-WsSeededHome 'dry'
    $before = Get-WsSnapshot $h
    $repoBefore = Get-WsSnapshot (Join-Path $WsRepoRoot 'configs')
    $winBefore = Get-WsSnapshot (Join-Path $WsWinRoot 'configs')
    $adminDir = Join-Path $env:TEMP 'win-setup'
    $adminBefore = @(Get-ChildItem -LiteralPath $adminDir -Filter 'admin-*.ps1' -ErrorAction SilentlyContinue).Count
    $r = Invoke-WsSetup -TargetHome $h -Extra @('-All', '-DryRun')

    It 'sai com 0 e sem exceção' {
        $r.ExitCode | Should Be 0
        $r.Output | Should Not Match 'interrompida|Exception|CategoryInfo'
    }
    It 'não muda nada no home falso' {
        (Compare-WsSnapshot $before (Get-WsSnapshot $h)) -join "`n" | Should BeNullOrEmpty
    }
    It 'não muda nada no repo' {
        (Compare-WsSnapshot $repoBefore (Get-WsSnapshot (Join-Path $WsRepoRoot 'configs'))) -join "`n" | Should BeNullOrEmpty
        (Compare-WsSnapshot $winBefore (Get-WsSnapshot (Join-Path $WsWinRoot 'configs'))) -join "`n" | Should BeNullOrEmpty
    }
    It 'não cria o script de admin em %TEMP%' {
        @(Get-ChildItem -LiteralPath $adminDir -Filter 'admin-*.ps1' -ErrorAction SilentlyContinue).Count | Should Be $adminBefore
    }
    It 'cada seção roda e imprime ações' {
        foreach ($s in 'sistema', 'jogos', 'terminal', 'apps', 'claude', 'dev', 'otimizacoes', 'desktop', 'bloqueio', 'bashrc') {
            $r.Output | Should Match "=== $s ==="
        }
        $r.Output | Should Match 'Seções: sistema, jogos, terminal, apps, claude, dev, otimizacoes, desktop, bloqueio, bashrc'
        ([regex]::Matches($r.Output, '\[dry-run\]')).Count | Should BeGreaterThan 30
    }
    It 'ações de admin ficam na fila e são só listadas' {
        $r.Output | Should Match 'Ações que precisam de administrador \(\d+\)'
        $r.Output | Should Match '\[dry-run\] \(admin\) Tela de bloqueio'
    }
    It 'as Nerd Fonts iriam para a pasta de fontes do usuário (sem admin)' {
        # com as fontes falsas: "já instalada"; sem elas, o destino é LOCALAPPDATA\Microsoft\Windows\Fonts
        $r.Output | Should Match 'Fonte JetBrainsMonoNerdFont já instalada'
        $h2 = New-WsTempDir 'dryfonts'
        $r2 = Invoke-WsSetup -TargetHome $h2 -Extra @('-Sections', 'terminal', '-DryRun')
        $sysFonts = @(Get-ChildItem (Join-Path $env:SystemRoot 'Fonts') -Filter 'JetBrainsMonoNerdFont-*.ttf' -ErrorAction SilentlyContinue).Count
        if ($sysFonts -eq 0) {
            $r2.Output | Should Match ([regex]::Escape((Join-Path $h2 'AppData\Local\Microsoft\Windows\Fonts')))
            $r2.Output | Should Match 'registrar os \.ttf de JetBrainsMonoNerdFont em HKCU'
        }
        @(Get-ChildItem -LiteralPath $h2 -Force).Count | Should Be 0
    }
}

Describe 'setup.ps1 -All num home falso (implantação real dos arquivos)' {
    $h = New-WsSeededHome 'real'
    $r1 = Invoke-WsSetup -TargetHome $h -Extra @('-All')
    $snap1 = Get-WsSnapshot $h
    $hf = $h -replace '\\', '/'
    $wtPath = Join-Path $h 'AppData\Local\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'

    It 'sai com 0 sem seção interrompida' {
        $r1.ExitCode | Should Be 0
        $r1.Output | Should Not Match 'interrompida'
        $r1.Output | Should Not Match ' x '
    }
    It 'não tenta rede nem sistema: winget/registro/fila de admin pulados' {
        # o winget aparece pulado se faltar algum app nesta máquina; com tudo instalado não aparece,
        # mas em nenhum caso pode rodar uma instalação de verdade
        # (o log grava "run: <ação>" só quando a ação executa de verdade)
        $log = [IO.File]::ReadAllText($r1.Log)
        $log | Should Not Match 'run: winget'
        $log | Should Not Match 'run: reg '
        $r1.Output | Should Match '\[home falso\] pulado: reg HKCU'
        $r1.Output | Should Match '\[home falso\] pulado: \(admin\)'
    }
    It 'arquivos esperados existem' {
        $expected = @(
            '.config\powershell\profile.ps1', 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1', 'Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1',
            'AppData\Roaming\alacritty\alacritty.toml', 'AppData\Roaming\alacritty\themes\noctalia.toml', 'AppData\Roaming\yt-dlp\config',
            'Pictures\wallpaper.jpg', 'Pictures\wallpaper-pb.jpg', '.local\bin\limpeza-semanal.ps1',
            'AppData\Roaming\Code\User\settings.json', 'AppData\Roaming\Code\User\keybindings.json', 'AppData\Roaming\opendeck\settings.json',
            '.agents\AGENTS.md', '.agents\memory\MEMORY.md', '.claude\settings.json', '.claude\keybindings.json', '.claude\CLAUDE.md', '.claude\hooks\claude-notify.ps1',
            '.claude\hooks\herdr-agent-state.sh', '.codex\AGENTS.md', '.codex\config.toml', '.gemini\AGENTS.md', '.gemini\config\AGENTS.md',
            '.gemini\config\hooks.json', 'AppData\Roaming\Docker\settings-store.json',
            '.glzr\glazewm\config.yaml', '.glzr\glazewm\scripts\glaze-ws.ps1', '.config\ahk\nava.ahk',
            'AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\GlazeWM.lnk',
            'AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\nava-ahk.lnk',
            '.bashrc', '.gitconfig')
        $missing = @($expected | Where-Object { -not (Test-Path -LiteralPath (Join-Path $h $_)) })
        ($missing -join ', ') | Should BeNullOrEmpty
        foreach ($a in @(Get-ChildItem -LiteralPath (Join-Path $WsCommon 'antigravity\agents') -Filter *.md)) {
            Test-Path -LiteralPath (Join-Path $h ".gemini\config\agents\$($a.Name)") | Should Be $true
        }
        # OpenDeck sem a pasta plugins
        Test-Path -LiteralPath (Join-Path $h 'AppData\Roaming\opendeck\plugins') | Should Be $false
    }
    It 'Claude settings.json: JSON válido, sem BOM, caminhos do Windows, sem /home/noirelab nem __HOME__' {
        $p = Join-Path $h '.claude\settings.json'
        Test-WsBom $p | Should Be $false
        $t = [IO.File]::ReadAllText($p)
        $t | Should Not Match '/home/noirelab'
        $t | Should Not Match '__HOME__'
        $j = $t | ConvertFrom-Json
        $j.hooks.Stop[0].hooks[0].command | Should Match ([regex]::Escape("$hf/.claude/hooks/claude-notify.ps1"))
        $j.hooks.Notification[0].matcher | Should Be 'permission_prompt'
        $j.autoMemoryDirectory | Should Be "$hf/.agents/memory"
        $j.model | Should Be 'opus'
        $j.language | Should Be 'portuguese'
    }
    It '.claude.json ganhou preferredNotifChannel sem perder o resto' {
        $j = Read-WsJson (Join-Path $h '.claude.json')
        $j.preferredNotifChannel | Should Be 'notifications_disabled'
        $j.numStartups | Should Be 3
    }
    It 'AGENTS.md ligado (hardlink ou symlink) em Claude, Codex e Antigravity' {
        $src = Join-Path $h '.agents\AGENTS.md'
        Test-SameContentForTest $src (Join-Path $WsCommon 'agents\AGENTS.md') | Should Be $true
        foreach ($l in '.claude\CLAUDE.md', '.codex\AGENTS.md', '.gemini\AGENTS.md', '.gemini\config\AGENTS.md') {
            $i = Get-Item -LiteralPath (Join-Path $h $l) -Force
            @('HardLink', 'SymbolicLink') -contains $i.LinkType | Should Be $true
            Test-SameContentForTest $src $i.FullName | Should Be $true
        }
    }
    It 'skills, skills-off, agents e hooks do repo presentes; junctions no Antigravity' {
        foreach ($d in 'skills', 'skills-off', 'agents', 'hooks') {
            $srcDir = Join-Path $WsCommon "claude\$d"
            if (-not (Test-Path -LiteralPath $srcDir)) { continue }
            foreach ($s in @(Get-ChildItem -LiteralPath $srcDir)) {
                Test-Path -LiteralPath (Join-Path $h ".claude\$d\$($s.Name)") | Should Be $true
            }
        }
        foreach ($s in @(Get-ChildItem -LiteralPath (Join-Path $WsCommon 'claude\skills') -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') })) {
            $j = Get-Item -LiteralPath (Join-Path $h ".gemini\config\skills\$($s.Name)") -Force
            $j.LinkType | Should Be 'Junction'
            Test-Path -LiteralPath (Join-Path $j.FullName 'SKILL.md') | Should Be $true
        }
        $hj = Read-WsJson (Join-Path $h '.gemini\config\hooks.json')
        $hj.notificacao.Stop[0].command | Should Match ([regex]::Escape("$hf/.claude/hooks/claude-notify.ps1"))
    }
    It 'Windows Terminal: JSON válido, esquemas Nava, padrões e perfis do usuário preservados' {
        $j = Read-WsJson $wtPath
        @($j.schemes | Where-Object { $_.name -eq 'Nava Azul' }).Count | Should Be 1
        @($j.schemes | Where-Object { $_.name -eq 'Nava Brasa' }).Count | Should Be 1
        @($j.schemes | Where-Object { $_.name -eq 'Meu Esquema' }).Count | Should Be 1
        @($j.profiles.list | Where-Object { $_.name -eq 'Meu perfil' }).Count | Should Be 1
        $d = $j.profiles.defaults
        $d.colorScheme | Should Be 'Nava Azul'
        $d.opacity | Should Be 62
        $d.useAcrylic | Should Be $true
        $d.historySize | Should Be 20000
        $d.font.face | Should Be 'JetBrainsMono Nerd Font'
        $d.fontSize | Should Be 10
        $j.focusFollowMouse | Should Be $true
        # formato antigo (só actions com keys): sem duplicar a tecla ctrl+shift+c e mantendo ctrl+w do usuário
        $keys = @($j.actions | Where-Object { $_.PSObject.Properties['keys'] } | ForEach-Object { $_.keys })
        if ($j.PSObject.Properties['keybindings']) { $keys += @($j.keybindings | ForEach-Object { $_.keys }) }
        @($keys | Group-Object | Where-Object { $_.Count -gt 1 }).Count | Should Be 0
        $keys -contains 'ctrl+w' | Should Be $true
        $keys -contains 'alt+shift+plus' | Should Be $true
        # Ctrl+V solto para o app (colar print no Claude Code/Codex)
        @($j.actions | Where-Object { $_.PSObject.Properties['keys'] -and $_.keys -eq 'ctrl+v' -and $_.command -eq 'unbound' }).Count | Should Be 1
    }
    It 'Windows Terminal no formato novo (keybindings): Ctrl+V sai do paste do terminal' {
        $hk = New-WsTempDir 'wtnew'
        $wtk = Join-Path $hk 'AppData\Local\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState'
        New-Item -ItemType Directory -Force -Path $wtk | Out-Null
        $seedNew = '{ "actions": [ { "command": "paste", "id": "Terminal.PasteFromClipboard" } ], "keybindings": [ { "id": "Terminal.PasteFromClipboard", "keys": "ctrl+v" }, { "id": "Terminal.CopyToClipboard", "keys": "ctrl+c" } ], "profiles": { "defaults": {}, "list": [] }, "schemes": [] }'
        [IO.File]::WriteAllText((Join-Path $wtk 'settings.json'), $seedNew)
        $rk = Invoke-WsSetup -TargetHome $hk -Extra @('-Sections', 'terminal')
        $rk.ExitCode | Should Be 0
        $jk = Read-WsJson (Join-Path $wtk 'settings.json')
        $v = @($jk.keybindings | Where-Object { $_.keys -eq 'ctrl+v' })
        $v.Count | Should Be 1
        $null -eq $v[0].id | Should Be $true
        @($jk.keybindings | Where-Object { $_.keys -eq 'ctrl+c' -and $_.id -eq 'Terminal.CopyToClipboard' }).Count | Should Be 1
        @($jk.keybindings | Where-Object { $_.keys -eq 'ctrl+shift+v' -and $_.id -eq 'User.nava.paste' }).Count | Should Be 1
    }
    It 'Claude Code: Ctrl+V cola imagem (keybindings.json)' {
        $kb = Read-WsJson (Join-Path $h '.claude\keybindings.json')
        $chat = @($kb.bindings | Where-Object { $_.context -eq 'Chat' })
        $chat[0].bindings.'ctrl+v' | Should Be 'chat:imagePaste'
    }
    It 'Nava Brasa tem as cores de configs/common/kitty/themes/noctalia.conf' {
        $kitty = @{}
        foreach ($l in [IO.File]::ReadAllLines((Join-Path $WsCommon 'kitty\themes\noctalia.conf'))) {
            if ($l -match '^\s*(\S+)\s+(#[0-9a-fA-F]{6})\s*$') { $kitty[$Matches[1]] = $Matches[2].ToUpper() }
        }
        $map = @{ 'black' = 'color0'; 'red' = 'color1'; 'green' = 'color2'; 'yellow' = 'color3'; 'blue' = 'color4'; 'purple' = 'color5'; 'cyan' = 'color6'; 'white' = 'color7'
            'brightBlack' = 'color8'; 'brightRed' = 'color9'; 'brightGreen' = 'color10'; 'brightYellow' = 'color11'; 'brightBlue' = 'color12'; 'brightPurple' = 'color13'
            'brightCyan' = 'color14'; 'brightWhite' = 'color15'; 'background' = 'background'; 'foreground' = 'foreground'; 'cursorColor' = 'cursor'; 'selectionBackground' = 'selection_background' }
        $s = (Read-WsJson $wtPath).schemes | Where-Object { $_.name -eq 'Nava Brasa' }
        foreach ($k in $map.Keys) { "$k=$($s.$k.ToUpper())" | Should Be "$k=$($kitty[$map[$k]])" }
    }
    It 'stubs do perfil PowerShell: UTF-8 com BOM, marcador, e o perfil antigo virou backup' {
        foreach ($p in 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1', 'Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1') {
            $f = Join-Path $h $p
            Test-WsBom $f | Should Be $true
            [IO.File]::ReadAllText($f) | Should Match '^﻿?# win-setup: carrega o perfil versionado'
        }
        @(Get-ChildItem -LiteralPath (Join-Path $h 'Documents\WindowsPowerShell') -Filter '*.backup.*').Count | Should Be 1
    }
    It 'alacritty.toml: import absoluto, Nerd Font, sem X11, com [terminal.shell]' {
        $t = [IO.File]::ReadAllText((Join-Path $h 'AppData\Roaming\alacritty\alacritty.toml'))
        $t | Should Match ([regex]::Escape("import = [`"$hf/AppData/Roaming/alacritty/themes/noctalia.toml`"]"))
        $t | Should Match 'JetBrainsMono Nerd Font'
        $t | Should Not Match 'WINIT_X11_SCALE_FACTOR'
        $t | Should Match '\[terminal\.shell\]'
        $t | Should Not Match '__APPDATA__'
    }
    It '.bashrc: LF, zoxide/cargo protegidos, bloco do win-setup, bash -n passa' {
        $p = Join-Path $h '.bashrc'
        $t = [IO.File]::ReadAllText($p)
        $t.Contains("`r") | Should Be $false
        $t | Should Match 'command -v zoxide >/dev/null 2>&1 && eval'
        $t | Should Match '# --- win-setup \(Git Bash no Windows\) ---'
        $bash = Find-WsBash
        if ($bash) { & $bash -n ($p -replace '\\', '/'); $LASTEXITCODE | Should Be 0 }
    }
    It '.gitconfig com gh logado: helper do gh pelo PATH' {
        $t = [IO.File]::ReadAllText((Join-Path $h '.gitconfig'))
        $t | Should Match '!gh auth git-credential'
        $t | Should Not Match '/usr/bin/gh'
        $r1.Output | Should Match 'Credenciais do GitHub pelo gh'
    }
    It '.gitconfig sem gh logado: sem seção de credencial, gerenciador do Windows continua' {
        $hg = New-WsTempDir 'nogh'
        $rg = Invoke-WsSetup -TargetHome $hg -Extra @('-Sections', 'bashrc') -GhAuth '0'
        $rg.ExitCode | Should Be 0
        $t = [IO.File]::ReadAllText((Join-Path $hg '.gitconfig'))
        $t | Should Match '\[user\]'
        $t | Should Match 'name = noirelab'
        $t | Should Not Match 'credential|gh auth|helper'
        $rg.Output | Should Match 'gh não está logado'
        # segunda execução não regrava
        $rg2 = Invoke-WsSetup -TargetHome $hg -Extra @('-Sections', 'bashrc') -GhAuth '0'
        $rg2.Output | Should Match '\.gitconfig já atualizado'
    }
    It 'Docker sem AutoStart' {
        (Read-WsJson (Join-Path $h 'AppData\Roaming\Docker\settings-store.json')).AutoStart | Should Be $false
    }
    It 'fontes: nada baixado com home falso (rede pulada) e só a pasta do usuário' {
        $h3 = New-WsTempDir 'nofonts'
        $r3 = Invoke-WsSetup -TargetHome $h3 -Extra @('-Sections', 'terminal')
        $r3.ExitCode | Should Be 0
        $sysFonts = @(Get-ChildItem (Join-Path $env:SystemRoot 'Fonts') -Filter 'JetBrainsMonoNerdFont-*.ttf' -ErrorAction SilentlyContinue).Count
        if ($sysFonts -eq 0) { $r3.Output | Should Match '\[home falso\] pulado: baixar a Nerd Font JetBrainsMono \(rede\)' }
        @(Get-ChildItem -LiteralPath $h3 -Recurse -Filter *.ttf -ErrorAction SilentlyContinue).Count | Should Be 0
    }

    # ---------------------------------------------------------------- idempotência
    $r2 = Invoke-WsSetup -TargetHome $h -Extra @('-All')
    $snap2 = Get-WsSnapshot $h

    It 'segunda execução: código 0 e nenhum arquivo alterado, criado ou apagado' {
        $r2.ExitCode | Should Be 0
        (Compare-WsSnapshot $snap1 $snap2) -join "`n" | Should BeNullOrEmpty
    }
    It 'segunda execução: nenhum backup novo nem link refeito' {
        $r2.Output | Should Not Match 'backup '
        $r2.Output | Should Not Match 'remover link antigo|trocar cópia por link|movido para'
        $r2.Output | Should Match 'Windows Terminal já configurado'
        $r2.Output | Should Match 'settings\.json já atualizado'
    }
    It 'segunda execução: sem esquemas, atalhos ou linhas duplicadas' {
        $j = Read-WsJson $wtPath
        @($j.schemes | Group-Object name | Where-Object { $_.Count -gt 1 }).Count | Should Be 0
        @($j.actions | Where-Object { $_.PSObject.Properties['id'] -and $_.id -like 'User.nava.*' } | Group-Object id | Where-Object { $_.Count -gt 1 }).Count | Should Be 0
        $stub = [IO.File]::ReadAllText((Join-Path $h 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1'))
        ([regex]::Matches($stub, 'win-setup: carrega')).Count | Should Be 1
        ([regex]::Matches([IO.File]::ReadAllText((Join-Path $h '.claude.json')), 'preferredNotifChannel')).Count | Should Be 1
        ([regex]::Matches([IO.File]::ReadAllText((Join-Path $h '.bashrc')), '# --- win-setup')).Count | Should Be 1
    }
}

