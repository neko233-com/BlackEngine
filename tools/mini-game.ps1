#requires -Version 7.5
# Export a trusted project into a NEW local IDE folder. Never upload or invoke IDE hooks.
param([Parameter(Mandatory)][string]$Project,
      [Parameter(Mandatory)][ValidateSet('wechat','douyin')][string]$Platform,
      [string]$OutDir,[string]$AppId,
      [ValidateSet('auto','webgpu','webgl2')][string]$GraphicsBackend)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/player-boundary.ps1"
$engine=Split-Path $PSScriptRoot
$Platform=$Platform.ToLowerInvariant()
if (!$GraphicsBackend) { $GraphicsBackend=($Platform -eq 'wechat') ? 'auto' : 'webgpu' }
$GraphicsBackend=$GraphicsBackend.ToLowerInvariant()
if ($Platform -eq 'douyin' -and $GraphicsBackend -ne 'webgpu') { throw 'Douyin requires WebGPU' }
function Check-Path([string]$Path) {
    $item=Get-Item -Force -LiteralPath $Path
    if ($item.LinkType) { throw "Linked mini-game input: $Path" }
    for ($dir=$item.FullName; $dir; $dir=[IO.Path]::GetDirectoryName($dir)) {
        if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) { throw "Linked mini-game path: $dir" }
    }
}
function Check-Id([string]$Key,[string]$Value) {
    $pattern=if ($Key -ceq 'wechat') { '\Awx[0-9a-f]{16}\z' } else { '\Att[A-Za-z0-9]{16,32}\z' }
    if ($Value -cnotmatch $pattern) { throw "Invalid $Key mini-game AppId" }
}
function Read-Ids([string]$File) {
    $ids=@{}
    if ([IO.Path]::Exists($File)) {
        Check-Path $File
        if ((Get-Item -LiteralPath $File).Length -gt 1024) { throw 'Oversize minigame.settings.json' }
        $json=[Text.Json.JsonDocument]::Parse([ReadOnlyMemory[byte]][IO.File]::ReadAllBytes($File))
        try {
            foreach ($p in $json.RootElement.EnumerateObject()) {
                if ($p.Name -cnotin 'wechat','douyin' -or $ids.ContainsKey($p.Name)) {
                    throw 'Unexpected or duplicate mini-game platform'
                }
                Check-Id $p.Name $p.Value.GetString()
                $ids.Add($p.Name,$p.Value.GetString())
            }
        } finally { $json.Dispose() }
    }
    $ids
}
function Remove-Scratch([IO.DirectoryInfo]$Dir,[string]$Parent) {
    $actual=Get-Item -LiteralPath $Dir.FullName -Force
    if ($actual.Parent.FullName -ne $Parent -or $actual.Name -cnotmatch '^be-mini-[a-zA-Z0-9.]+$' -or
        $actual.FullName -cne $Dir.FullName -or $actual.LinkType -or
        $actual.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected mini-game scratch path' }
    $actual.Delete($true)
}

$Project=(Get-Item -LiteralPath $Project -Force).FullName
Check-Path $Project
$identity=& "$PSScriptRoot/player-identity.ps1" -Project $Project -RequireGraph
$postDigest=$null
$post=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$postDigest)
$settings=& "$PSScriptRoot/read-game-settings.ps1" -Project $Project
$group=if ($settings.palette) {'night'} else {'main'}
$plan=& "$PSScriptRoot/project-graph.ps1" -Project $Project -AssetGroup $group
$meta=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable -DateKind String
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
$ids=Read-Ids "$Project/minigame.settings.json"
if ($PSBoundParameters.ContainsKey('AppId')) {
    Check-Id $Platform $AppId
    if ($ids[$Platform] -and $ids[$Platform] -cne $AppId) { throw 'AppId conflicts with minigame.settings.json' }
} else { $AppId=$ids[$Platform] }

$build=[IO.Path]::Combine($Project,'build')
if (!$PSBoundParameters.ContainsKey('OutDir')) {
    $OutDir=Join-Path $build "$Platform-$([guid]::NewGuid().ToString('N'))"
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

# The gameplay-only profile has no GPU dependencies or user project build hooks.
# Validate linked files, imports, sizes and profile parity before invoking Wang.
$before=& "$PSScriptRoot/reload-schema.ps1" -Source "$Project/src" -PackageRoot $Project
$work=[IO.Directory]::CreateTempSubdirectory('be-mini-')
$tempRoot=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath([IO.Path]::GetTempPath()))
try {
    $stage=$work.FullName
    $null=[IO.Directory]::CreateDirectory("$stage/src")
    Copy-Item -LiteralPath "$engine/wang.toml" -Destination $stage
    $entry="$stage/src/PlayerGeometry.wang"
    [IO.File]::WriteAllText($entry,'@version("1")'+[char]10+'fn main() {}'+[char]10)
    & "$PSScriptRoot/stage-game.ps1" -Project $Project -Stage $stage -Entry $entry -GameplayOnly -Speed $settings.speed
    $after=& "$PSScriptRoot/reload-schema.ps1" -Source "$stage/src/project" -PackageRoot $stage
    if ($before.Digest -cne $after.Digest -or $before.Schema -cne $after.Schema) { throw 'Gameplay changed during mini-game export' }
    $texture="$stage/atlas.betex"
    $null=& "$PSScriptRoot/cook-texture.ps1" -Texture $plan.Selected.texture -OutFile $texture
    $null=& "$PSScriptRoot/update-player.ps1" -Texture -Sprites -ValidatePayload ([IO.File]::ReadAllBytes($texture))
    if ($plan.Selected['audio']) {
        $deps=@()
        $null=& "$PSScriptRoot/cook-audio.ps1" -Audio $plan.Selected.audio -OutFile "$stage/audio.beaudio" -Dependencies ([ref]$deps)
        foreach ($dep in $deps) { Check-Path $dep }
    }
    [IO.File]::Copy($plan.MainScene,"$stage/main.scene")
    # Optional cooked HD art layers (tile >= 4096) for this mini-game host.
    # The cooked pack is committed beside the project's source HD art so
    # exports stay deterministic and need no image encoder at build time.
    $hdMini="$Project/assets/hd/mini"
    $hdManifest="$hdMini/manifest.json"
    if (Test-Path -LiteralPath $hdManifest -PathType Leaf) {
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
    } elseif (Test-Path -LiteralPath "$Project/assets/hd/hd.bin" -PathType Leaf) {
        throw 'HD layers need a cooked mini-game pack: create assets/hd/mini/manifest.json (be.hdmini/1 PNG/JPEG layers) first'
    }
    $options=[ordered]@{platform=$Platform;backend=$GraphicsBackend;appid=$AppId;title=$identity.title;width=$settings.width;height=$settings.height;post=$post}
    [IO.File]::WriteAllText("$stage/export.json",($options | ConvertTo-Json -Compress))
    $compile=& "$engine/web/compile-game.ps1" -Wang (Get-Wang -CppEmitter) -Stage $stage -Entry $entry -Sprites -MiniGame
    if ($LASTEXITCODE) { throw "Mini-game compile failed: $compile" }
    Check-Path $parent
    $bundle=New-Item -ItemType Directory -Path (Join-Path $parent ('be-mini-'+[guid]::NewGuid().ToString('N')))
    try {
        $summary=& node "$engine/minigame/package.mjs" $stage $bundle.FullName
        if ($LASTEXITCODE) { throw 'Mini-game assembly failed' }
        $result=$summary | ConvertFrom-Json -AsHashtable
        if ($result.backend -cne $GraphicsBackend) { throw "Expected mini-game graphics policy $GraphicsBackend" }
        $result.output=$dest
        $result.applicationId=$identity.applicationId
        $report=$result | ConvertTo-Json -Compress
        $finalDigest=$null
        $null=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$finalDigest)
        if ($finalDigest -cne $postDigest) { throw 'assets/post.json changed during mini-game export' }
        Assert-BePlayerTree $bundle.FullName
        [IO.Directory]::Move($bundle.FullName,$dest)
        $report
    } finally {
        if ([IO.Directory]::Exists($bundle.FullName)) { Remove-Scratch $bundle $parent }
    }
} finally { Remove-Scratch $work $tempRoot }
