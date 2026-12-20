#requires -Version 7.5
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$wang=Get-Wang
$be="$PSScriptRoot/be.ps1"
$graph="$PSScriptRoot/project-graph.ps1"
$package=[IO.Path]::GetFullPath("$PSScriptRoot/../packages/asset-audit")
$time=[Diagnostics.Stopwatch]::StartNew()
$rejections=[Collections.Generic.List[string]]::new()
function Assert-AuditRejection([string]$Name,[scriptblock]$Case,[string]$Pattern){
    try { $null=& $Case } catch {
        if($_.Exception.Message -notmatch $Pattern){throw}
        $rejections.Add($Name)
        return
    }
    throw "Accepted invalid audit input: $Name"
}
function Set-TestProfile([string[]]$Files,[string[]]$Folders=@(),[string]$Source='',[bool]$Enabled=$true){
    $data=[ordered]@{format='blackengine.audit/1';enabled=$Enabled;files=$Files;folders=$Folders}
    if($Source){$data.source=$Source}
    [IO.File]::WriteAllText($config,($data|ConvertTo-Json -Compress))
}
function Get-TestDigest([string]$File){(Get-FileHash -LiteralPath $File).Hash.ToLowerInvariant()}
function Assert-GraphPath([object]$Plan,[string]$Type,[string]$File){
    $leaf=$Plan.Assets[$Plan.Slots[$Plan.Group][$Type]]
    if($Plan.Selected[$Type] -cne [IO.Path]::GetFullPath($File) -or $leaf.Value -cne $Plan.Selected[$Type]){
        throw "Incorrect $Type binding for $($Plan.Group)"
    }
}
$run=New-BeRunCache
try{
    $work=$run.FullName
    $game="$work/audit sample"
    $stage="$work/new stage"
    $config="$game/audit/cn/shop.json"
    $profile="$game/audit/cn/shop"
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $game
    $originals=@{}
    foreach($file in 'assets/main.scene','assets/game.graph.json','assets/sprites.png','assets/player.audio.json','assets/sprites-night.png'){
        $originals[$file]=Get-TestDigest "$game/$file"
    }
    Assert-GraphPath (& $graph -Project $game) texture "$game/assets/sprites.png"
    [void][IO.Directory]::CreateDirectory("$profile/assets")
    [void][IO.Directory]::CreateDirectory("$game/assets/sp/rig")
    $sprite='assets/sprites.png'
    $texture='assets/sprites_audit.png'
    $audio='assets/player.audio.json'
    $sound='assets/player.audio_audit.json'
    Set-TestProfile @($sprite,$audio) @('assets/sp')
    $custom=@('assets/sp/menu.sp','assets/sp/rig/pose.skel','assets/sp/rig/hero.skel.bytes','assets/sp/rig/hero.atlas',
        'assets/sp/icon.png','assets/sp/photo.jpg','assets/sp/rig/effect.webp')
    foreach($path in $custom){
        $alt=$path.Insert($path.LastIndexOf('.'),'_audit')
        [IO.File]::WriteAllText("$game/$path","original $path")
        [IO.File]::WriteAllText("$game/$alt","reviewed $path")
    }
    [IO.File]::WriteAllText("$game/assets/sp/ignore.wang",'')
    $atlas="$game/assets/sp/rig/hero_audit.atlas"
    [IO.File]::WriteAllText($atlas,"effect.webp`nsize: 8,8`n")
    [IO.File]::WriteAllText("$game/$sound",([IO.File]::ReadAllText("$game/$audio").Replace('"tap"','"click"')))
    $check={& $be audit check $game cn/shop}
    Assert-AuditRejection missing {& $be audit stage $game cn/shop $stage} 'not exist|cannot find|missing'
    if([IO.Path]::Exists($stage)){throw 'Missing replacement left partial output'}
    [IO.File]::Copy("$game/assets/sprites-night.png","$game/$texture")
    Assert-AuditRejection atlasPage $check 'Atlas page'
    [IO.File]::WriteAllText($atlas,"effect_audit.webp`nsize: 8,8`n")
    $sources=@($sprite,$audio)+$custom
    $report=& $check | ConvertFrom-Json
    if(!$report.enabled -or $report.count -ne $sources.Count -or $report.profile -cne 'cn/shop'){throw 'Partial audit plan'}
    $plain=& $graph -Project $game
    Assert-GraphPath $plain texture "$game/$sprite"
    Assert-GraphPath $plain audio "$game/$audio"
    $selected=& $graph -Project $game -AuditProfile cn/shop
    Assert-GraphPath $selected texture "$game/$texture"
    Assert-GraphPath $selected audio "$game/$sound"
    foreach($choice in 'plain','selected'){
        $source=if($choice -eq 'plain'){$plain.Selected.texture}else{$selected.Selected.texture}
        $null=& "$PSScriptRoot/cook-texture.ps1" -Texture $source -OutFile "$work/$choice.betex"
    }
    if((Get-TestDigest "$work/plain.betex") -ceq (Get-TestDigest "$work/selected.betex")){throw 'Baked texture did not change'}
    Assert-GraphPath (& $graph -Project $game -AuditProfile cn/shop -AssetGroup night) texture "$game/assets/sprites-night.png"
    if($selected.Audit.replaced -ne 2 -or $selected.Audit.declared -ne $sources.Count){throw 'Wrong graph replacement count'}
    $result=& $be audit stage $game cn/shop $stage | ConvertFrom-Json
    if(!$result.enabled -or $result.count -ne $sources.Count){throw 'Partial stage'}
    $all=[IO.Directory]::GetFiles("$stage/assets",'*','AllDirectories')
    if($all.Count -ne $sources.Count){throw 'Unexpected staged files'}
    $sorted=[string[]]$sources.Clone()
    [Array]::Sort($sorted,[StringComparer]::Ordinal)
    $lines=[Text.StringBuilder]::new()
    [void]$lines.Append("BEAUDIT1`tcn`tshop`n")
    $total=0
    foreach($path in $sorted){
        $alt=$path.Insert($path.LastIndexOf('.'),'_audit')
        [void]$lines.Append("$path`t$alt`n")
        $row=@($report.assets|Where-Object original -CEQ $path)
        $digest=Get-TestDigest "$game/$alt"
        if($row.Count -ne 1 -or $row[0].variant -cne $alt -or $row[0].sha256 -cne $digest -or
           (Get-TestDigest "$stage/$alt") -cne $digest -or [IO.Path]::Exists("$stage/$path") -or
           (Get-TestDigest "$game/$path") -ceq $digest){throw "Incorrect staged bytes for $path"}
        $total+=$row[0].bytes
    }
    if(![Linq.Enumerable]::SequenceEqual([Text.Encoding]::UTF8.GetBytes($lines.ToString()),[IO.File]::ReadAllBytes("$stage/audit.tsv"))){
        throw 'Manifest order, line endings or encoding changed'
    }
    $marker=Get-TestDigest "$stage/audit.tsv"
    Assert-AuditRejection existing {& $be audit stage $game cn/shop $stage} 'new output'
    if((Get-TestDigest "$stage/audit.tsv") -cne $marker){throw 'Existing stage replaced'}
    Assert-AuditRejection nested {& $be audit stage $game cn/shop "$game/inside"} 'outside the project'
    Assert-AuditRejection traversalProfile {& $be audit check $game '../shop'} 'region/vendor'
    Set-TestProfile @() @('assets/sp')
    Assert-AuditRejection noGraphMatch {& $graph -Project $game -AuditProfile cn/shop} 'No matching'
    Set-TestProfile @($sprite,$sprite)
    Assert-AuditRejection duplicate $check 'duplicate'
    Set-TestProfile @($sprite,'assets/Sprites.png')
    Assert-AuditRejection duplicateCase $check 'duplicate'
    Set-TestProfile @('assets/Sprites.png')
    Assert-AuditRejection wrongCase $check 'linked|ambiguous|case|not exist|missing|not found'
    Set-TestProfile @($custom[0]) @('assets/sp')
    Assert-AuditRejection overlapping $check 'duplicate'
    Set-TestProfile @('assets/../sprites.png')
    Assert-AuditRejection traversal $check 'unsafe|invalid'
    Set-TestProfile @($texture)
    Assert-AuditRejection suffix $check 'invalid'
    Set-TestProfile @($sprite) -Enabled $false
    Assert-AuditRejection disabled $check 'disabled'
    Set-TestProfile @($sprite) -Source profile
    Assert-AuditRejection isolated $check 'not exist|cannot find|missing'
    [IO.File]::Copy("$game/assets/preview.png","$profile/$texture")
    Assert-GraphPath (& $graph -Project $game -AuditProfile cn/shop) texture "$profile/$texture"
    $null=& $be audit stage $game cn/shop "$work/profile stage"
    if((Get-TestDigest "$work/profile stage/$texture") -cne (Get-TestDigest "$profile/$texture")){throw 'Cross-profile bytes'}
    Set-TestProfile @($sprite) -Source adjacent
    $alias=New-Item -ItemType HardLink -Path "$work/alias.png" -Target "$game/$texture"
    try { Assert-AuditRejection hardlink $check 'linked|hard link' }
    finally { Remove-Item -LiteralPath $alias.FullName }
    $aliasDir="$game/assets/alias"
    if ($IsWindows) { $null=New-Item -ItemType Junction -Path $aliasDir -Target "$game/assets/sp" }
    else { [void][IO.Directory]::CreateSymbolicLink($aliasDir,"$game/assets/sp") }
    try {
        Set-TestProfile @() @('assets/alias')
        Assert-AuditRejection junction $check 'linked'
    } finally { [IO.Directory]::Delete($aliasDir,$false) }
    foreach($path in $originals.Keys){
        if((Get-TestDigest "$game/$path") -cne $originals[$path]){throw "Modified project input: $path"}
    }
    $build = Invoke-BeBuildBin -Wang $wang -Entry (Join-Path $package 'examples/Inspect.wang') -OutDir "$work/bin" `
        -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -SlotWaitSeconds 30 -Root $package
    Push-Location -LiteralPath $stage
    try{
        $arguments=@('cn','shop')+$sources
        $vm=Invoke-BeProcess $wang (@('run',"$package/examples/Inspect.wang",'--')+$arguments) 120 -SlotWaitSeconds 30
        $native=Invoke-BeProcess $build.Exe.FullName $arguments 60 -SlotWaitSeconds 30
        if($native -cne $vm -or $native -cne "verified $($sources.Count) of $($sources.Count) assets, $total bytes"){throw "Reader mismatch: $vm / $native"}
    } finally {Pop-Location}
    [ordered]@{audit='ok';mapped=$result.count;graph=$selected.Audit.replaced;rejections=$rejections.Count;
        wang=$native;elapsedMs=$time.ElapsedMilliseconds}|ConvertTo-Json -Compress
} finally {Close-BeRunCache $run}
