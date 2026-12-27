#requires -Version 7.7
# One disposable asset graph. Compare both bytes and timestamps so a rewrite
# of identical data is a regression too.
param([ValidateRange(0,16000)][int]$ExtraMeta=0)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
$run=New-BeRunCache
$project=$run.FullName
$assets=[IO.Directory]::CreateDirectory("$project/assets").FullName
$cache="$project/cache"
$be="$PSScriptRoot/be.ps1"
function Assert-State([bool]$ok,[string]$reason){if(!$ok){throw $reason}}
function Snapshot([string]$folder){
    $rows=[Collections.Generic.List[string]]::new()
    foreach($f in [IO.DirectoryInfo]::new($folder).EnumerateFiles('*','AllDirectories')){
        $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($f.FullName)))
        $rows.Add("$($f.FullName) $($f.LastWriteTimeUtc.Ticks) $digest")
    }
    $rows.Sort([StringComparer]::Ordinal)
    $rows -join "`n"
}
function Build-Target([string]$platform){
    & "$PSScriptRoot/cook-graph.ps1" -Graph "$assets/game.graph.json" -Project $project -Platform $platform -Cache $cache
}
function Set-Image([string]$rgb){
    $image=[ordered]@{format='be.texture/1';palette=@{x=$rgb};rows=@(('x'*16),('x'*16))*8}
    [IO.File]::WriteAllText("$assets/b.texture.json",($image|ConvertTo-Json -Compress))
}
try {
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1","scene":"assets/main.scene","graph":"assets/game.graph.json"}')
    Copy-Item "$root/assets/player.scene.json" "$assets/main.scene"
    Copy-Item "$root/assets/player.audio.json" "$assets/player.audio.json"
    Copy-Item "$root/assets/branding/default/icon-16.png" "$assets/a.png"
    [IO.File]::WriteAllText("$assets/unused.png",'invalid image outside active group')
    Set-Image 'c4ba2166'
    [IO.File]::WriteAllText("$assets/set.layers.json",'{"format":"be.layers/1","layers":[{"source":"a.png","id":1},{"source":"b.texture.json","id":2}]}')
    [IO.File]::WriteAllText("$assets/game.graph.json",'{"format":"blackengine.graph/1","default":"main","assets":{"color":{"rgb":"540F10"},"level":{"scene":"main.scene"},"bank":{"audio":"player.audio.json"},"diffuse":{"texture":"set.layers.json"},"extra":{"texture":"unused.png"}},"packages":{"main":["color","level","bank","diffuse"],"unused":["color","level","extra"]}}')
    $null=& $be asset ensure $project
    $identity=(& $be asset resolve $project assets/a.png | ConvertFrom-Json).guid
    $set=(& $be asset resolve $project assets/set.layers.json | ConvertFrom-Json).guid
    $graph="$assets/game.graph.json"
    [IO.File]::WriteAllText($graph,[IO.File]::ReadAllText($graph).Replace('set.layers.json',"guid:$set"))
    $defaultMeta=[IO.File]::ReadAllText("$assets/a.png.meta")
    # A legacy sidecar must survive until an explicit settings change.
    [IO.File]::WriteAllText("$assets/a.png.meta",('{"format":"be.asset/1","guid":"'+$identity+'"}'))
    if($ExtraMeta){
        $dir=[IO.Directory]::CreateDirectory("$assets/bulk")
        for($i=0;$i -lt $ExtraMeta;$i++){
            [IO.File]::WriteAllText("$dir/$i.png","unused")
            [IO.File]::WriteAllText("$dir/$i.png.meta",$defaultMeta.Replace($identity,[guid]::NewGuid().ToString('N')))
        }
    }
    $before=Snapshot $assets
    $first=Build-Target android
    Assert-State ($first.TextureCook.format -ceq 'astc' -and $first.TextureCook.encoded -eq 2 -and $first.Cooked.Count -eq 3) 'Expected two ASTC layers and only the main closure'
    $astc=[IO.File]::ReadAllBytes($first.TextureCook.path)
    Assert-State ($astc.Length -eq 524 -and [Text.Encoding]::ASCII.GetString($astc,0,4) -ceq 'BTA4') 'Wrong ASTC layout'
    $hot=Snapshot $cache
    $ios=Build-Target ios
    Assert-State (!$ios.Cooked.Count -and $ios.TextureCook.cacheHit -and $ios.TextureCook.path -ceq $first.TextureCook.path -and (Snapshot $cache) -ceq $hot) 'Same format should share all outputs'
    $win=Build-Target windows
    Assert-State (($win.Cooked -join ',') -ceq 'diffuse' -and $win.TextureCook.format -ceq 'bc7' -and $win.TextureCook.decoded -eq 0 -and $win.TextureCook.encoded -eq 2) 'Expected only BC7 transcode'
    $hot=Snapshot $cache
    $again=Build-Target android
    Assert-State (!$again.Cooked.Count -and (Snapshot $cache) -ceq $hot -and (Snapshot $assets) -ceq $before) 'Switch back wrote source, metadata or derived data'
    $cfg=& $be asset texture $project assets/a.png ios rgba8 | ConvertFrom-Json
    Assert-State ($cfg.guid -ceq $identity -and $cfg.changed -and $cfg.texture.windows -ceq 'bc7') 'Unexpected identity or unrelated target change'
    $fixed=Snapshot $assets
    $null=& $be asset texture $project assets/a.png ios rgba8
    $null=& $be asset ensure $project
    $android=Build-Target android
    Assert-State (!$android.Cooked.Count -and (Snapshot $cache) -ceq $hot -and (Snapshot $assets) -ceq $fixed) 'iOS metadata invalidated Android'
    $ios=Build-Target ios
    Assert-State ($ios.TextureCook.format -ceq 'rgba8' -and !$ios.TextureCook.decoded -and !$ios.TextureCook.encoded) 'Lossless override failed'
    Set-Image '7f9591ff'
    $changed=Build-Target android
    Assert-State ($changed.TextureCook.encoded -eq 1 -and $changed.TextureCook.decoded -eq 1 -and $changed.Reused.Count -eq 2) 'Unmodified slice was recooked'
    $digest=$changed.TextureCook.sha256
    [IO.File]::WriteAllText($changed.TextureCook.path,'corrupt')
    $repaired=Build-Target android
    Assert-State ($repaired.TextureCook.sha256 -ceq $digest -and !$repaired.TextureCook.encoded) 'Corrupt container was not repaired from valid blocks'
    $argsMap=@{Texture="$assets/a.png";Platform='windows';Cache="$cache/textures";OutFile="$project/standalone.betex";PassThru=$true}
    $null=& "$PSScriptRoot/cook-texture.ps1" @argsMap
    $stamp=[IO.File]::GetLastWriteTimeUtc($argsMap.OutFile)
    $hit=& "$PSScriptRoot/cook-texture.ps1" @argsMap
    Assert-State ($hit.cacheHit -and !$hit.written -and [IO.File]::GetLastWriteTimeUtc($argsMap.OutFile) -eq $stamp) 'Identical output rewritten'
    $rejected=0
    try{& $be asset texture $project assets/a.png ios bc7 | Out-Null}catch{$rejected++}
    try{& "$PSScriptRoot/update-player.ps1" -Texture -ValidatePayload $astc}catch{$rejected++}
    try{& "$PSScriptRoot/update-player.ps1" -Texture -EmbeddedPlatform windows -ValidatePayload $astc}catch{$rejected++}
    Assert-State ($rejected -eq 3) 'Invalid codec or wire format accepted'
    [ordered]@{ok=$true;sequence='android,ios,windows,android';extraMeta=$ExtraMeta;metaRewrites=0;changedSlices=1;rejected=$rejected}|ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
