<#
.SYNOPSIS
    Reconecta uma JBL Go 5 pareada e devolve a saída de áudio dela (porta do fix-bluetooth-audio.sh).

.DESCRIPTION
    Sem argumento, procura o dispositivo Bluetooth pareado cujo nome contém "JBL Go 5".
    Passe outro nome, ou o endereço MAC (AA:BB:CC:DD:EE:FF), para escolher outro.

    1. desliga e liga os nós Bluetooth do aparelho (A2DP/AVRCP), o que força a renegociação
       do perfil de áudio (o "bluetoothctl disconnect/connect" do Linux);
    2. espera o endpoint de áudio aparecer e o define como saída padrão (console,
       multimídia e comunicação), como o "wpctl set-default";
    3. se o endpoint não aparecer, reinicia o serviço de áudio do Windows (Audiosrv, o
       equivalente do WirePlumber) e tenta de novo uma vez.
    Desligar/ligar dispositivos e reiniciar o Audiosrv exige administrador: o script pede
    elevação sozinho.

.PARAMETER Device
    Nome (parte do nome) ou MAC do dispositivo. Padrão: JBL Go 5.
.PARAMETER DryRun
    Mostra o que faria, sem desligar nada nem trocar a saída padrão.

.EXAMPLE
    .\fix-bluetooth-audio.ps1
.EXAMPLE
    .\fix-bluetooth-audio.ps1 AA:BB:CC:DD:EE:FF
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Device = 'JBL Go 5',
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

function Stop-WithError([string]$Message, [int]$Code = 1) {
    Write-Host "Erro: $Message" -ForegroundColor Red
    exit $Code
}

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Get-Command Get-PnpDevice -ErrorAction SilentlyContinue)) { Stop-WithError 'Get-PnpDevice não disponível (módulo PnpDevice).' }

# ---------------------------------------------------------------- achar o aparelho

$isMac = $Device -match '^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$'
$macKey = ''
if ($isMac) { $macKey = ($Device -replace '[:-]', '').ToUpper() }

function Get-BtNodes {
    $all = @(Get-PnpDevice -Class Bluetooth -ErrorAction SilentlyContinue)
    if ($isMac) { return @($all | Where-Object { $_.InstanceId.ToUpper().Contains($macKey) }) }
    return @($all | Where-Object { $_.FriendlyName -and $_.FriendlyName -like "*$Device*" })
}

$nodes = Get-BtNodes
if ($nodes.Count -eq 0) {
    Stop-WithError "Nenhum dispositivo Bluetooth pareado com '$Device'. Pareie primeiro (Configurações > Bluetooth) ou passe o nome/MAC."
}

# Um aparelho tem vários nós (o principal + serviços A2DP/AVRCP/HFP); todos com o mesmo MAC.
$macs = @($nodes | ForEach-Object { if ($_.InstanceId -match '([0-9A-Fa-f]{12})(?:_|\\|$)') { $Matches[1].ToUpper() } } | Sort-Object -Unique)
if ($macs.Count -gt 1 -and -not $isMac) {
    Write-Host "Mais de um aparelho encontrado com '$Device':" -ForegroundColor Yellow
    foreach ($m in $macs) { Write-Host ('  ' + (($m -split '(..)' | Where-Object { $_ }) -join ':')) }
    Stop-WithError 'Passe o MAC do aparelho desejado.' 2
}

$alias = ($nodes | Where-Object { $_.FriendlyName } | Sort-Object { $_.FriendlyName.Length } | Select-Object -First 1).FriendlyName
if (-not $alias) { $alias = $Device }
Write-Host "Aparelho: $alias"
$nodes | Format-Table -AutoSize Status, FriendlyName, InstanceId | Out-String -Width 200 | Write-Host

# Precisa de admin para Disable/Enable-PnpDevice e Restart-Service: relança elevado.
if (-not $DryRun -and -not (Test-IsAdmin)) {
    Write-Host 'Pedindo elevação (UAC) para reconectar o aparelho...'
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", "`"$Device`"")
    try {
        $p = Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Verb RunAs -Wait -PassThru
        exit $p.ExitCode
    } catch { Stop-WithError "Elevação cancelada: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------- saída padrão (IPolicyConfig)

$policySrc = @'
using System;
using System.Runtime.InteropServices;
namespace WinSetupAudio {
    [ComImport, Guid("f8679f50-850a-41cf-9c72-430f290290c8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPolicyConfig {
        [PreserveSig] int GetMixFormat([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr fmt);
        [PreserveSig] int GetDeviceFormat([MarshalAs(UnmanagedType.LPWStr)] string id, int def, IntPtr fmt);
        [PreserveSig] int ResetDeviceFormat([MarshalAs(UnmanagedType.LPWStr)] string id);
        [PreserveSig] int SetDeviceFormat([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr a, IntPtr b);
        [PreserveSig] int GetProcessingPeriod([MarshalAs(UnmanagedType.LPWStr)] string id, int def, IntPtr a, IntPtr b);
        [PreserveSig] int SetProcessingPeriod([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr a);
        [PreserveSig] int GetShareMode([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr a);
        [PreserveSig] int SetShareMode([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr a);
        [PreserveSig] int GetPropertyValue([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr key, IntPtr val);
        [PreserveSig] int SetPropertyValue([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr key, IntPtr val);
        [PreserveSig] int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string id, int role);
        [PreserveSig] int SetEndpointVisibility([MarshalAs(UnmanagedType.LPWStr)] string id, int visible);
    }
    [ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")]
    class CPolicyConfigClient { }
    public static class Policy {
        public static int SetDefault(string id) {
            IPolicyConfig cfg = (IPolicyConfig)new CPolicyConfigClient();
            int hr = 0;
            for (int role = 0; role < 3; role++) {
                int r = cfg.SetDefaultEndpoint(id, role);
                if (r != 0) hr = r;
            }
            return hr;
        }
    }
}
'@

function Find-AudioEndpoint {
    # Endpoints de saída: SWD\MMDEVAPI\{0.0.0.00000000}.{guid}  ({0.0.0 = render, {0.0.1 = captura)
    $eps = @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue | Where-Object {
        $_.Status -eq 'OK' -and $_.InstanceId -like 'SWD\MMDEVAPI\{0.0.0.*' -and $_.FriendlyName -like "*$alias*"
    })
    if ($eps.Count -eq 0 -and $alias -ne $Device -and -not $isMac) {
        $eps = @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue | Where-Object {
            $_.Status -eq 'OK' -and $_.InstanceId -like 'SWD\MMDEVAPI\{0.0.0.*' -and $_.FriendlyName -like "*$Device*"
        })
    }
    # Prefere a saída estéreo (A2DP) ao "Headset ... Hands-Free" (HFP, qualidade de chamada)
    return ($eps | Sort-Object { if ($_.FriendlyName -match 'Hands-Free|Headset') { 1 } else { 0 } } | Select-Object -First 1)
}

function Wait-AudioEndpoint {
    for ($i = 0; $i -lt 10; $i++) {
        $ep = Find-AudioEndpoint
        if ($ep) { return $ep }
        Start-Sleep -Seconds 1
    }
    return $null
}

# ---------------------------------------------------------------- reconectar

function Reconnect-Device {
    # Só os serviços de áudio (A2DP 110B/110D, AVRCP 110C/110E, HFP 111E) e o nó principal;
    # o rádio Bluetooth em si não é tocado.
    # Os serviços ficam em classes diferentes (A2DP em MEDIA, HFP em System): busca pelo MAC.
    $targets = @()
    if ($macs.Count -gt 0) {
        $targets = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object {
            $id = $_.InstanceId.ToUpper()
            $id.StartsWith('BTHENUM\{') -and (@($macs | Where-Object { $id.Contains($_) }).Count -gt 0)
        })
    }
    if ($targets.Count -eq 0) { $targets = @(Get-BtNodes) }
    foreach ($t in $targets) {
        if ($DryRun) { Write-Host "    [dry-run] Disable-PnpDevice $($t.InstanceId)"; continue }
        try { Disable-PnpDevice -InstanceId $t.InstanceId -Confirm:$false -ErrorAction Stop } catch { Write-Host "    ! não desligou $($t.FriendlyName): $($_.Exception.Message)" -ForegroundColor Yellow }
    }
    if (-not $DryRun) { Start-Sleep -Seconds 2 }
    foreach ($t in $targets) {
        if ($DryRun) { Write-Host "    [dry-run] Enable-PnpDevice $($t.InstanceId)"; continue }
        try { Enable-PnpDevice -InstanceId $t.InstanceId -Confirm:$false -ErrorAction Stop } catch { Write-Host "    ! não ligou $($t.FriendlyName): $($_.Exception.Message)" -ForegroundColor Yellow }
    }
}

Write-Host ''
Write-Host 'Desligando e religando o aparelho para renegociar o perfil de áudio...'
Reconnect-Device

if ($DryRun) {
    $ep = Find-AudioEndpoint
    if ($ep) { Write-Host "    [dry-run] definir '$($ep.FriendlyName)' como saída padrão" }
    else { Write-Host '    [dry-run] endpoint de áudio ainda não presente; o script reiniciaria o Audiosrv e tentaria de novo' }
    exit 0
}

$ep = Wait-AudioEndpoint
if (-not $ep) {
    Write-Host ''
    Write-Host 'A saída de áudio da JBL não apareceu. Reiniciando o serviço de áudio e reconectando uma vez...'
    try { Restart-Service -Name Audiosrv -Force -ErrorAction Stop } catch { Stop-WithError "Não foi possível reiniciar o Audiosrv: $($_.Exception.Message)" }
    Start-Sleep -Seconds 2
    Reconnect-Device
    $ep = Wait-AudioEndpoint
    if (-not $ep) {
        Write-Host ''
        Write-Host 'Endpoints de áudio depois da nova tentativa:' -ForegroundColor Yellow
        Get-PnpDevice -Class AudioEndpoint -PresentOnly | Format-Table -AutoSize Status, FriendlyName | Out-String -Width 200 | Write-Host
        Stop-WithError 'A JBL conectou, mas o Windows não criou a saída de áudio dela.'
    }
}

$endpointId = $ep.InstanceId.Substring($ep.InstanceId.LastIndexOf('\') + 1)
if (-not ('WinSetupAudio.Policy' -as [type])) { Add-Type -TypeDefinition $policySrc -Language CSharp }
$hr = [WinSetupAudio.Policy]::SetDefault($endpointId)
if ($hr -ne 0) { Stop-WithError ("SetDefaultEndpoint falhou (0x{0:X8})." -f $hr) }
Write-Host ''
Write-Host "Saída de áudio '$($ep.FriendlyName)' agora é a padrão." -ForegroundColor Green
Get-PnpDevice -Class AudioEndpoint -PresentOnly | Where-Object { $_.InstanceId -like 'SWD\MMDEVAPI\{0.0.0.*' } | Format-Table -AutoSize Status, FriendlyName | Out-String -Width 200 | Write-Host
exit 0
