# rgb.ps1 - liga (laranja claro, brilho baixo) e desliga o RGB da placa-mãe e dos fans pelo SDK do OpenRGB.
#   -Acao alternar (padrão, usado pelo atalho) | ligar | desligar (usado no login)
param(
    [ValidateSet('alternar', 'ligar', 'desligar')][string]$Acao = 'alternar',
    [byte[]]$Cor = @(45, 13, 0)
)
$ErrorActionPreference = 'Stop'

$exe = Join-Path $env:ProgramFiles 'OpenRGB\OpenRGB.exe'
$porta = 6799
$ledsPorSaida = 120   # as saídas ARGB não informam quantos LEDs têm; sobrar não atrapalha
$estado = Join-Path $env:LOCALAPPDATA 'win-setup\rgb-estado.txt'

function Send-Packet([uint32]$Device, [uint32]$Id, [byte[]]$Data = @()) {
    $ms = New-Object IO.MemoryStream
    $w = New-Object IO.BinaryWriter($ms)
    $w.Write([Text.Encoding]::ASCII.GetBytes('ORGB'))
    $w.Write($Device); $w.Write($Id); $w.Write([uint32]$Data.Length); $w.Write($Data)
    $bytes = $ms.ToArray()
    $script:stream.Write($bytes, 0, $bytes.Length)
}

function Read-Bytes([int]$Count) {
    $buf = New-Object byte[] $Count
    $done = 0
    while ($done -lt $Count) {
        $n = $script:stream.Read($buf, $done, $Count - $done)
        if ($n -eq 0) { throw 'o servidor do OpenRGB fechou a conexão' }
        $done += $n
    }
    return , $buf
}

function Read-Reply([uint32]$Id) {
    while ($true) {
        $head = Read-Bytes 16
        $data = Read-Bytes ([BitConverter]::ToUInt32($head, 12))
        if ([BitConverter]::ToUInt32($head, 8) -eq $Id) { return , $data }
    }
}

function Skip-Bytes($Reader, [int]$Count) { [void]$Reader.ReadBytes($Count) }
function Skip-Text($Reader) { Skip-Bytes $Reader $Reader.ReadUInt16() }

# Protocolo 0 do SDK: só o necessário para saber o tipo e as zonas de cada dispositivo
function Get-Device([uint32]$Index) {
    Send-Packet $Index 1
    $r = New-Object IO.BinaryReader((New-Object IO.MemoryStream(, (Read-Reply 1))))
    Skip-Bytes $r 4
    $type = $r.ReadInt32()
    foreach ($i in 1..5) { Skip-Text $r }            # nome, descrição, versão, serial, local
    $modes = $r.ReadUInt16()
    Skip-Bytes $r 4                                   # modo ativo
    for ($m = 0; $m -lt $modes; $m++) {
        Skip-Text $r
        Skip-Bytes $r 36
        Skip-Bytes $r (4 * $r.ReadUInt16())
    }
    $zones = @()
    $count = $r.ReadUInt16()
    for ($z = 0; $z -lt $count; $z++) {
        Skip-Text $r
        Skip-Bytes $r 4
        $min = $r.ReadUInt32(); $max = $r.ReadUInt32(); $leds = $r.ReadUInt32()
        Skip-Bytes $r $r.ReadUInt16()                 # matriz
        $zones += New-Object psobject -Property @{ Min = $min; Max = $max; Leds = $leds }
    }
    return New-Object psobject -Property @{ Type = $type; Zones = $zones }
}

$mutex = New-Object Threading.Mutex($false, 'win-setup-rgb')
if (-not $mutex.WaitOne(0)) { exit 0 }   # duplo clique: já tem uma troca em andamento

$server = $null
$client = $null
try {
    if ($Acao -eq 'alternar') {
        $atual = ''
        if (Test-Path -LiteralPath $estado) { $atual = (Get-Content -LiteralPath $estado -Raw).Trim() }
        if ($atual -eq 'ligado') { $Acao = 'desligar' } else { $Acao = 'ligar' }
    }
    $rgb = [byte[]]@(0, 0, 0, 0)
    if ($Acao -eq 'ligar') { $rgb = [byte[]]@($Cor[0], $Cor[1], $Cor[2], 0) }

    $server = Start-Process -FilePath $exe -ArgumentList '--server', '--server-host', '127.0.0.1', '--server-port', $porta, '--noautoconnect' -WindowStyle Hidden -PassThru

    $limite = (Get-Date).AddSeconds(30)
    while (-not $client) {
        try { $client = New-Object Net.Sockets.TcpClient('127.0.0.1', $porta) }
        catch {
            if ((Get-Date) -gt $limite) { throw 'o servidor do OpenRGB não subiu' }
            Start-Sleep -Milliseconds 500
        }
    }
    $client.ReceiveTimeout = 10000
    $script:stream = $client.GetStream()

    $total = 0
    while ($total -eq 0) {
        Send-Packet 0 0
        $total = [BitConverter]::ToUInt32((Read-Reply 0), 0)
        if ($total -eq 0) {
            if ((Get-Date) -gt $limite) { throw 'o OpenRGB não encontrou nenhum dispositivo' }
            Start-Sleep -Milliseconds 500
        }
    }
    Start-Sleep -Seconds 3   # o SDK não avisa o fim da detecção no protocolo 0

    $tratados = 0
    for ($d = 0; $d -lt $total; $d++) {
        $dev = Get-Device $d
        if ($dev.Type -ne 0) { continue }             # só a placa-mãe (e os fans nas saídas dela)
        $tratados++
        for ($z = 0; $z -lt $dev.Zones.Count; $z++) {
            $zone = $dev.Zones[$z]
            if ($zone.Max -gt $zone.Min) {
                $size = [Math]::Min([int]$zone.Max, $ledsPorSaida)
                Send-Packet $d 1000 ([byte[]]([BitConverter]::GetBytes([int]$z) + [BitConverter]::GetBytes([int]$size)))
            }
        }
        Start-Sleep -Seconds 1
        Send-Packet $d 1100                           # modo Direct
        $leds = 0
        foreach ($zone in (Get-Device $d).Zones) { $leds += $zone.Leds }
        $body = New-Object Collections.Generic.List[byte]
        $body.AddRange([BitConverter]::GetBytes([uint32](6 + 4 * $leds)))
        $body.AddRange([BitConverter]::GetBytes([uint16]$leds))
        for ($i = 0; $i -lt $leds; $i++) { $body.AddRange($rgb) }
        Send-Packet $d 1050 $body.ToArray()
        Start-Sleep -Seconds 1
    }

    if ($tratados -eq 0) { throw 'o OpenRGB não encontrou a placa-mãe' }

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $estado) | Out-Null
    Set-Content -LiteralPath $estado -Value $(if ($Acao -eq 'ligar') { 'ligado' } else { 'desligado' })
}
finally {
    if ($client) { $client.Close() }
    if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
    $mutex.ReleaseMutex()
}
