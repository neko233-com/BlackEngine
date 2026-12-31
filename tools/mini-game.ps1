#requires -Version 7.5
# Export a trusted project into a NEW local IDE folder. Never upload or invoke IDE hooks.
# -Serve (or platform devServer.enabled) rewrites remote.baseUrl to loopback, disables
# remote cache and starts the built-in CDN server for <project>/.local-cdn-server.
# Exported remote assets are synchronized into <project>/.local-cdn-server (the project CDN root).
param([Parameter(Mandatory)][string]$Project,
      [Parameter(Mandatory)][ValidateSet('wechat','douyin')][string]$Platform,
      [string]$OutDir,[string]$AppId,
      [Alias('Profile')][ValidatePattern('^[a-z][a-z0-9_-]{0,47}$')][string]$ProfileName,
      [string]$DisplayPack,
      [ValidateSet('auto','metal','webgpu','webgl2')][string]$GraphicsBackend,
      [switch]$Serve,
      [ValidateSet('profile','local','remote')][string]$Delivery,
      [string]$DeliveryUrl,
      [switch]$WriteAssetPlan = $true,
      [ValidateRange(0,65535)][int]$ServePort=0)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$moduleReport = & "$PSScriptRoot/platform-modules.ps1" -Action Activate -Project $Project -Platform $Platform | ConvertFrom-Json
if (!$moduleReport.activated -and $moduleReport.reason -ceq "disabled") { throw "Platform module disabled: $Platform" }
. "$PSScriptRoot/player-boundary.ps1"
$engine=Split-Path $PSScriptRoot
$Platform=$Platform.ToLowerInvariant()
if ($PSBoundParameters.ContainsKey('GraphicsBackend')) { $GraphicsBackend=$GraphicsBackend.ToLowerInvariant() }
function Check-Path([string]$Path) {
    $item=Get-Item -Force -LiteralPath $Path
    if ($item.LinkType) { throw "Linked mini-game input: $Path" }
    for ($dir=$item.FullName; $dir; $dir=[IO.Path]::GetDirectoryName($dir)) {
        if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) { throw "Linked mini-game path: $dir" }
    }
}
function Resolve-MiniProfile([string]$File,[string]$Platform,[hashtable]$Defaults) {
    if ([IO.Path]::Exists($File)) {
        Check-Path $File
        if ((Get-Item -LiteralPath $File).Length -gt 8192) { throw 'Oversize minigame.settings.json' }
    }
    $defaultsJson=$Defaults | ConvertTo-Json -Compress
    $raw=& node "$engine/minigame/settings.mjs" $File $Platform $defaultsJson $ProfileName 2>&1
    if ($LASTEXITCODE) { throw (($raw | Out-String).Trim()) }
    ($raw | Out-String) | ConvertFrom-Json -AsHashtable
}
function Remove-Scratch([IO.DirectoryInfo]$Dir,[string]$Parent) {
    $actual=Get-Item -LiteralPath $Dir.FullName -Force
    if ($actual.Parent.FullName -ne $Parent -or $actual.Name -cnotmatch '^be-mini-[a-zA-Z0-9.]+$' -or
        $actual.FullName -cne $Dir.FullName -or $actual.LinkType -or
        $actual.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected mini-game scratch path' }
    $actual.Delete($true)
}
function Sync-LocalCdn([string]$Source,[string]$Root) {
    if (!(Test-Path -LiteralPath $Root -PathType Container)) {
        [void][IO.Directory]::CreateDirectory($Root)
    }
    $dir=Get-Item -LiteralPath $Root -Force
    if (!$dir.PSIsContainer -or $dir.LinkType -or $dir.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Project CDN root must be a physical directory: $Root"
    }
    # Preserve hidden editor/server settings (for example .server.json); refresh served assets.
    Get-ChildItem -LiteralPath $Root -Force | Where-Object { !$_.Name.StartsWith('.') } |
        Remove-Item -Recurse -Force
    Get-ChildItem -LiteralPath $Source -Force | Where-Object { !$_.Name.StartsWith('.') } | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $Root -Recurse -Force
    }
}

$Project=(Get-Item -LiteralPath $Project -Force).FullName
Check-Path $Project
$identity=& "$PSScriptRoot/player-identity.ps1" -Project $Project -RequireGraph
$postDigest=$null
$post=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$postDigest)
$settings=& "$PSScriptRoot/read-game-settings.ps1" -Project $Project
$meta=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable -DateKind String
$defaults=@{title=$identity.title;width=$settings.width;height=$settings.height}
if ($PSBoundParameters.ContainsKey('AppId')) { $defaults.appid=$AppId }
if ($PSBoundParameters.ContainsKey('GraphicsBackend')) { $defaults.backend=$GraphicsBackend }
$config="$Project/minigame.settings.json"
$label=$Platform
if ($PSBoundParameters.ContainsKey('ProfileName')) {
    if ($ProfileName -cnotmatch '\A[a-z][a-z0-9_-]{0,47}\z') { throw 'Invalid profile name' }
    $config="$Project/config/minigame/$Platform/$ProfileName.json"
    if (![IO.File]::Exists($config)) { throw "Unknown $Platform profile: $ProfileName" }
    $label="$Platform-$ProfileName"
}
$profile=Resolve-MiniProfile $config $Platform $defaults
$assetsOnly=$Delivery -in 'local','remote'
if ($assetsOnly) {
    if ($DisplayPack) {throw 'Display packs are first-package exports'}
    $WriteAssetPlan=$false
}
if ($Delivery) {
    if ($Serve -or $ServePort) {throw 'BuildConfig does not launch a server during export'}
    $profile.devServer=$null
    if ($Delivery -ne 'profile') {
        if (($Delivery -eq 'local' -and $DeliveryUrl -cnotmatch '\Ahttp://127\.0\.0\.1:[0-9]{4,5}/\z') -or
            ($Delivery -eq 'remote' -and $DeliveryUrl -cnotmatch '\Ahttps://[A-Za-z0-9.-]+(/[A-Za-z0-9_.-]+)*/?\z')) {throw 'Invalid BuildConfig origin'}
        if (!$profile.remote) {$profile.remote=@{assets=@('atlas','audio','hd')}}
        $profile.remote.baseUrl=$DeliveryUrl.TrimEnd('/')
        $profile.remote.cache=($Delivery -eq 'remote')
        $profile.remote.manifest=$true
        $profile.remote.bundle=$true
    }
}
$AppId=$profile['appid']
$GraphicsBackend=$profile['backend']
$devServer=$profile['devServer']
$serveEnabled=[bool]$Serve -or $ServePort -gt 0 -or ($null -ne $devServer -and [bool]$devServer['enabled'])
$servePortValue=if ($ServePort -gt 0) { $ServePort } elseif ($null -ne $devServer -and $devServer['port']) { [int]$devServer['port'] } else { 6570 }
if ($serveEnabled -and $null -eq $profile['remote']) { throw 'devServer/-Serve requires platform remote assets configuration' }
$cdnRoot=Join-Path $Project $(if ($ProfileName) {".local-cdn-server-$label"} else {'.local-cdn-server'})

$build=[IO.Path]::Combine($Project,'build')
if (!$PSBoundParameters.ContainsKey('OutDir')) {
    $OutDir=Join-Path $build "$label-$([guid]::NewGuid().ToString('N'))"
}
if ([string]::IsNullOrWhiteSpace($OutDir)) { throw 'Choose a new mini-game output directory' }
$dest=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir))
if ([IO.Path]::Exists($dest)) { throw 'Choose a new mini-game output directory' }
$parent=[IO.Path]::GetDirectoryName($dest)
if ($parent -eq $build -and ![IO.Path]::Exists($build)) { $null=[IO.Directory]::CreateDirectory($build) }
Check-Path $parent
$relative=[IO.Path]::GetRelativePath($Project,$dest).Replace('\','/')
if (!$relative.StartsWith('../') -and ![IO.Path]::IsPathRooted($relative) -and !$relative.StartsWith('build/')) {
    throw 'In-project mini-game output must be under build/'
}

if ($PSBoundParameters.ContainsKey('DisplayPack')) {
    if ($Platform -cne 'wechat' -or $meta['template'] -cne 'demo3d') { throw 'Display packs require WeChat and demo3d' }
    Check-Path $DisplayPack
    $bundle=New-Item -ItemType Directory -Path (Join-Path $parent ('be-mini-'+[guid]::NewGuid().ToString('N')))
    try {
        $json=$profile | ConvertTo-Json -Compress -Depth 16
        $summary=& node "$engine/minigame/display/package.mjs" $DisplayPack $bundle.FullName $json
        if ($LASTEXITCODE) { throw 'WeChat display pack failed' }
        $result=$summary | ConvertFrom-Json -AsHashtable
        $result.output=$dest
        $result.applicationId=$identity.applicationId
        $result.profile=$ProfileName
        Check-Path $parent
        [IO.Directory]::Move($bundle.FullName,$dest)
        $result | ConvertTo-Json -Compress
    } finally {
        if ([IO.Directory]::Exists($bundle.FullName)) { Remove-Scratch $bundle $parent }
    }
    return
}
if (!$assetsOnly) {Assert-BeWasmHost (Get-Wang)}
$group=if ($settings.palette) {'night'} else {'main'}
$plan=& "$PSScriptRoot/cook-graph.ps1" -Graph "$Project/assets/game.graph.json" -Project $Project -AssetGroup $group -Platform $Platform
if ($meta['template'] -cne 'demo2d' -or $meta['gameplay'] -cnotin @('src/gameplay.wang','src/GamePlay.wang') -or
    $meta['scene'] -cne 'assets/main.scene' -or $plan.Selected.scene -cne $plan.MainScene) {
    throw 'Mini-game export requires a demo2d gameplay project using assets/main.scene'
}
$fx=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Project -Sprites
if ($fx -and $fx.enabled) { throw 'Mini-game export cannot include enabled particle emitters' }
Check-Path $plan.MainScene
Check-Path $plan.Selected.texture
if ($plan.Selected['audio']) { Check-Path $plan.Selected.audio }
$scene=& "$PSScriptRoot/read-scene.ps1" -Scene $plan.MainScene
if ($scene.nodes.Where({$_.mesh -clike '*.glb'},'First').Count) { throw 'Mini-game sprite scenes cannot reference 3D model assets' }

# The gameplay-only profile has no GPU dependencies or user project build hooks.
# Validate linked files, imports, sizes and profile parity before invoking Wang.
if (!$assetsOnly) {$before=& "$PSScriptRoot/reload-schema.ps1" -Source "$Project/src" -PackageRoot $Project}
$work=[IO.Directory]::CreateTempSubdirectory('be-mini-')
$tempRoot=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath([IO.Path]::GetTempPath()))
try {
    $stage=$work.FullName
    if (!$assetsOnly) {
        $null=[IO.Directory]::CreateDirectory("$stage/src")
        Copy-Item -LiteralPath "$engine/wang.toml" -Destination $stage
        $entry="$stage/src/PlayerGeometry.wang"
        [IO.File]::WriteAllText($entry,'@Version("1")'+[char]10+'fn main() {}'+[char]10)
        & "$PSScriptRoot/stage-game.ps1" -Project $Project -Stage $stage -Entry $entry -GameplayOnly -Speed $settings.speed
        $after=& "$PSScriptRoot/reload-schema.ps1" -Source "$stage/src/project" -PackageRoot $stage
        if ($before.Digest -cne $after.Digest -or $before.Schema -cne $after.Schema) { throw 'Gameplay changed during mini-game export' }
    }
    $texture="$stage/atlas.betex"
    foreach ($dep in $plan.Inputs.Keys) { Check-Path $dep }
    [IO.File]::Copy($plan.TextureCook.path,$texture)
    $null=& "$PSScriptRoot/update-player.ps1" -Texture -Sprites -ValidatePayload ([IO.File]::ReadAllBytes($texture))
    if ($plan.Selected['audio']) {
        [IO.File]::Copy($plan.Assets[$plan.Slots[$plan.Group].audio].Path,"$stage/audio.beaudio")
    }
    [IO.File]::Copy($plan.MainScene,"$stage/main.scene")
    # Optional cooked HD art layers (tile >= 4096) for this mini-game host.
    # The cooked pack is committed beside the project's source HD art so
    # exports stay deterministic and need no image encoder at build time.
    $hdMini="$Project/assets/hd/mini"
    $hdManifest="$hdMini/manifest.json"
    if ([bool]$profile['hd'] -and (Test-Path -LiteralPath $hdManifest -PathType Leaf)) {
        Check-Path $hdManifest
        if ((Get-Item -LiteralPath $hdManifest).Length -gt 4096) { throw 'Oversize mini-game HD manifest' }
        $manifest=Get-Content -LiteralPath $hdManifest -Raw | ConvertFrom-Json -AsHashtable -DateKind String
        if ($manifest['format'] -cne 'be.hdmini/1' -or
            $manifest['width'] -isnot [long] -or $manifest['height'] -isnot [long] -or $manifest['layers'] -isnot [long] -or
            $manifest['width'] -lt 8 -or $manifest['height'] -lt 8 -or $manifest['width'] -gt 4096 -or $manifest['height'] -gt 4096 -or
            $manifest['layers'] -lt 1 -or $manifest['layers'] -gt 64 -or
            !$manifest.Contains('files') -or @($manifest['files']).Count -ne $manifest['layers']) {
            throw 'Invalid mini-game HD manifest'
        }
        $hdStage="$stage/hd"
        $null=[IO.Directory]::CreateDirectory($hdStage)
        $index=0
        foreach ($name in @($manifest['files'])) {
            if ($name -isnot [string] -or $name -cnotmatch '^[0-9]+\.(png|jpg)$' -or $name -cnotmatch "^$index\.") {
                throw 'Invalid mini-game HD file name'
            }
            $src="$hdMini/$name"
            Check-Path $src
            $item=Get-Item -LiteralPath $src
            if ($item.PSIsContainer -or $item.Length -le 0 -or $item.Length -gt 8MB) { throw 'Invalid mini-game HD layer file' }
            Copy-Item -LiteralPath $src -Destination "$hdStage/$name"
            $index++
        }
        [IO.File]::Copy($hdManifest,"$hdStage/manifest.json")
    } elseif ([bool]$profile['hd'] -and (Test-Path -LiteralPath "$Project/assets/hd/hd.bin" -PathType Leaf)) {
        throw 'HD layers need a cooked mini-game pack: create assets/hd/mini/manifest.json (be.hdmini/1 PNG/JPEG layers) first'
    }
    $options=[ordered]@{platform=$Platform;backend=$GraphicsBackend;appid=$AppId;title=$profile['title'];width=$profile['width'];height=$profile['height'];post=$post}
    foreach ($key in 'orientation','showStatusBar','resizable','networkTimeout','projectConfig','ui','remote','subpackages','hdResidentLayers') {
        $value=$profile[$key]
        if ($null -ne $value) { $options[$key]=$value }
    }
    if ($profile['hd'] -eq $false) { $options['hd']=$false }
    if ($serveEnabled) { $options['devServer']=@{enabled=$true;port=$servePortValue} }
    $assetPlanFile=Join-Path $Project 'assets/asset-plan.json'
    if ($ProfileName) { $assetPlanFile=Join-Path $Project "assets/asset-plan.$label.json" }
    $assetGraphFile=Join-Path $Project 'assets/asset-plan.graph.json'
    if (Test-Path -LiteralPath $assetGraphFile -PathType Leaf) {
        Check-Path $assetGraphFile
        if ((Get-Item -LiteralPath $assetGraphFile).Length -gt 1048576) { throw 'Oversize asset-plan.graph.json' }
        $options['assetPlanGraph']=Get-Content -LiteralPath $assetGraphFile -Raw | ConvertFrom-Json -AsHashtable -Depth 32
    }
    if (!$WriteAssetPlan -and (Test-Path -LiteralPath $assetPlanFile -PathType Leaf)) {
        Check-Path $assetPlanFile
        if ((Get-Item -LiteralPath $assetPlanFile).Length -gt 1048576) { throw 'Oversize asset-plan.json' }
        $options['assetPlan']=Get-Content -LiteralPath $assetPlanFile -Raw | ConvertFrom-Json -AsHashtable -Depth 32
    }
    [IO.File]::WriteAllText("$stage/export.json",($options | ConvertTo-Json -Compress -Depth 16))
    if (!$assetsOnly) {
        $logger=& "$PSScriptRoot/read-logger-settings.ps1" -Project $Project
        $compile=& "$engine/web/compile-game.ps1" -DebugConsole:$logger.DebugConsole -LoggerMask $logger.mask -Wang (Get-Wang) -Stage $stage -Entry $entry -Sprites -MiniGame -Width $profile.width -Height $profile.height
        if ($LASTEXITCODE) { throw "Mini-game compile failed: $compile" }
    }
    Check-Path $parent
    $bundle=New-Item -ItemType Directory -Path (Join-Path $parent ('be-mini-'+[guid]::NewGuid().ToString('N')))
    try {
        $generatedPlan=Join-Path $stage 'generated-asset-plan.json'
        $summary=if ($assetsOnly) {
            & node "$engine/minigame/package.mjs" --assets-only $stage $bundle.FullName
        } elseif ($WriteAssetPlan) {
            & node "$engine/minigame/package.mjs" --write-plan $stage $bundle.FullName $generatedPlan
        } else {
            & node "$engine/minigame/package.mjs" $stage $bundle.FullName
        }
        if ($LASTEXITCODE) { throw 'Mini-game assembly failed' }
        $result=$summary | ConvertFrom-Json -AsHashtable
        if ($result.backend -cne $GraphicsBackend) { throw "Expected mini-game graphics policy $GraphicsBackend" }
        $result.output=$dest
        $result.applicationId=$identity.applicationId
        if ($ProfileName) { $result.profile=$ProfileName }
        $report=$result | ConvertTo-Json -Compress
        $finalDigest=$null
        $null=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$finalDigest)
        if ($finalDigest -cne $postDigest) { throw 'assets/post.json changed during mini-game export' }
        Assert-BePlayerTree $bundle.FullName -NoSources
        [IO.Directory]::Move($bundle.FullName,$dest)
        if ($WriteAssetPlan) {
            $assetsDir=Split-Path -Parent $assetPlanFile
            if (Test-Path -LiteralPath $assetsDir) { Check-Path $assetsDir }
            if (Test-Path -LiteralPath $assetPlanFile -PathType Leaf) { Check-Path $assetPlanFile }
            [IO.File]::WriteAllText($assetPlanFile,[IO.File]::ReadAllText($generatedPlan))
        }
        $remoteDir=Join-Path $dest 'remote'
        if (!$Delivery -and (Test-Path -LiteralPath $remoteDir -PathType Container)) {
            Sync-LocalCdn $remoteDir $cdnRoot
        }
        if ($serveEnabled -and !(Test-Path -LiteralPath $remoteDir -PathType Container)) {
            throw 'devServer/-Serve requires exported remote/ assets'
        }
        $report
        if ($serveEnabled) {
            $url="http://127.0.0.1:$servePortValue/"
            Write-Host ''
            Write-Host "Serving project CDN root for local CDN checks: $url ($cdnRoot)"
            Write-Host 'Set remote.baseUrl to this URL and disable domain validation in WeChat devtools. Ctrl+C stops the server.'
            & "$PSScriptRoot/hot-server.ps1" -Root $cdnRoot -Port $servePortValue -Mode cdn
        }
    } finally {
        if ([IO.Directory]::Exists($bundle.FullName)) { Remove-Scratch $bundle $parent }
    }
} finally { Remove-Scratch $work $tempRoot }
