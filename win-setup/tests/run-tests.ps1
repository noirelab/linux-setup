<#
.SYNOPSIS
    Roda os testes do win-setup (Pester 3.4+, o que vem com o Windows PowerShell 5.1).
.DESCRIPTION
    Nada é instalado nem alterado no sistema: os testes usam homes falsos e cópias do repo em
    -WorkDir. Não rode como administrador (a ideia é provar que o setup não precisa).
.PARAMETER WorkDir
    Pasta de trabalho dos testes (padrão %TEMP%\win-setup-tests). Apagada no fim com -Clean.
.PARAMETER Name
    Só os arquivos de teste com este nome (ex.: Static, Setup, SaveProfile, Profile, Misc).
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\run-tests.ps1
.EXAMPLE
    .\tests\run-tests.ps1 -Name Static,Profile
#>
param(
    [string]$WorkDir = (Join-Path $env:TEMP 'win-setup-tests'),
    [string[]]$Name,
    [switch]$Clean
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $WorkDir)) { New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null }
$env:WS_TEST_WORKDIR = (Resolve-Path -LiteralPath $WorkDir).Path

$pester = Get-Module -ListAvailable Pester | Sort-Object Version -Descending | Select-Object -First 1
if (-not $pester) { Write-Host 'Pester não encontrado.' -ForegroundColor Red; exit 2 }
Import-Module $pester.Path -Force

$files = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.Tests.ps1' | Sort-Object Name)
if ($Name) {
    # com powershell -File, "-Name a,b" chega como uma string só
    $Name = @($Name | ForEach-Object { $_ -split '[,; ]' } | Where-Object { $_ })
    $files = @($files | Where-Object { $n = $_.BaseName -replace '\.Tests$', ''; $Name -contains $n })
}
if ($files.Count -eq 0) { Write-Host 'Nenhum arquivo de teste selecionado.' -ForegroundColor Red; exit 2 }
Write-Host "Pester $($pester.Version) | WorkDir: $env:WS_TEST_WORKDIR | $($files.Count) arquivo(s)"

if ($pester.Version.Major -ge 5) {
    $r = Invoke-Pester -Path @($files.FullName) -PassThru -Output Detailed
    $failed = $r.FailedCount
} else {
    $r = Invoke-Pester -Script @($files.FullName) -PassThru
    $failed = $r.FailedCount
}

if ($Clean) { Remove-Item -LiteralPath $env:WS_TEST_WORKDIR -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host ("Passaram: {0} | Falharam: {1} | Pulados/inconclusivos: {2}" -f $r.PassedCount, $r.FailedCount, ($r.SkippedCount + $r.PendingCount + $(if ($r.PSObject.Properties['InconclusiveCount']) { $r.InconclusiveCount } else { 0 })))
exit $failed
