#requires -Version 7.5
# Local adversarial relay for a trusted, already-built 3D gameplay project.
# A fresh loopback listener and an empty account root per case, no installation.
param([Parameter(Mandatory)][string]$Project,
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='d3d12')
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or [IntPtr]::Size -ne 8) { throw 'Requires Windows x64' }
$project=(Get-Item -LiteralPath $Project).FullName
$app=& "$PSScriptRoot/check-profiles.ps1" -Project $project -GraphicsBackend $GraphicsBackend
$meta=Get-Content -Raw -LiteralPath "$project/blackengine.project.json" | ConvertFrom-Json
if ($meta.template -cne 'demo3d' -or $meta.gameplay -cne 'src/gameplay.wang') { throw 'Expected a 3D gameplay project' }
$root=(Get-Item -LiteralPath "$PSScriptRoot/../..").FullName
$run=[IO.Directory]::CreateDirectory("$root/build/sync-protocol/$([guid]::NewGuid().ToString('N'))").FullName
"Protocol evidence=$run"
$exe="$project/build/player/Game.exe"
$sha=(Get-FileHash -LiteralPath $exe).Hash

# Match test-present.ps1's hidden startup and off-screen, no-activate presentation.
$assembly=[Reflection.Emit.AssemblyBuilder]::DefineDynamicAssembly(
    [Reflection.AssemblyName]::new('Sync'+[guid]::NewGuid().ToString('N')),'RunAndCollect')
$type=$assembly.DefineDynamicModule('test').DefineType('SyncHwnd','Public,Sealed,Abstract')
function Add-WinApi([string]$Name,[type]$Result,[type[]]$Arguments) {
    $method=$type.DefinePInvokeMethod($Name,'user32.dll','Public,Static,PinvokeImpl','Standard',
        $Result,$Arguments,'Winapi','Unicode')
    $method.SetImplementationFlags($method.GetMethodImplementationFlags() -bor [Reflection.MethodImplAttributes]::PreserveSig)
}
Add-WinApi FindWindowExW ([IntPtr]) @([IntPtr],[IntPtr],[string],[IntPtr])
Add-WinApi GetWindowThreadProcessId ([int]) @([IntPtr],[int].MakeByRefType())
Add-WinApi GetWindowLongPtrW ([IntPtr]) @([IntPtr],[int])
Add-WinApi SetWindowLongPtrW ([IntPtr]) @([IntPtr],[int],[IntPtr])
Add-WinApi GetSystemMetrics ([int]) @([int])
Add-WinApi IsWindowVisible ([int]) @([IntPtr])
Add-WinApi SetWindowPos ([int]) @([IntPtr],[IntPtr],[int],[int],[int],[int],[int])
Add-WinApi PostMessageW ([int]) @([IntPtr],[int],[IntPtr],[IntPtr])
$api=$type.CreateType()
$zero=[IntPtr]::Zero
function Owned($Seat,[IntPtr]$Window) {
    $owner=0
    return !$Seat.Process.HasExited -and $api::GetWindowThreadProcessId($Window,[ref]$owner) -and $owner -eq $Seat.Process.Id
}
function Post($Seat,[int]$Message,[int]$Key=0) {
    if (!(Owned $Seat $Seat.Hwnd) -or !$api::PostMessageW($Seat.Hwnd,$Message,[IntPtr]$Key,$zero)) {
        throw "Player unavailable: $($Seat.Id)"
    }
}
function Show-Offscreen($Seat) {
    $deadline=[Diagnostics.Stopwatch]::StartNew()
    while ($deadline.ElapsedMilliseconds -lt 10000) {
        if ($Seat.Process.HasExited) { throw "$($Seat.Id) exited on launch: $($Seat.Process.ExitCode)" }
        $hwnd=$zero
        do {
            $hwnd=$api::FindWindowExW($zero,$hwnd,'BlackEnginePlayer',$zero)
            if ($hwnd -ne $zero -and (Owned $Seat $hwnd)) {
                $ex=[long]$api::GetWindowLongPtrW($hwnd,-20)
                [void]$api::SetWindowLongPtrW($hwnd,-20,[IntPtr]($ex -bor 0x08000080))
                $x=$api::GetSystemMetrics(76)-2048
                $y=$api::GetSystemMetrics(77)-2048
                if (!(Owned $Seat $hwnd) -or !$api::SetWindowPos($hwnd,$zero,$x,$y,640,400,0x4054)) {
                    throw 'Cannot show test window offscreen'
                }
                Start-Sleep -Milliseconds 80
                if ($api::IsWindowVisible($hwnd)) { $Seat.Hwnd=$hwnd; return }
                break
            }
        } while ($hwnd -ne $zero)
        Start-Sleep -Milliseconds 25
    }
    throw "Missing player window: $($Seat.Id)"
}

function Journal($Seat) {
    if (![IO.File]::Exists($Seat.Log)) { return '' }
    $reader=[IO.StreamReader]::new([IO.File]::Open($Seat.Log,'Open','Read','ReadWrite,Delete'))
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}
function Wait-Sample($Seat,[string]$Pattern) {
    $clock=[Diagnostics.Stopwatch]::StartNew()
    while (!$Seat.Process.HasExited -and $clock.ElapsedMilliseconds -lt 8000) {
        if ((Journal $Seat) -cmatch $Pattern) { return }
        Start-Sleep -Milliseconds 25
    }
    throw "Missing $Pattern in $($Seat.Log)"
}
function Send-Packet($Socket,[string]$Text,[switch]$More,[switch]$Binary) {
    $kind=if ($Binary) { [Net.WebSockets.WebSocketMessageType]::Binary } else { [Net.WebSockets.WebSocketMessageType]::Text }
    $data=[ArraySegment[byte]]::new([Text.Encoding]::ASCII.GetBytes($Text))
    $null=$Socket.SendAsync($data,$kind,!$More,[Threading.CancellationToken]::None).WaitAsync([TimeSpan]::FromSeconds(3)).GetAwaiter().GetResult()
}
function Read-Join($Socket) {
    $data=[byte[]]::new(256)
    $i=0
    $limit=[Threading.CancellationTokenSource]::new(4000)
    try {
        do {
            $part=[ArraySegment[byte]]::new($data,$i,$data.Length-$i)
            $message=$Socket.ReceiveAsync($part,$limit.Token).GetAwaiter().GetResult()
            if ($message.MessageType -ne 'Text' -or !$message.Count) { throw 'Unexpected join frame' }
            $i+=$message.Count
            if ($i -ge $data.Length) { throw 'Oversized join' }
        } until ($message.EndOfMessage)
    } finally { $limit.Dispose() }
    return [Text.Encoding]::ASCII.GetString($data,0,$i)
}
function State-Packet([string]$Numbers,[int]$Tick=1) {
    return '{"op":"state","tick":'+$Tick+',"state":['+$Numbers+']}'
}
function Test-Reply([string]$Case,[string]$ErrorText,[string]$Reply='') {
    $folder=[IO.Directory]::CreateDirectory("$run/$Case").FullName
    $profiles=[IO.Directory]::CreateDirectory("$folder/test slots").FullName
    $id=if ($Case -eq 'unsolicited-hold') { 'p1' } else { 'p2' }
    $dir=[IO.Directory]::CreateDirectory("$profiles/$app/$id").FullName
    $pick=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    try { $pick.Start(); $port=$pick.LocalEndpoint.Port } finally { $pick.Stop() }
    $server=[Net.HttpListener]::new()
    $server.Prefixes.Add("http://127.0.0.1:$port/")
    $socket=$proc=$null
    $room=[guid]::NewGuid().ToString('N')
    $invalid=$Case.StartsWith('arg-')
    $cmdRoom=if ($Case -eq 'arg-room') { '../out' } elseif ($Case -eq 'arg-long') { $room+'x' } else { $room }
    $cmdPort=if ($Case -eq 'arg-port') { '65536' } else { "$port" }
    $mode=if ($Case -eq 'arg-mode') { 'invalid' } elseif ($Case -eq 'unsolicited-hold') { 'frame' } else { 'state' }
    $launch=[Diagnostics.ProcessStartInfo]::new($exe)
    $launch.UseShellExecute=$false
    $launch.CreateNoWindow=$true
    $launch.WindowStyle='Hidden'
    $launch.WorkingDirectory=$folder
    $launch.Environment['LOCALAPPDATA']=$dir
    $launch.RedirectStandardError=$true
    foreach ($arg in '--player-id',$id,'--profile-root',$profiles,'--sync',$mode,'--room',$cmdRoom,'--port',$cmdPort) {
        $launch.ArgumentList.Add($arg)
    }
    try {
        $server.Start()
        $pending=$server.GetContextAsync()
        $proc=[Diagnostics.Process]::Start($launch)
        $trace=$proc.StandardError.ReadToEndAsync()
        $seat=@{Id=$id;Process=$proc;Hwnd=$zero;Log="$dir/BlackEngine/Games/$app/logs/player.log"}
        $first="pid=$($proc.Id) event="
        if (!$invalid) {
            # Do not send a response before the hidden game has a drawable.
            $ctx=$pending.WaitAsync([TimeSpan]::FromSeconds(10)).GetAwaiter().GetResult()
            $pending=$server.GetContextAsync()
            $req=$ctx.Request
            if (!$req.IsWebSocketRequest -or $req.HttpMethod -cne 'GET' -or $req.RawUrl -cne '/sync' -or
                $req.RemoteEndPoint.Address.ToString() -ne '127.0.0.1' -or $req.Headers['Host'] -cne "127.0.0.1:$port" -or
                $null -ne $req.Headers['Origin'] -or $null -ne $req.Headers['Authorization']) {
                throw 'Unexpected request'
            }
            Show-Offscreen $seat
            if ($Case -eq 'redirect') {
                $ctx.Response.Redirect("http://127.0.0.1:$port/not-allowed")
                $ctx.Response.Close()
            } else {
                $socket=$ctx.AcceptWebSocketAsync([NullString]::Value).WaitAsync([TimeSpan]::FromSeconds(5)).GetAwaiter().GetResult().WebSocket
                $fields=',"room":"'+$room+'","seat":"'+$id+'","mode":"'+$mode+'"}'
                if ((Read-Join $socket) -cne ('{"op":"join"'+$fields)) { throw 'Invalid initial join' }
                if ($Case -eq 'wrong-room') {
                    Send-Packet $socket ('{"op":"joined"'+$fields.Replace($room,'wrong'))
                } else {
                    Send-Packet $socket '{"op":"joined"' -More
                    Send-Packet $socket $fields
                    if ($Case -eq 'unpaired') {
                        Start-Sleep -Milliseconds 350
                        if ($proc.HasExited -or (Journal $seat) -match 'event=sync-') { throw 'Session advanced without a pair' }
                        Post $seat 16
                    } elseif ($Case -in 'early-state','early-hold') {
                        Send-Packet $socket $Reply
                    } else {
                        Send-Packet $socket '{"op":"ready","tick":0}'
                        Wait-Sample $seat "$($first)sync-ready value=0"
                        if ($Case -eq 'disconnect') {
                            $socket.Abort()
                        } elseif ($Case -eq 'held-observer') {
                            # Tick zero is valid for a hold, but not a gameplay packet.
                            # A repeated heartbeat must not duplicate the pose or step.
                            Send-Packet $socket '{"op":"hold",' -More
                            Send-Packet $socket '"tick":0}'
                            Wait-Sample $seat "$($first)sync-hold value=0 renderer=pose=[0-9A-F]{8}"
                            Send-Packet $socket '{"op":"hold","tick":0}'
                            Send-Packet $socket $Reply
                            Wait-Sample $seat "$($first)sync-state value=1 renderer=p1=2 p2=0 phase=23"
                            Send-Packet $socket '{"op":"hold","tick":1}'
                            Wait-Sample $seat "$($first)sync-hold value=1 renderer=pose=[0-9A-F]{8}"
                            Send-Packet $socket '{"op":"hold","tick":0}'
                        } else {
                            if ($Case -eq 'replayed-tick') {
                                Send-Packet $socket $Reply
                                Wait-Sample $seat "$($first)sync-state value=1 renderer=p1=2 p2=0 phase=23 pose=[0-9A-F]{8} x=0\.500 z=-0\.250"
                            }
                            Send-Packet $socket $Reply -Binary:($Case -eq 'binary')
                        }
                    }
                }
            }
        }
        if (!$proc.WaitForExit(6000)) { throw "Player did not stop in $Case" }
        if ($pending.IsCompleted) { throw "Unexpected HTTP request during $Case" }
        $stderr=$trace.GetAwaiter().GetResult().Trim()
        $log=Journal $seat
        $exit=if ($ErrorText) { 12 } else { 0 }
        if ($proc.ExitCode -ne $exit -or $stderr -cne $ErrorText) {
            throw "Unexpected player exit for $Case ($($proc.ExitCode)); inspect $folder"
        }
        if (!$invalid) {
            if ($log -notmatch "$first$GraphicsBackend value=") { throw "Wrong renderer: $Case" }
            if ($ErrorText -and !$log.Contains($first+'sync-failed value=12 renderer='+$ErrorText)) {
                throw "Failure not recorded: $Case"
            }
            $expected=if ($Case -in 'replayed-tick','held-observer') { 1 } else { 0 }
            $holds=if ($Case -eq 'held-observer') { 2 } else { 0 }
            if ([regex]::Matches($log,"$($first)sync-hold ").Count -ne $holds) { throw "Unexpected hold count: $Case" }
            if ([regex]::Matches($log,"$($first)sync-(frame|state) ").Count -ne $expected) {
                throw "Unexpected gameplay mutation: $Case"
            }
        }
        if ($log.Contains('remote-detail') -or (Test-Path -LiteralPath "$dir/state.bin") -or
            (Test-Path -LiteralPath "$dir/player.json")) { throw "Untrusted diagnostic or offline write: $Case" }
        Write-Host "OK $Case"
        [ordered]@{case=$Case;pid=$proc.Id;exit=$proc.ExitCode;message=$stderr;httpRequests=[int](!$invalid)}
    } finally {
        if ($socket) { $socket.Dispose() }
        $server.Close()
        if ($proc) {
            if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
            $trace.GetAwaiter().GetResult() | Set-Content -LiteralPath "$folder/stderr.log"
            $proc.Dispose()
        }
    }
}

# Each malformed state differs from a legal tick by one field or framing error.
$fields=[int[]]::new(69)
$fields[0]=23+2*512
$fields[5]=[BitConverter]::SingleToInt32Bits(0.5)
$fields[7]=[BitConverter]::SingleToInt32Bits(-0.25)
$valid=State-Packet ($fields -join ',')
$bad='sync: invalid packet'
$pose='sync: invalid gameplay packet'
$pin=[IO.File]::OpenRead($exe)
try {
    if ((& "$PSScriptRoot/check-profiles.ps1" -Project $project -GraphicsBackend $GraphicsBackend) -cne $app -or
        $sha -cne (Get-FileHash -LiteralPath $exe).Hash) { throw 'Game.exe changed before launch' }
    $cases=@(
        Test-Reply arg-room 'Invalid sync room'
        Test-Reply arg-long 'Invalid sync room'
        Test-Reply arg-mode 'Unsupported sync mode'
        Test-Reply arg-port 'Invalid sync port'
        Test-Reply redirect 'sync: upgrade refused'
        Test-Reply wrong-room 'sync: invalid join'
        Test-Reply unpaired ''
        Test-Reply early-state 'sync: invalid ready' $valid
        Test-Reply early-hold 'sync: invalid ready' '{"op":"hold","tick":0}'
        Test-Reply held-observer $pose $valid
        Test-Reply unsolicited-hold $pose '{"op":"hold","tick":0}'
        Test-Reply future-hold $pose '{"op":"hold","tick":1}'
        Test-Reply negative-hold 'sync: invalid tick' '{"op":"hold","tick":-1}'
        Test-Reply trailing-hold $bad '{"op":"hold","tick":0}x'
        Test-Reply forged-hold $bad '{"op":"hold","tick":0,"p1":1}'
        Test-Reply disconnect 'sync: disconnected'
        Test-Reply rejected 'sync: server error' '{"op":"error","reason":"remote-detail"}'
        Test-Reply reset 'sync: reset' '{"op":"reset","left":"p1"}'
        Test-Reply binary $bad $valid
        Test-Reply oversize $bad ('x'*4097)
        Test-Reply fraction $bad ($valid.Replace('1047,','1047.0,'))
        Test-Reply duplicate $bad ($valid.Replace('"tick":1','"tick":1,"tick":1'))
        Test-Reply overflow $bad ($valid.Replace('1047,','2147483648,'))
        Test-Reply short $bad (State-Packet ($fields[0..67] -join ','))
        Test-Reply long $bad (State-Packet (($fields -join ',')+',0'))
        Test-Reply bad-phase $pose ($valid.Replace('1047,','360,'))
        Test-Reply button-overflow $pose ($valid.Replace('1047,','131072,'))
        Test-Reply nan $pose ($valid.Replace('1056964608','2143289344'))
        Test-Reply inf $pose ($valid.Replace('1056964608','2139095040'))
        Test-Reply range $pose ($valid.Replace('1056964608','1232348176'))
        Test-Reply skipped-tick $pose (State-Packet ($fields -join ',') 2)
        Test-Reply replayed-tick $pose $valid
    )
} finally { $pin.Dispose() }
[ordered]@{format='be.sync-protocol/1';backend=$GraphicsBackend;applicationId=$app;exeSha256=$sha;cases=$cases} |
    ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$run/report.json"
"PASS sync protocol cases=$($cases.Count) evidence=$run"
