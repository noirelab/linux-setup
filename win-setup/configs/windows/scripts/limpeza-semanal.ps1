# limpeza-semanal.ps1 - equivalente ao paccache.timer semanal do Arch.
# Tarefa agendada "win-setup limpeza semanal" (criada pelo setup.ps1, seção otimizacoes).
# O Sensor de Armazenamento (também semanal) cuida da Lixeira e dos temporários do sistema;
# aqui só o que é do usuário e não precisa de admin.
param([int]$Days = 7, [switch]$DryRun)

$ErrorActionPreference = 'SilentlyContinue'
$limit = (Get-Date).AddDays(-$Days)
$logDir = Join-Path $env:LOCALAPPDATA 'win-setup'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'limpeza-semanal.log'

$targets = @(
    $env:TEMP,
    (Join-Path $env:LOCALAPPDATA 'CrashDumps'),
    (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\INetCache'),
    (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Cache')
)

$freed = 0
foreach ($t in $targets) {
    if (-not $t -or -not (Test-Path -LiteralPath $t)) { continue }
    Get-ChildItem -LiteralPath $t -Recurse -File -Force | Where-Object { $_.LastWriteTime -lt $limit } | ForEach-Object {
        $len = $_.Length
        if ($DryRun) { Write-Output "remover $($_.FullName)"; $freed += $len }
        else {
            Remove-Item -LiteralPath $_.FullName -Force
            if (-not (Test-Path -LiteralPath $_.FullName)) { $freed += $len }
        }
    }
    if (-not $DryRun) {
        # pastas vazias que sobraram
        Get-ChildItem -LiteralPath $t -Recurse -Directory -Force | Sort-Object { $_.FullName.Length } -Descending | ForEach-Object {
            if (-not (Get-ChildItem -LiteralPath $_.FullName -Force | Select-Object -First 1)) { Remove-Item -LiteralPath $_.FullName -Force }
        }
    }
}

$line = '{0} liberados {1:N1} MB (arquivos com mais de {2} dias)' -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), ($freed / 1MB), $Days
Add-Content -LiteralPath $log -Value $line -Encoding UTF8
Write-Output $line
