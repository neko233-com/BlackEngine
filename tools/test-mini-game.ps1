#requires -Version 7.5
# Disposable project. No IDE login, uploads, existing exports or user projects.
param([switch]$SkipHardLinkProbe)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/mini-games/$([guid]::NewGuid().ToString('N'))").FullName
$project=Join-Path $root '小岛 Game'
$builder="$PSScriptRoot/mini-game.ps1"
$report="$root/rejected"
$rejections=0
function Refuse([scriptblock]$Action,[string]$Pattern) {
    try { $null=& $Action } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        if ([IO.Path]::Exists($report)) { throw 'Partial project published on error' }
        $script:rejections++
        return
    }
    throw "Accepted unexpected mini-game configuration: $Pattern"
}
function Reject([string]$Pattern) {
    Refuse { & $builder -Platform wechat -Project $project -OutDir $report } $Pattern
}
function Check-Export([string]$Platform,[string]$Orientation) {
    $volume=& "$PSScriptRoot/read-post-settings.ps1" -Project $project
    $info=(& $builder -Platform $Platform -Project $project) | ConvertFrom-Json
    $backend=($Platform -eq 'wechat') ? 'auto' : 'webgpu'
    if ($info.backend -cne $backend -or !$info.localOnly -or $info.platform -cne $Platform -or $info.bytes -gt 4MB -or
        [IO.Path]::GetDirectoryName($info.output) -ne [IO.Path]::Combine($project,'build')) { throw 'Invalid export report' }
    $dir=$info.output
    if ((ConvertTo-Json -InputObject $volume -Compress) -cne (ConvertTo-Json -InputObject $info.post -Compress)) {
        throw 'Exported post settings do not match the project'
    }
    if ((Test-Path -LiteralPath "$dir/webgl2.js" -PathType Leaf) -ne ($Platform -eq 'wechat') -or
        !(Test-Path -LiteralPath "$dir/webgpu.js" -PathType Leaf) -or
        (Get-Item -LiteralPath "$dir/assets/sprites.bin").Length -ne 1MB) { throw 'Missing WebGPU assets' }
    $config=Get-Content -LiteralPath "$dir/project.config.json" -Raw | ConvertFrom-Json -AsHashtable
    $game=Get-Content -LiteralPath "$dir/game.json" -Raw | ConvertFrom-Json
    if ($config.Contains('appid') -or $config.projectname -cne '小岛 Game' -or $game.deviceOrientation -cne $Orientation -or
        ($Platform -eq 'wechat' -and $config.compileType -cne 'game')) { throw 'Wrong platform configuration' }
    $checked=& node "$PSScriptRoot/../minigame/package.mjs" --inspect $dir $Platform
    if ($LASTEXITCODE -or ($checked | ConvertFrom-Json).sha256 -cne $info.sha256) { throw 'Changed export digest' }
    if ((Get-FileHash -LiteralPath "$project/assets/main.scene").Hash -cne (Get-FileHash -LiteralPath "$dir/assets/main.scene.json").Hash) {
        throw 'Missing project scene'
    }
    $null=& "$PSScriptRoot/cook-texture.ps1" -Texture "$dir/assets/sprites.png" -OutFile "$root/$Platform.betex"
    $source=if ($Orientation -eq 'portrait') {'sprites-night.png'} else {'sprites.png'}
    $null=& "$PSScriptRoot/cook-texture.ps1" -Texture "$project/assets/$source" -OutFile "$root/base.betex"
    if ((Get-FileHash -LiteralPath "$root/$Platform.betex").Hash -cne (Get-FileHash -LiteralPath "$root/base.betex").Hash) {
        throw 'Wrong sprite palette'
    }
    & node "$PSScriptRoot/../minigame/tests/inspect-export.mjs" $dir $Platform "$project/assets/player.audio.json"
    if ($LASTEXITCODE) { throw 'Mini-game package verification failed' }
    $simulation=& node "$PSScriptRoot/../minigame/tests/verify-package.mjs" --allow-wasm $dir $Platform
    if ($LASTEXITCODE) { throw 'Mini-game simulated host failed' }
    $expected=$simulation | ConvertFrom-Json
    if ($expected.postDraws -ne (($volume -and $volume.enabled) ? $expected.draws : 0)) { throw 'Unexpected post draw count' }
    $info | Add-Member -NotePropertyName expected -NotePropertyValue $expected
    $info
}
$null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project
$sourceHash=(Get-FileHash -LiteralPath "$project/src/gameplay.wang").Hash
$ids="$project/minigame.settings.json"
# Synthetic IDs only. Named profiles must never inherit the active account
# from the legacy file, nor overwrite each other's generated plans.
$profiles=[IO.Directory]::CreateDirectory("$project/config/minigame/wechat").FullName
[IO.File]::WriteAllText($ids,'{"wechat":"wx0000000000000000"}')
$plans=@{}
foreach ($name in 'first','second') {
    $appid=if ($name -eq 'first') {'wx1111111111111111'} else {'wx2222222222222222'}
    $text=@{wechat=@{title="Game $name";appid=$appid;orientation='portrait';backend='webgl2'}} | ConvertTo-Json
    [IO.File]::WriteAllText("$profiles/$name.json",$text)
    $r=& $builder -Project $project -Platform wechat -Profile $name | ConvertFrom-Json
    $config=Get-Content -LiteralPath "$($r.output)/project.config.json" -Raw | ConvertFrom-Json
    if ($r.profile -cne $name -or $config.appid -cne $appid -or $config.projectname -cne "Game $name" -or
        $r.localOnly -or $r.backend -cne 'webgl2') { throw 'Wrong named profile' }
    $plans[$name]="$project/assets/asset-plan.wechat-$name.json"
}
if (![IO.File]::Exists($plans.first) -or ![IO.File]::Exists($plans.second)) { throw 'Profile plan collision' }
Refuse { & $builder -Platform wechat -Project $project -Profile '../first' -OutDir $report } 'ProfileName|pattern'
Refuse { & $builder -Platform wechat -Project $project -Profile absent -OutDir $report } 'Unknown wechat profile'
Refuse { & $builder -Platform wechat -Project $project -Profile first -AppId 'wx2222222222222222' -OutDir $report } 'AppId conflicts'
[IO.File]::WriteAllText("$profiles/empty.json",'{}')
Refuse { & $builder -Platform wechat -Project $project -Profile empty -OutDir $report } 'exactly one wechat'
foreach ($inputText in '{"wechat":"wrong"}','{"douyin":"wrong"}','{"unknown":"other"}','{"wechat":false}',
    '{"wechat":{"extra":1}}','{"wechat":{"ui":{"touch":{"zones":[{"key":"X","x":0,"y":0,"w":1,"h":1}]}}}}',
    '{"wechat":{"subpackages":{"mainLimitMB":5}}}','{"wechat":{"subpackages":{"mode":"lazy"}}}',
    '{"wechat":"wx0123456789abcdef","wechat":"wx0123456789abcdef"}') {
    [IO.File]::WriteAllText($ids,$inputText)
    Reject 'AppId|unexpected|Unknown|Duplicate|touch zone|subpackages|GetString'
}
[IO.File]::WriteAllText($ids,('{}').PadRight(8193))
Reject 'Oversize'
[IO.File]::WriteAllText($ids,'{"wechat":{"appid":"wx0000000000000000"}}')
Refuse { & $builder -Platform wechat -Project $project -OutDir $report -AppId 'wxffffffffffffffff' } 'AppId conflicts'
[IO.File]::WriteAllText($ids,'{"wechat":{"backend":"webgl2"}}')
Refuse { & $builder -Platform wechat -Project $project -OutDir $report -GraphicsBackend auto } 'GraphicsBackend conflicts'
[IO.File]::Delete($ids)
Refuse { & $builder -Platform douyin -Project $project -AppId 'other' } 'AppId'
Refuse { & $builder -Platform douyin -Project $project -GraphicsBackend webgl2 } 'Douyin requires WebGPU'
Refuse { & $builder -Platform wechat -Project $project -OutDir "$project/assets/new" } 'under build'
Refuse { & $builder -Platform wechat -Project $project -OutDir $project } 'new mini-game output'
[IO.File]::WriteAllText("$project/assets/particles.json",'{"format":"blackengine.particles/1","enabled":true,"canvas":true,"seed":233,"count":48,"life":48,"interval":24,"x":0,"y":1000,"z":0,"rgb":"FFB84D"}')
Reject 'enabled particle'
[IO.File]::Delete("$project/assets/particles.json")
$other="$root/3D"
$null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $other
Refuse { & $builder -Platform wechat -Project $other -OutDir $report } 'demo2d'
if ($IsWindows -and !$SkipHardLinkProbe) {
    foreach ($file in 'src/gameplay.wang','assets/main.scene','assets/sprites.png','assets/player.audio.json') {
        $target="$project/$file"
        $null=New-Item -ItemType HardLink -Path "$root/alias" -Target $target
        try { Reject 'Linked' } finally {
            $bytes=if ((Get-Item -LiteralPath $target).LinkType) { [IO.File]::ReadAllBytes($target) } else { $null }
            [IO.File]::Delete("$root/alias")
            if ($null -ne $bytes) {
                [IO.File]::Delete($target)
                [IO.File]::WriteAllBytes($target,$bytes)
            }
        }
    }
}
$wx=Check-Export wechat landscape
$planFile="$project/assets/asset-plan.json"
[IO.File]::WriteAllText($planFile,'{"stale":true}')
$planned=(& $builder -Platform wechat -Project $project -WriteAssetPlan) | ConvertFrom-Json
if ($LASTEXITCODE -or $planned.sha256 -cne $wx.sha256) { throw 'WriteAssetPlan changed export digest' }
$plan=Get-Content -LiteralPath $planFile -Raw | ConvertFrom-Json -AsHashtable
if ($plan['ok'] -ne $true -or $plan['format'] -cne 'blackengine.assetplan/1' -or !$plan['bundles'] -or
    $plan['bundles'].Count -lt 1 -or $plan['assets'].Count -lt 1) { throw 'WriteAssetPlan did not regenerate asset-plan.json' }
[IO.File]::Delete($planFile)
[IO.File]::WriteAllText($ids,'{"wechat":{"showStatusBar":true,"resizable":false,"networkTimeout":{"request":10000},"subpackages":"auto","ui":{"input":"touch","touch":{"choice":"off","zones":[{"key":"K","x":0.7,"y":0.7,"w":0.15,"h":0.2,"label":"返回"}]}},"projectConfig":{"libVersion":"3.8.10","setting":{"es6":false,"enhance":true,"minified":true}}},"douyin":{"showStatusBar":false}}')
$wxProfile=Check-Export wechat landscape
$config=Get-Content -LiteralPath "$($wxProfile.output)/project.config.json" -Raw | ConvertFrom-Json -AsHashtable
$game=Get-Content -LiteralPath "$($wxProfile.output)/game.json" -Raw | ConvertFrom-Json
if ($config['libVersion'] -cne '3.8.10' -or $config['setting']['minified'] -ne $true -or !$game.showStatusBar -or
    $game.resizable -ne $false -or $game.networkTimeout.request -ne 10000 -or
    (Get-Content -LiteralPath "$($wxProfile.output)/game.js" -Raw) -notmatch '"ui":') {
    throw 'Missing configured platform profile output'
}
[IO.File]::Delete($ids)
Refuse { & $builder -Platform wechat -Project $project -OutDir $wx.output } 'new mini-game output'
$asset="$project/assets/post.json"
$volume=[ordered]@{
    format='be.post/1'; enabled=$true; brightness=13; contrast=272; saturation=181
    vignette_strength=144; vignette_radius=83; bloom_threshold=122; bloom_strength=117; tonemap=$true
}
$json=$volume | ConvertTo-Json -Compress
[IO.File]::WriteAllText($asset,$json.Replace('"brightness":13','"brightness":13,"brightness":13'))
Reject 'Invalid assets/post.json'
[IO.File]::WriteAllText($asset,$json.Replace('true','false').Replace('"contrast":272','"contrast":513'))
Refuse { & $builder -Platform douyin -Project $project -OutDir $report } 'contrast out of range'
[IO.File]::WriteAllText($asset,$json)
$wxPost=Check-Export wechat landscape
$settings=Get-Content -LiteralPath "$project/game.settings.json" -Raw | ConvertFrom-Json
$settings.palette=1
$settings.width=1080
$settings.height=1920
$settings.speed=2
[IO.File]::WriteAllText("$project/game.settings.json",($settings | ConvertTo-Json))
$ttPost=Check-Export douyin portrait
$volume.enabled=$false
[IO.File]::WriteAllText($asset,($volume | ConvertTo-Json -Compress))
$tt=Check-Export douyin portrait
# Intercept only this disposable build's assembly step to simulate a save
# between assembly and publish. A whitespace-only edit changes the digest.
Refuse {
    $nodeExe=(Get-Command node -CommandType Application | Select-Object -First 1).Source
    function node {
        & $nodeExe @args
        if ($args[0] -like '*/minigame/package.mjs') { [IO.File]::AppendAllText($asset,' ') }
    }
    & $builder -Platform douyin -Project $project -OutDir $report
} 'assets/post.json changed during mini-game export'
if (Get-ChildItem -LiteralPath $root -Filter 'be-mini-*') { throw 'Leaked mini-game staging directory' }
if ($wx.output -ceq $tt.output -or $wx.sha256 -ceq $tt.sha256 -or
    $sourceHash -cne (Get-FileHash -LiteralPath "$project/src/gameplay.wang").Hash) { throw 'Unexpected output alias or source edit' }
$result=[ordered]@{wechat=$wx;douyin=$tt;wechatPost=$wxPost;douyinPost=$ttPost;rejected=$rejections} | ConvertTo-Json -Depth 4
[IO.File]::WriteAllText("$root/results.json",$result)
$result
