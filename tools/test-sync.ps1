#requires -Version 7.5
param([switch]$HoldSoak,[string]$Engine)
$ErrorActionPreference='Stop'
$tcp=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
$tcp.Start()
$port=$tcp.LocalEndpoint.Port
$tcp.Stop()
$url="ws://127.0.0.1:$port/sync"
$peers=[Collections.Generic.List[object]]::new()
function Connect-Peer {
    $p=[Net.WebSockets.ClientWebSocket]::new()
    $peers.Add($p)
    $ct=[Threading.CancellationTokenSource]::new(4000)
    try { $p.ConnectAsync($url,$ct.Token).GetAwaiter().GetResult() | Out-Null }
    finally { $ct.Dispose() }
    return $p
}
function Send-Test($Peer,[string]$Text,[switch]$More) {
    $ct=[Threading.CancellationTokenSource]::new(3000)
    try {
        $data=[ArraySegment[byte]]::new([Text.Encoding]::UTF8.GetBytes($Text))
        $Peer.SendAsync($data,[Net.WebSockets.WebSocketMessageType]::Text,!$More,$ct.Token).GetAwaiter().GetResult() | Out-Null
    } finally { $ct.Dispose() }
}
function Expect-Test($Peer,[string]$Expected) {
    $ct=[Threading.CancellationTokenSource]::new(3000)
    try {
        $data=[ArraySegment[byte]]::new([byte[]]::new(4096))
        $msg=$Peer.ReceiveAsync($data,$ct.Token).GetAwaiter().GetResult()
        $got=[Text.Encoding]::UTF8.GetString($data.Array,0,$msg.Count)
        if (!$msg.EndOfMessage -or !$got.Equals($Expected)) { throw "Expected $Expected, received $got" }
    } finally { $ct.Dispose() }
}
function Join-Test($Peer,$Room,$Seat,$Mode,[string]$ErrorCode='') {
    $argsJson='"room":"'+$Room+'","seat":"'+$Seat+'","mode":"'+$Mode+'"}'
    Send-Test $Peer ('{"op":"join",'+$argsJson)
    if ($ErrorCode) { Expect-Test $Peer ('{"op":"error","reason":"'+$ErrorCode+'"}') }
    else { Expect-Test $Peer ('{"op":"joined",'+$argsJson) }
}
function Confirm-Hold($First,$Second,[int]$Tick) {
    $message='{"op":"hold","tick":'+$Tick+'}'
    Send-Test $First $message
    Expect-Test $First $message
    Expect-Test $Second $message
}
function Test-HoldLifetime {
    # Exercise the production 120 s idle threshold, not an accelerated
    # replacement clock. Both playing rooms stay at tick 1, P2 already voted.
    $orphan=Connect-Peer
    $invalid=Connect-Peer
    $observer=Connect-Peer
    Join-Test $orphan orphan p1 frame
    Join-Test $invalid invalid p1 state
    Join-Test $observer invalid p2 state
    foreach ($p in $invalid,$observer) { Expect-Test $p $ready }
    $watch=[Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt 125) {
        Confirm-Hold $a $b 1
        Confirm-Hold $c $d 1
        if ($watch.Elapsed.TotalSeconds -lt 115) {
            Send-Test $orphan '{"op":"hold","tick":0}'
            Expect-Test $orphan '{"op":"error","reason":"waiting"}'
            Send-Test $invalid '{"op":"hold","tick":1}'
            Expect-Test $invalid '{"op":"error","reason":"tick"}'
        }
        Start-Sleep -Seconds 5
    }
    Confirm-Hold $a $b 1
    Confirm-Hold $c $d 1
    # The same seats must now be free even though their sockets sent
    # unpaired or rejected heartbeat requests until near the deadline.
    Join-Test (Connect-Peer) orphan p1 frame
    Join-Test (Connect-Peer) invalid p1 state
    Join-Test (Connect-Peer) invalid p2 state
    "PASS hold lifetime $([int]$watch.Elapsed.TotalSeconds)s: valid pairs retained, rejected and waiting seats expired"
}
if ($Engine) {
    $start=[Diagnostics.ProcessStartInfo]::new((Join-Path (Get-Item $Engine).FullName $(if($IsWindows){'be.exe'}else{'be'})))
    $start.RedirectStandardOutput=$true
    $start.UseShellExecute=$false
    $start.ArgumentList.Add('sync-server')
    $start.ArgumentList.Add([string]$port)
    $server=[Diagnostics.Process]::Start($start)
} else {$server=Start-ThreadJob -FilePath "$PSScriptRoot/serve-sync.ps1" -ArgumentList $port}
try {
    if($Engine){
        $line=$server.StandardOutput.ReadLineAsync()
        if(!$line.Wait(10000) -or $line.Result -cne "READY $url"){throw 'Native server failed to start'}
    }else{
    $timer=[Diagnostics.Stopwatch]::StartNew()
    while ($timer.ElapsedMilliseconds -lt 10000 -and $server.State -notin 'Failed','Completed') {
        if ((Receive-Job $server) -eq "READY $url") { break }
        Start-Sleep -Milliseconds 30
    }
    if ($server.State -ne 'Running') { throw 'Server not running' }
    }
    $a=Connect-Peer
    $b=Connect-Peer
    $c=Connect-Peer
    $d=Connect-Peer
    $ready='{"op":"ready","tick":0}'
    Send-Test $a '{"op":"hold","tick":0}'
    Expect-Test $a '{"op":"error","reason":"join"}'
    Join-Test $a demo p1 frame
    Send-Test $a '{"op":"hold","tick":0}'
    Expect-Test $a '{"op":"error","reason":"waiting"}'
    Join-Test $b demo p1 frame occupied
    Join-Test $b demo p2 state mode
    Join-Test $b demo p2 frame
    Expect-Test $a $ready
    Expect-Test $b $ready
    Join-Test $c other p1 state
    Join-Test $d other p2 state
    Expect-Test $c $ready
    Expect-Test $d $ready
    foreach ($p in $b,$d) {
        Send-Test $p '{"op":"hold","tick":0}'
        Expect-Test $p '{"op":"error","reason":"authority"}'
    }
    foreach ($p in $a,$c) {
        foreach ($bad in '{"op":"hold","tick":0,"tick":0}','{"op":"hold","tick":0,"buttons":1}',
                         '{"op":"hold"}','{"op":"hold","tick":"0"}','{"op":"hold","tick":0.5}',
                         '{"op":"hold","tick":2147483648}') {
            Send-Test $p $bad
            Expect-Test $p '{"op":"error","reason":"packet"}'
        }
        Send-Test $p '{"op":"hold","tick":1}'
        Expect-Test $p '{"op":"error","reason":"tick"}'
        Send-Test $p '{"op":"ho\u0000ld","tick":0}'
        Expect-Test $p '{"op":"error","reason":"tick"}'
    }
    Confirm-Hold $a $b 0
    Confirm-Hold $c $d 0
    Send-Test $a '{"op":"input","tick":1,"buttons":7}'
    Send-Test $a '{"op":"hold","tick":0}'
    Expect-Test $a '{"op":"error","reason":"pending"}'
    Send-Test $a '{"op":"input","tick":1,"buttons":9}'
    Expect-Test $a '{"op":"error","reason":"duplicate"}'
    Send-Test $a '{"op":"input","tick":2,"buttons":7}'
    Expect-Test $a '{"op":"error","reason":"tick"}'
    $state='{"op":"state","tick":1,"state":[5,-7,11]}'
    Send-Test $d $state
    Expect-Test $d '{"op":"error","reason":"authority"}'
    Send-Test $c $state
    Expect-Test $c $state
    Expect-Test $d $state
    Send-Test $b '{"op":"input","tick":1,' -More
    Send-Test $b '"buttons":0}'
    foreach ($p in $a,$b) { Expect-Test $p '{"op":"frame","tick":1,"p1":7,"p2":0}' }
    Send-Test $b '{"op":"input","tick":1,"buttons":8}'
    Expect-Test $b '{"op":"error","reason":"tick"}'
    Send-Test $b '{"op":"input","tick":2,"tick":2,"buttons":8}'
    Expect-Test $b '{"op":"error","reason":"packet"}'
    Send-Test $b '{"op":"input","tick":2,"buttons":8}'
    Send-Test $b '{"op":"input","tick":2,"buttons":8}'
    Expect-Test $b '{"op":"error","reason":"duplicate"}'
    foreach ($p in $a,$c) {
        Send-Test $p '{"op":"hold","tick":0}'
        Expect-Test $p '{"op":"error","reason":"tick"}'
    }
    Confirm-Hold $a $b 1
    Confirm-Hold $c $d 1
    if ($HoldSoak) { Test-HoldLifetime }
    Confirm-Hold $a $b 1
    Confirm-Hold $c $d 1
    Send-Test $b '{"op":"input","tick":2,"buttons":99}'
    Expect-Test $b '{"op":"error","reason":"duplicate"}'
    Send-Test $a '{"op":"input","tick":2,"buttons":13}'
    foreach ($p in $a,$b) { Expect-Test $p '{"op":"frame","tick":2,"p1":13,"p2":8}' }
    Send-Test $c '{"op":"state","tick":2,"state":[-2,6]}'
    foreach ($p in $c,$d) { Expect-Test $p '{"op":"state","tick":2,"state":[-2,6]}' }
    Send-Test $b '{"op":"input","tick":3,"buttons":55}'
    Send-Test $b '{"op":"input","tick":3,"buttons":77}'
    Expect-Test $b '{"op":"error","reason":"duplicate"}'
    Confirm-Hold $a $b 2
    Confirm-Hold $c $d 2
    $a.Abort()
    Expect-Test $b '{"op":"reset","left":"p1"}'
    $a=Connect-Peer
    Join-Test $a demo p1 frame
    Expect-Test $a $ready
    Expect-Test $b $ready
    Send-Test $a '{"op":"input","tick":1,"buttons":2}'
    Send-Test $b '{"op":"input","tick":1,"buttons":4}'
    foreach ($p in $a,$b) { Expect-Test $p '{"op":"frame","tick":1,"p1":2,"p2":4}' }
    $ct=[Threading.CancellationTokenSource]::new(3000)
    try {
        $c.CloseAsync([Net.WebSockets.WebSocketCloseStatus]::NormalClosure,'',$ct.Token).GetAwaiter().GetResult() | Out-Null
    } finally { $ct.Dispose() }
    Expect-Test $d '{"op":"reset","left":"p1"}'
} finally {
    foreach ($p in $peers) { $p.Dispose() }
    if($Engine){
        if(!$server.HasExited){$server.Kill($true)}
        $server.WaitForExit()
        $server.Dispose()
    }else{
        Stop-Job $server
        try { Receive-Job $server } finally { Remove-Job $server -Force }
    }
}
# A completed stop must release the HTTP prefix (HTTP.sys may keep a global socket).
$check=[Net.HttpListener]::new()
$check.Prefixes.Add("http://127.0.0.1:$port/")
try { $check.Start() } finally { $check.Close() }
"PASS $url two rooms, frame/state, hold/step, queued P2, malformed, authority, reconnect, shutdown"
