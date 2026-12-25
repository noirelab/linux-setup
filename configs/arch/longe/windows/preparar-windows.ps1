# Prepara o Windows do maegor para o painel longe.
# Rodar no PowerShell como administrador. Pode rodar de novo sem problema. Não reinicia nada.
param(
    [Parameter(Mandatory)] [string]$Notebook,  # IP do notebook no Tailscale: o único que pode entrar por SSH
    [Parameter(Mandatory)] [string]$Mac,       # placa de rede deste PC, no formato AA-BB-CC-DD-EE-FF
    [Parameter(Mandatory)] [string]$Chave,     # .pub da chave do painel, sem senha: só desliga, reinicia e troca de sistema
    [Parameter(Mandatory)] [string]$Manutencao # .pub de uma chave COM senha: abre o terminal
)
$ErrorActionPreference = 'Stop'

$falhas   = @()

function Passo($nome, [scriptblock]$acao) {
    Write-Host "`n== $nome"
    try { & $acao; Write-Host '   ok' -ForegroundColor Green }
    catch { Write-Host "   FALHOU: $($_.Exception.Message)" -ForegroundColor Red; $script:falhas += $nome }
}

$eu = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $eu.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'Abra o PowerShell como administrador e rode de novo.' -ForegroundColor Red
    exit 1
}

Passo 'Tailscale conectado antes do login' {
    $ts = "$env:ProgramFiles\Tailscale\tailscale.exe"
    if (-not (Test-Path $ts)) { throw 'Tailscale não está instalado.' }
    & $ts set --unattended
    if ($LASTEXITCODE) { throw 'o Tailscale recusou a opção. Confira se você já fez login nele.' }
}

Passo 'Sunshine' {
    if (-not (Get-Service SunshineService -ErrorAction SilentlyContinue)) {
        winget install --id LizardByte.Sunshine --exact --source winget --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE) { throw "o winget terminou com o código $LASTEXITCODE" }
    }
    Set-Service SunshineService -StartupType Automatic
    Start-Service SunshineService
}

Passo 'Inicialização Rápida desligada' {
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled -Value 0 -Type DWord
}

Passo 'Relógio da placa-mãe em UTC, como no Linux' {
    # Sem isto, cada sistema grava a hora de um jeito e o outro abre 3 h errado.
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' -Name RealTimeIsUniversal -Value 1 -Type DWord
    Set-Service w32time -StartupType Automatic
    Start-Service w32time
    w32tm /resync /force | Out-Null   # se falhar agora, o Windows acerta sozinho depois
    $global:LASTEXITCODE = 0
}

Passo 'Não suspender na tomada' {
    powercfg /change standby-timeout-ac 0
    if ($LASTEXITCODE) { throw 'o powercfg recusou' }
}

Passo 'Wake on LAN na placa de rede' {
    $placa = Get-NetAdapter -Physical | Where-Object MacAddress -eq $Mac
    if (-not $placa) { throw "não achei a placa $Mac" }
    # Os nomes mudam conforme o driver: liga os que existirem.
    $achou = 0
    foreach ($opcao in '*WakeOnMagicPacket', 'S5WakeOnLan') {
        if (Get-NetAdapterAdvancedProperty -Name $placa.Name -RegistryKeyword $opcao -ErrorAction SilentlyContinue) {
            Set-NetAdapterAdvancedProperty -Name $placa.Name -RegistryKeyword $opcao -RegistryValue 1 -NoRestart
            $achou++
        }
    }
    if (-not $achou) { throw 'o driver não mostra opção de Wake on LAN' }
    powercfg /deviceenablewake $placa.InterfaceDescription
    if ($LASTEXITCODE) { throw 'o Windows não deixou a placa acordar o PC' }
}

Passo 'Servidor SSH, só com chave e só para o notebook' {
    # Bloqueio tem prioridade sobre liberação: a porta fica fechada até a configuração terminar.
    Get-NetFirewallRule -Name 'longe-ssh-bloqueio' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -Name 'longe-ssh-bloqueio' -DisplayName 'longe: SSH fechado durante a instalação' `
        -Direction Inbound -Protocol TCP -LocalPort 22 -Action Block -Profile Any | Out-Null
    if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
        # Pelo winget: o recurso do Windows depende do Windows Update e já ficou parado.
        winget install --id Microsoft.OpenSSH.Preview --exact --source winget --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE) { throw "o winget terminou com o código $LASTEXITCODE" }
    }
    # Saem as regras abertas que o instalador cria; fica só a restrita.
    Get-NetFirewallRule -Direction Inbound | Where-Object { $_.Name -eq 'longe-ssh' -or $_.Name -like '*OpenSSH*' -or $_.DisplayName -like '*OpenSSH*' } | Remove-NetFirewallRule
    New-NetFirewallRule -Name 'longe-ssh' -DisplayName 'longe: SSH do notebook' -Direction Inbound `
        -Protocol TCP -LocalPort 22 -RemoteAddress $Notebook -Action Allow -Profile Any | Out-Null

    $dir = "$env:ProgramData\ssh"
    $conf = "$dir\sshd_config"
    if (-not (Test-Path $conf)) { Start-Service sshd }   # a primeira partida cria a configuração
    if (-not (Test-Path $conf)) { throw 'o sshd_config não foi criado' }

    $chaves = "$dir\administrators_authorized_keys"
    if ($Chave.Split(' ')[1] -eq $Manutencao.Split(' ')[1]) { throw 'as duas chaves são a mesma' }
    Copy-Item "$PSScriptRoot\longe-porta.ps1" "$dir\longe-porta.ps1" -Force
    $limite = 'restrict,command="C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\ProgramData\ssh\longe-porta.ps1" '
    # Tira linhas antigas destas chaves: uma sem limite, mais acima, valeria no lugar da nova.
    $outras = @(Get-Content $chaves -ErrorAction SilentlyContinue | Where-Object {
        $_ -and -not $_.Contains($Chave.Split(' ')[1]) -and -not $_.Contains($Manutencao.Split(' ')[1]) })
    Set-Content $chaves -Value ($outras + $Manutencao + ($limite + $Chave)) -Encoding Ascii
    # SIDs de Administradores e SYSTEM: funcionam em qualquer idioma do Windows.
    icacls $chaves /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null
    if ($LASTEXITCODE) { throw 'não consegui ajustar a permissão do arquivo de chaves' }

    $linhas = @(Get-Content $conf)
    if ($linhas -notcontains '# longe') {
        Copy-Item $conf "$conf.antes-do-longe" -Force
        # Vale a primeira ocorrência de cada opção, por isso vai no topo.
        Set-Content $conf -Encoding Ascii -Value (@('# longe', 'PasswordAuthentication no', 'KbdInteractiveAuthentication no') + $linhas)
    }
    $exe = (Get-CimInstance Win32_Service -Filter "Name='sshd'").PathName -replace '^"?(.+?\.exe).*$', '$1'
    & $exe -t
    if ($LASTEXITCODE) { throw 'o sshd_config ficou inválido' }
    Set-Service sshd -StartupType Automatic
    Restart-Service sshd
    Remove-NetFirewallRule -Name 'longe-ssh-bloqueio'
}

Write-Host "`n== Resumo"
Write-Host "Usuário do Windows: $env:USERNAME"
Write-Host "IP no Tailscale:    $(& "$env:ProgramFiles\Tailscale\tailscale.exe" ip -4)"
if ($falhas) { Write-Host "Falhou: $($falhas -join '; ')" -ForegroundColor Red; exit 1 }
Write-Host 'Tudo certo. Falta criar o login do Sunshine em https://localhost:47990 e parear.' -ForegroundColor Green
