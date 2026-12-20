#requires -Version 7.5
# Local, uninstalled project only. No package hooks, exports or distribution.
param([ValidateRange(1,65536)][int]$Entries=4096)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$root=Split-Path $PSScriptRoot
$be="$root/tools/be.ps1"
$lib="$root/packages/asset-library"
$sample="$root/packages/ui-presets"
$run=New-BeRunCache
$wang=Get-Wang
$time=[Diagnostics.Stopwatch]::StartNew()
function Invoke-AssetTest {
    $lines=@(Invoke-BeProcess $wang $args 180 -SlotWaitSeconds 30)
    if("$lines" -match '\b[1-9]\d* unsupported\b'){throw 'Incomplete asset library suite'}
    $lines[-1]
}
function Assert-ImportError([scriptblock]$Test,[string]$Reason){
    try { $null=& $Test }catch{
        if($_.Exception.Message -notmatch $Reason){throw}
        return
    }
    throw "Expected rejection for $Reason"
}
try{
    $game="$($run.FullName)/small project"
    $null=& "$root/tools/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $game
    $before=(Get-FileHash -LiteralPath "$game/assets/game.graph.json").Hash
    $list=& $be library list $sample | ConvertFrom-Json
    if($list.groups.Count -ne 3){throw 'Wrong sample groups'}
    $a=& $be library import $sample minimap $game | ConvertFrom-Json
    $b=& $be library import $sample inventory $game | ConvertFrom-Json
    $c=& $be library import $sample minimap $game | ConvertFrom-Json
    $audio=& $be library verify $sample audio | ConvertFrom-Json
    if($a.copied -ne 2 -or $b.copied -ne 1 -or $b.reused -ne 1 -or $c.changed -or $c.copied -or
       $c.reused -ne 2 -or $audio.entries -ne 1 -or $audio.bytes -ne 15404){throw 'Deduplication or group count mismatch'}
    $bin="$($run.FullName)/bin"
    Push-Location $lib
    try{
        $vm=Invoke-AssetTest test tests
        $native=Invoke-AssetTest test tests --native
        $null=Invoke-BeBuildBin -Wang $wang -Entry 'examples/Inspect.wang' -OutDir $bin -Root $lib -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
    }finally{Pop-Location}
    Push-Location $game
    try{
        $libExe=Get-BeExecutableName 'blackengine-asset-library'
        $check=Invoke-AssetTest run "$lib/examples/Inspect.wang" '--' '.'
        $actual=Invoke-BeProcess "$bin/$libExe" @('.') 60 -SlotWaitSeconds 30
        if($actual -cne $check -or $check -notmatch 'Wang library PASS'){throw 'Different imported bytes'}
    }finally{Pop-Location}

    # Only one catalog exists. Reading or enumerating every group would fail.
    $big="$($run.FullName)/bank"
    [void][IO.Directory]::CreateDirectory("$big/assets")
    [IO.File]::WriteAllText("$big/wang.toml",('[package]','name = "bank"','version = "1.0.0"','entry = "src/Lib.wang"') -join [Environment]::NewLine)
    $groups=@(1..8192 | ForEach-Object {"zone$_"})
    [IO.File]::WriteAllText("$big/wang.assets.json",(@{format='wang.assets/1';groups=$groups}|ConvertTo-Json -Compress))
    $asset="$big/assets/选择.wav"
    [IO.File]::Copy("$sample/assets/audio/select.wav",$asset)
    $digest=(Get-FileHash -LiteralPath $asset).Hash.ToLowerInvariant()
    $rows=@(1..$Entries | ForEach-Object {[ordered]@{id="clip$_";file='选择.wav';sha256=$digest}})
    $catalog="$big/assets/zone8128.catalog.json"
    [IO.File]::WriteAllText($catalog,(ConvertTo-Json -InputObject $rows -Compress))
    $large=& $be library import $big zone8128 $game|ConvertFrom-Json
    if($large.entries -ne $Entries -or $large.copied -ne 1 -or $large.objects -ne 1){throw 'Group did not reuse shared bytes'}
    Push-Location $game
    try {
        $resolved=Invoke-BeProcess "$bin/$libExe" @('.',"$Entries") 90 -SlotWaitSeconds 30
        if($resolved -cne "Resolved aliases $Entries"){throw 'Failed to resolve aliases in Wang'}
    }finally{Pop-Location}
    # Catalog entries may reference assets through stable GUID sidecars.
    $guidBank="$($run.FullName)/guidbank"
    [void][IO.Directory]::CreateDirectory("$guidBank/assets/audio")
    [IO.File]::WriteAllText("$guidBank/wang.toml",('[package]','name = "guidbank"','version = "1.0.0"','entry = "src/Lib.wang"') -join [Environment]::NewLine)
    [IO.File]::WriteAllText("$guidBank/wang.assets.json",(@{format='wang.assets/1';groups=@('group')}|ConvertTo-Json -Compress))
    $guidAsset="$guidBank/assets/audio/选择.wav"
    [IO.File]::Copy("$sample/assets/audio/select.wav",$guidAsset)
    $guidDigest=(Get-FileHash -LiteralPath $guidAsset).Hash.ToLowerInvariant()
    $guid='1234567890ab4cde8f1234567890abcd'
    [IO.File]::WriteAllText("$guidAsset.meta",('{"format":"be.asset/1","guid":"'+$guid+'"}'+"`n"))
    $guidCatalog="$guidBank/assets/group.catalog.json"
    [IO.File]::WriteAllText($guidCatalog,(ConvertTo-Json -InputObject @([ordered]@{id='clip';file="guid:$guid";sha256=$guidDigest}) -Compress))
    $guidVerify=& $be library verify $guidBank group | ConvertFrom-Json
    if($guidVerify.entries -ne 1 -or $guidVerify.bytes -ne 15404){throw 'Catalog GUID verify failed'}
    [void][IO.Directory]::CreateDirectory("$guidBank/assets/moved")
    Move-Item -LiteralPath $guidAsset -Destination "$guidBank/assets/moved/选择.wav"
    Move-Item -LiteralPath "$guidAsset.meta" -Destination "$guidBank/assets/moved/选择.wav.meta"
    $guidVerify=& $be library verify $guidBank group | ConvertFrom-Json
    if($guidVerify.entries -ne 1 -or $guidVerify.bytes -ne 15404){throw 'Moved catalog GUID verify failed'}
    $guidImport=& $be library import $guidBank group $game | ConvertFrom-Json
    if($guidImport.copied -ne 1 -or $guidImport.entries -ne 1){throw 'Catalog GUID import failed'}
    Assert-ImportError { [IO.File]::WriteAllText($guidCatalog,'[{"id":"clip","file":"guid:not-a-guid","sha256":"'+$guidDigest+'"}]'); & $be library verify $guidBank group } 'Invalid asset GUID reference'
    Assert-ImportError { [IO.File]::WriteAllText($guidCatalog,'[{"id":"clip","file":"guid:33333333333343338333333333333333","sha256":"'+$guidDigest+'"}]'); & $be library verify $guidBank group } 'Unknown asset GUID'
    [IO.File]::WriteAllText("$guidCatalog.meta",('{"format":"be.asset/1","guid":"'+$guid+'"}'+"`n"))
    [IO.File]::WriteAllText($guidCatalog,'[{"id":"clip","file":"guid:'+$guid+'","sha256":"'+$guidDigest+'"}]')
    Assert-ImportError { & $be library verify $guidBank group } 'Duplicate asset GUID'
    [IO.File]::Delete("$guidCatalog.meta")
    [IO.File]::WriteAllText("$guidBank/assets/moved/选择.wav.meta",'{"format":"be.asset/1","guid":"bad"}')
    Assert-ImportError { & $be library verify $guidBank group } 'Invalid asset metadata'

    $index="$game/$($large.index)"
    $saved=(Get-FileHash -LiteralPath $index).Hash
    $one=$rows[0]
    [IO.File]::WriteAllText($catalog,(ConvertTo-Json -InputObject @($one,$one) -Compress))
    Assert-ImportError {& $be library import $big zone8128 $game} 'Duplicate asset ID'
    foreach($bad in '../secret.wav','C:/secret.wav','art\other.wav','bad.wav:extra.wav','CON.wav','code.wang'){
        $one.file=$bad
        [IO.File]::WriteAllText($catalog,(ConvertTo-Json -InputObject @($one) -Compress))
        Assert-ImportError {& $be library import $big zone8128 $game} 'Invalid asset path|Unsupported asset type'
    }
    $one.file='选择.wav'
    [IO.File]::WriteAllText($catalog,(ConvertTo-Json -InputObject @($one) -Compress))
    $obj="$game/assets/libraries/bank/objects/$($digest.Substring(0,2))/$digest.wav"
    [IO.File]::AppendAllText($obj,'modified')
    Assert-ImportError {& $be library import $big zone8128 $game} 'Modified library object'
    [IO.File]::Copy($asset,$obj,$true)
    [IO.File]::AppendAllText($asset,'changed')
    Assert-ImportError {& $be library import $big zone8128 $game} 'hash mismatch'
    [IO.File]::WriteAllText($catalog,'[{"id":"x","id":"y"}]')
    Assert-ImportError {& $be library import $big zone8128 $game} 'Duplicate field'
    if((Get-FileHash -LiteralPath $index).Hash -cne $saved -or
        (Get-FileHash -LiteralPath "$game/assets/game.graph.json").Hash -cne $before){throw 'Unexpected project mutation'}
    [ordered]@{ok=$true;vm=$vm;native=$native;readback=$actual;groups=$groups.Count;selected=1;aliases=$Entries;objects=$large.objects;ms=$time.ElapsedMilliseconds}|ConvertTo-Json -Compress
} finally {Close-BeRunCache $run}
