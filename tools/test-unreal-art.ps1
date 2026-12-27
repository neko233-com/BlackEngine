#requires -Version 7.7
# Disposable assets and an isolated loopback protocol double. No UE install.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
$be="$PSScriptRoot/be.ps1"
$lease=New-BeRunCache
$dir=$lease.FullName
$project="$dir/Game"
$src="$dir/Content"
function Expect([bool]$Test,[string]$Message){if(!$Test){throw $Message}}
function Refuse([scriptblock]$Run,[string]$Message){
    try{$null=& $Run}catch{if($_.Exception.Message -notmatch $Message){throw};return}
    throw "Expected rejection matching $Message"
}
function Import-Art {
    & $be art import $src sample $project | ConvertFrom-Json
}
function Index-State {
    $f=Get-Item "$project/assets/libraries/sample/art.tsv"
    "$($f.LastWriteTimeUtc.Ticks) $((Get-FileHash -LiteralPath $f.FullName).Hash)"
}
try{
    [void][IO.Directory]::CreateDirectory("$project/assets")
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1"}')
    [void][IO.Directory]::CreateDirectory("$src/中文")
    $build=Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry 'packages/asset-library/tests/UnrealFixture.wang' -OutDir "$dir/bin" -ExtraArgs @('--backend','native','--no-plugins') -RequireOwnership -TimeoutSeconds 150 -SlotWaitSeconds 30
    Push-Location $dir
    try{Invoke-BeProcess $build.Exe.FullName @() 60 -SlotWaitSeconds 30 | Out-Null}finally{Pop-Location}
    Copy-Item "$dir/Stone.uasset" "$src/Stone.uasset"
    Copy-Item "$dir/Stone.uasset" "$src/中文/Stone.uasset"
    Copy-Item "$dir/Cue.uasset" $src
    Copy-Item "$root/assets/models/orbit.glb" $src
    [IO.File]::WriteAllText("$src/skip.cs",'Not executable')
    [IO.File]::WriteAllText("$dir/Demo.uproject",'{"FileVersion":3}')
    $created=Import-Art
    Expect ($created.accepted -eq 4 -and $created.unique -eq 3 -and $created.library.copied -eq 3 -and $created.skipped -eq 1) 'Unexpected collection'
    $prior=Index-State
    $scan=& $be art inspect "$dir/Demo.uproject" | ConvertFrom-Json
    Expect ($scan.accepted -eq 4 -and !$scan.processed) 'UE project must select Content only'
    $godot=[IO.Directory]::CreateDirectory("$dir/DemoGodot").FullName
    [IO.File]::WriteAllText("$godot/project.godot",'config_version=5')
    [IO.File]::WriteAllText("$godot/skip.gd",'Not executable')
    [IO.File]::Copy("$root/assets/models/orbit.glb","$godot/props.glb")
    $scan=& $be art inspect "$godot/project.godot" | ConvertFrom-Json
    Expect ($scan.accepted -eq 1 -and !$scan.processed) 'Godot must reuse the same GLB'
    $warm=Import-Art
    Expect (!$warm.processed -and $warm.cached -eq 3 -and !$warm.library.changed -and $warm.library.reused -eq 3 -and $prior -ceq (Index-State)) 'Reimport rewrote an object or index'
    $before=($warm.files|Where-Object path -CEQ 'Stone.uasset')
    $new=[IO.File]::ReadAllBytes("$dir/Stone.uasset")
    [Security.Cryptography.RandomNumberGenerator]::GetBytes(4).CopyTo($new,1088)
    [IO.File]::WriteAllBytes("$src/Stone.uasset",$new)
    $changed=Import-Art
    $after=($changed.files|Where-Object path -CEQ 'Stone.uasset')
    Expect ($changed.processed -eq 1 -and $changed.library.copied -eq 1 -and $after.id -ceq $before.id -and $after.sha256 -cne $before.sha256) 'Slice identity changed or unrelated source processed'
    $prior=Index-State
    Copy-Item "$dir/Area.umap" $src
    $map=& $be art inspect "$dir/Area.umap" | ConvertFrom-Json
    Expect ($map.requiresExport -eq 1 -and $map.files[0].class -ceq 'World') 'World treated as a portable object'
    Refuse {Import-Art} 'Unresolved UE assets'
    $future=[IO.File]::ReadAllBytes("$dir/Stone.uasset")
    [BitConverter]::GetBytes([int]1200).CopyTo($future,16)
    [IO.File]::WriteAllBytes("$src/Future.uasset",$future)
    $review=& $be art stage $src sample "$dir/Stage" | ConvertFrom-Json
    Expect ($review.accepted -eq 4 -and $review.requiresExport -eq 2 -and
        ($review.files|Where-Object path -CEQ 'Future.uasset').reason -ceq 'unsupported_unreal_version') 'Incomplete review'
    $null=& $be library verify "$dir/Stage" art
    [IO.File]::WriteAllText("$src/bad.uasset",'broken')
    Refuse {Import-Art} 'invalid_unreal_package'
    Expect ($prior -ceq (Index-State)) 'Rejected input changed the live index'
    Refuse {& $be art pull '/Game/../Foo.Foo' pulled $project} 'Expected a loaded object'
    # Exercise both Remote Control requests against a local test endpoint.
    $state=[hashtable]::Synchronized(@{port=0})
    $mock=Start-ThreadJob -ArgumentList $state,$dir,"$root/assets/models/orbit.glb" -ScriptBlock {
        param($State,$Dir,$Model)
        $ErrorActionPreference='Stop'
        $server=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
        $server.Start()
        try{
            $State.port=$server.LocalEndpoint.Port
            foreach($route in 'describe','call'){
                $accept=$server.AcceptTcpClientAsync()
                if(!$accept.Wait(15000)){throw "Missing $route request"}
                $client=$accept.Result
                try{
                    $s=$client.GetStream()
                    $s.ReadTimeout=5000
                    # Read Content-Length in bytes, including non-ASCII workspaces.
                    $reader=[IO.StreamReader]::new($s,[Text.Encoding]::Latin1)
                    if($reader.ReadLine() -cne "PUT /remote/object/$route HTTP/1.1"){throw "Wrong method $route"}
                    $n=0
                    while($line=$reader.ReadLine()){if($line -match '^Content-Length: (\d+)$'){$n=[int]$Matches[1]}}
                    if($n -lt 1 -or $n -gt 8192){throw 'Unexpected request size'}
                    $buf=[char[]]::new($n)
                    if($reader.ReadBlock($buf,0,$n) -ne $n){throw 'Short request'}
                    $body=[Text.Encoding]::UTF8.GetString([Text.Encoding]::Latin1.GetBytes($buf)) | ConvertFrom-Json
                    if($route -eq 'describe'){
                        if($body.objectPath -cne '/Game/Props/Orbit.Orbit'){throw 'Wrong object'}
                        $reply='{"Name":"Orbit","Class":"/Script/Engine.StaticMesh"}'
                    }else{
                        if($body.functionName -cne 'ExportToGLTF' -or $body.objectPath -cne '/Script/GLTFExporter.Default__GLTFExporter' -or
                           $body.parameters.Object -cne '/Game/Props/Orbit.Orbit' -or $body.generateTransaction){throw 'Wrong export parameters'}
                        $out=$body.parameters.FilePath
                        $relative=[IO.Path]::GetRelativePath((Split-Path $Dir),$out).Replace('\','/')
                        if($relative -cnotmatch '^run-[0-9a-f]{32}/export\.glb$'){throw 'Unscoped output'}
                        [IO.File]::Copy($Model,$out)
                        $reply='{"ReturnValue":true}'
                    }
                    $bytes=[Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: application/json`r`nContent-Length: $($reply.Length)`r`nConnection: close`r`n`r`n$reply")
                    $s.Write($bytes)
                }finally{$client.Dispose()}
            }
        }finally{$server.Stop()}
    }
    try{
        for($i=0;!$state.port -and $i -lt 200;$i++){Start-Sleep -Milliseconds 25}
        Expect ($state.port -gt 0) 'No loopback fixture'
        $result=& $be art pull /Game/Props/Orbit.Orbit pulled $project $state.port |ConvertFrom-Json
        Expect ($result.library.copied -eq 1 -and $result.files[0].sha256 -eq (Get-BeSha256File "$root/assets/models/orbit.glb")) 'Invalid GLB'
        $null=& $be asset ensure $project
        $null=& $be asset verify $project
        $null=& $be asset gltf $project $result.files[0].file
    }finally{
        if($mock.State -eq 'Running'){Stop-Job $mock}
        try{Receive-Job $mock}finally{Remove-Job $mock -Force}
    }
    [ordered]@{ok=$true;accepted=$created.accepted;warmProcessed=$warm.processed;changedProcessed=$changed.processed;preservedIndex=$true;bridge='simulated'} | ConvertTo-Json -Compress
}finally{Close-BeRunCache $lease}
