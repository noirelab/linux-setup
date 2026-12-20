# claude-notify.ps1 - porta do ~/.local/bin/claude-notify e do agy-notify-stop para o Windows.
# Hooks Stop e Notification(permission_prompt) do Claude Code, e Stop do Antigravity (-Agent agy):
# mostra um toast do Windows na hora (a notificação nativa só aparece depois de ~60 s ocioso).
# Roda no Windows PowerShell 5.1 (as classes WinRT de toast não carregam no pwsh 7).
param([ValidateSet('claude', 'agy')][string]$Agent = 'claude')

$ErrorActionPreference = 'SilentlyContinue'
$raw = ''
try { $raw = [Console]::In.ReadToEnd() } catch { }
$data = $null
try { $data = $raw | ConvertFrom-Json } catch { }

function Get-Field($obj, [string]$name) {
    if ($null -eq $obj) { return '' }
    $p = $obj.PSObject.Properties[$name]
    if ($p) { return [string]$p.Value }
    return ''
}

$dir = Get-Field $data 'cwd'
$leaf = ''
if ($dir) { $leaf = Split-Path -Leaf $dir }

$title = 'Claude Code'
$msg = ''
if ($Agent -eq 'agy') {
    $title = 'Antigravity (agy)'
    $reason = Get-Field $data 'terminationReason'
    if ($reason -eq 'USER_CANCELED') { Write-Output '{}'; exit 0 }
    if ($reason -eq 'ERROR') { $msg = "Parou com erro em $leaf" } else { $msg = "Resposta pronta em $leaf" }
} else {
    $ev = Get-Field $data 'hook_event_name'
    if ($ev -eq 'Stop') { $msg = "Resposta pronta em $leaf" }
    else {
        $msg = Get-Field $data 'message'
        if (-not $msg) { $msg = 'Aguardando sua aprovação' }
    }
}

try {
    $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $null = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
    $esc = { param($s) [System.Security.SecurityElement]::Escape([string]$s) }
    $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
    $xml.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$(& $esc $title)</text><text>$(& $esc $msg)</text></binding></visual></toast>")
    $toast = New-Object Windows.UI.Notifications.ToastNotification $xml
    $appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show($toast)
} catch { }

# O hook Stop do agy espera um objeto JSON (deixa parar).
if ($Agent -eq 'agy') { Write-Output '{}' }
exit 0
