#requires -Version 7.5
# Private, opt-in protocol exerciser. No project code or writable endpoints.
param([ValidateRange(1024,65535)][int]$Port=17841)
$ErrorActionPreference='Stop'
$listener=[Net.HttpListener]::new()
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$clients=[Collections.Generic.List[object]]::new()
$rooms=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$utf8=[Text.UTF8Encoding]::new($false,$true)
$none=[Threading.CancellationToken]::None
$clock=[Diagnostics.Stopwatch]::StartNew()

function Send-Packet($Peer,$Payload) {
    if ($Peer.Dead) { return }
    $cancel=[Threading.CancellationTokenSource]::new(1000)
    try {
        $bytes=$utf8.GetBytes((ConvertTo-Json -InputObject $Payload -Compress -Depth 4))
        $task=$Peer.Socket.SendAsync([ArraySegment[byte]]::new($bytes),[Net.WebSockets.WebSocketMessageType]::Text,$true,$cancel.Token)
        $task.GetAwaiter().GetResult() | Out-Null
    } catch { $Peer.Dead=$true }
    finally { $cancel.Dispose() }
}
function Send-Both($Room,$Packet) {
    Send-Packet $Room.p1 $Packet
    Send-Packet $Room.p2 $Packet
}
function Reject($Peer,[string]$Reason) {
    Send-Packet $Peer ([ordered]@{op='error';reason=$Reason})
}
function Drop-Peer($Peer) {
    $Peer.Socket.Dispose()
    [void]$clients.Remove($Peer)
    if (!$Peer.Name) { return }
    $r=$rooms[$Peer.Name]
    $r[$Peer.Seat]=$null
    $r.Tick=0
    $r.Inputs.Clear()
    if (!$r.p1 -and !$r.p2) { [void]$rooms.Remove($Peer.Name); return }
    $other=if ($r.p1) { $r.p1 } else { $r.p2 }
    Send-Packet $other ([ordered]@{op='reset';left=$Peer.Seat})
}
function Assert-Fields($Object,[string[]]$Names) {
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($field in $Object.EnumerateObject()) {
        if (!$seen.Add($field.Name) -or $field.Name -cnotin $Names) { throw 'Unexpected field' }
    }
    if ($seen.Count -ne $Names.Length) { throw 'Missing field' }
}
function Handle-Packet($Peer,$Object) {
    $op=$Object.GetProperty('op').GetString()
    # Protocol identifiers are ordinal: PowerShell's -ceq ignores embedded NULs.
    if ('join'.Equals($op)) {
        Assert-Fields $Object @('op','room','seat','mode')
        if ($Peer.Name) { Reject $Peer 'joined'; return }
        $name=$Object.GetProperty('room').GetString()
        $seat=$Object.GetProperty('seat').GetString()
        $mode=$Object.GetProperty('mode').GetString()
        if (!$name -or $name -cnotmatch '\A[a-zA-Z0-9_-]{1,32}\z' -or
            $seat -cnotmatch '\Ap[12]\z' -or $mode -cnotmatch '\A(frame|state)\z') { Reject $Peer 'join'; return }
        if (!$rooms.ContainsKey($name)) {
            $rooms.Add($name,@{Mode=$mode;p1=$null;p2=$null;Tick=0;Inputs=@{}})
        }
        $r=$rooms[$name]
        if ($r.Mode -cne $mode) { Reject $Peer 'mode'; return }
        if ($r[$seat]) { Reject $Peer 'occupied'; return }
        $Peer.Name=$name
        $Peer.Seat=$seat
        $r[$seat]=$Peer
        $Peer.Time=$clock.ElapsedMilliseconds
        Send-Packet $Peer ([ordered]@{op='joined';room=$name;seat=$seat;mode=$mode})
        if ($r.p1 -and $r.p2) { Send-Both $r ([ordered]@{op='ready';tick=0}) }
        return
    }
    if (!$Peer.Name) { Reject $Peer 'join'; return }
    $r=$rooms[$Peer.Name]
    if (!$r.p1 -or !$r.p2) { Reject $Peer 'waiting'; return }
    $tick=$Object.GetProperty('tick').GetInt32()
    if ('hold'.Equals($op)) {
        Assert-Fields $Object @('op','tick')
        if ($Peer.Seat -cne 'p1') { Reject $Peer 'authority'; return }
        if ($tick -ne $r.Tick) { Reject $Peer 'tick'; return }
        # Only P1 can gate the next frame. A P1 vote already in flight
        # can complete on P2's arrival; never acknowledge a pause then.
        if ($r.Inputs.ContainsKey('p1')) { Reject $Peer 'pending'; return }
        Send-Both $r ([ordered]@{op='hold';tick=$tick})
        if (!$r.p1.Dead -and !$r.p2.Dead) {
            $r.p1.Time=$r.p2.Time=$clock.ElapsedMilliseconds
        }
        # A queued P2 vote remains bound to the next tick, even on refresh.
        return
    }
    if ($tick -ne ($r.Tick+1)) { Reject $Peer 'tick'; return }
    if ('input'.Equals($op) -and $r.Mode -ceq 'frame') {
        Assert-Fields $Object @('op','tick','buttons')
        $buttons=$Object.GetProperty('buttons').GetInt32()
        if ($buttons -lt 0 -or $buttons -gt 65535) { Reject $Peer 'buttons'; return }
        if ($r.Inputs.ContainsKey($Peer.Seat)) { Reject $Peer 'duplicate'; return }
        $r.Inputs[$Peer.Seat]=$buttons
        $Peer.Time=$clock.ElapsedMilliseconds
        if ($r.Inputs.Count -ne 2) { return }
        $packet=[ordered]@{op='frame';tick=$tick;p1=$r.Inputs.p1;p2=$r.Inputs.p2}
        $r.Inputs.Clear()
    } elseif ('state'.Equals($op) -and $r.Mode -ceq 'state') {
        Assert-Fields $Object @('op','tick','state')
        if ($Peer.Seat -cne 'p1') { Reject $Peer 'authority'; return }
        $values=$Object.GetProperty('state')
        if ($values.GetArrayLength() -notin 1..128) { Reject $Peer 'state'; return }
        $state=[int[]]@(foreach ($v in $values.EnumerateArray()) { $v.GetInt32() })
        $Peer.Time=$clock.ElapsedMilliseconds
        $packet=[ordered]@{op='state';tick=$tick;state=$state}
    } else { Reject $Peer 'mode'; return }
    $r.Tick=$tick
    Send-Both $r $packet
    # A passive observer sends nothing after joining a snapshot room.
    # Outside a confirmed hold only a delivered snapshot renews a passive seat.
    if ($r.Mode -ceq 'state' -and !$r.p2.Dead) { $r.p2.Time=$clock.ElapsedMilliseconds }
}
function Read-Packet($Peer) {
    $msg=$Peer.Read.GetAwaiter().GetResult()
    if ($msg.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close) {
        $Peer.Dead=$true
        $ct=[Threading.CancellationTokenSource]::new(1000)
        try {
            $close=$Peer.Socket.CloseOutputAsync([Net.WebSockets.WebSocketCloseStatus]::NormalClosure,'',$ct.Token)
            $close.GetAwaiter().GetResult() | Out-Null
        } finally { $ct.Dispose() }
        return
    }
    if ($msg.MessageType -ne [Net.WebSockets.WebSocketMessageType]::Text) { $Peer.Dead=$true; return }
    $Peer.Count+=$msg.Count
    if (!$msg.EndOfMessage) {
        if ($Peer.Count -ge $Peer.Bytes.Length) { $Peer.Dead=$true }
        return
    }
    $doc=$null
    try {
        $opts=[Text.Json.JsonDocumentOptions]@{MaxDepth=3}
        $doc=[Text.Json.JsonDocument]::Parse($utf8.GetString($Peer.Bytes,0,$Peer.Count),$opts)
        Handle-Packet $Peer $doc.RootElement
    } catch { Reject $Peer 'packet' }
    finally {
        if ($doc) { $doc.Dispose() }
        $Peer.Count=0
    }
}
function Receive-Next($Peer) {
    $data=[ArraySegment[byte]]::new($Peer.Bytes,$Peer.Count,$Peer.Bytes.Length-$Peer.Count)
    $Peer.Read=$Peer.Socket.ReceiveAsync($data,$none)
}
function Accept-Peer($Context) {
    $req=$Context.Request
    if (!$req.IsWebSocketRequest -or $req.HttpMethod -cne 'GET' -or $req.RawUrl -cne '/sync' -or
        $req.RemoteEndPoint.Address.ToString() -ne '127.0.0.1' -or
        $req.Headers['Host'] -cne "127.0.0.1:$Port" -or $null -ne $req.Headers['Origin']) {
        $Context.Response.StatusCode=403
        $Context.Response.Close()
        return
    }
    if ($clients.Count -ge 32) { $Context.Response.StatusCode=503; $Context.Response.Close(); return }
    $socket=$Context.AcceptWebSocketAsync([NullString]::Value).GetAwaiter().GetResult().WebSocket
    $peer=@{Socket=$socket;Bytes=[byte[]]::new(4096);Count=0;Dead=$false;Name='';Seat='';Time=$clock.ElapsedMilliseconds}
    $clients.Add($peer)
    Receive-Next $peer
}
try {
    $listener.Start()
    "READY ws://127.0.0.1:$Port/sync"
    $accept=$listener.GetContextAsync()
    while ($listener.IsListening) {
        $busy=$false
        if ($accept.IsCompleted) {
            $ctx=$accept.GetAwaiter().GetResult()
            $accept=$listener.GetContextAsync()
            try { Accept-Peer $ctx } catch { Write-Verbose $_.Exception.Message; $ctx.Response.Abort() }
            $busy=$true
        }
        foreach ($peer in $clients.ToArray()) {
            try {
                if ($peer.Read.IsCompleted) {
                    Read-Packet $peer
                    if (!$peer.Dead) { Receive-Next $peer }
                    $busy=$true
                }
                if ($clock.ElapsedMilliseconds-$peer.Time -gt 120000) { $peer.Dead=$true }
            } catch { $peer.Dead=$true }
            if ($peer.Dead) { Drop-Peer $peer }
        }
        if (!$busy) {
            $wait=[Collections.Generic.List[Threading.Tasks.Task]]::new()
            $wait.Add($accept)
            foreach ($peer in $clients) { $wait.Add($peer.Read) }
            [void][Threading.Tasks.Task]::WaitAny($wait.ToArray(),100)
        }
    }
} finally {
    $listener.Close()
    foreach ($peer in $clients) { $peer.Socket.Dispose() }
}
