#requires -Version 7.5
# Local, trusted Wang source only. Never writes to the project or dist.
using namespace System.IO
using namespace System.Security.Cryptography
param([Parameter(Mandatory)][string]$Project,
      [Parameter(Mandatory)][ValidatePattern('\A[a-z0-9][a-z0-9-]{0,47}\z')][string]$Profile,
      [Parameter(Mandatory)][ValidateRange(0,2147483647)][int]$Generation)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$tools="$root/tools"
. "$tools/wang.ps1"
function Check-Item([string]$Path,[bool]$Directory) {
    $file=Get-Item -Force -LiteralPath $Path
    if ($file.PSIsContainer -ne $Directory -or $file.Attributes -band [FileAttributes]::ReparsePoint) {
        throw "Not a regular local path: $Path"
    }
    $file.FullName
}
function Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
if ($Profile -cnotmatch '\A[a-z0-9][a-z0-9-]{0,47}\z') {throw 'Invalid profile'}
$Project=Check-Item $Project $true
$postDigest=$null
$null=& "$tools/read-post-settings.ps1" -Project $Project -Digest ([ref]$postDigest)
$id=& "$tools/player-identity.ps1" -Project $Project -RequireGraph
$settings=& "$tools/read-game-settings.ps1" -Project $Project
$gamepadMap=& "$tools/gamepad-map.ps1" -Project $Project
$meta=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json
if ($meta.template -cnotin 'demo2d','demo3d' -or $meta.gameplay -cne 'src/gameplay.wang') {
    throw 'Expected a GPU gameplay project'
}
$sprites=$meta.template -ceq 'demo2d'
$keyboardMap=& "$tools/keyboard-map.ps1" -Project $Project -Sprites:$sprites
$src=Check-Item "$Project/src" $true
$code=& "$tools/reload-schema.ps1" -Source $src -PackageRoot $Project
function Check-CurrentSource {
    # Do not publish a stale module when the user edits the local framework
    # or the game while Emscripten is compiling the staged snapshot.
    $now=& "$tools/reload-schema.ps1" -Source $src -PackageRoot $Project -DigestOnly
    if ($now.Digest -cne $code.Digest) {throw 'Sources changed during compilation'}
    $currentMap=& "$tools/gamepad-map.ps1" -Project $Project
    if (((& "$tools/gamepad-map.ps1" -Map $currentMap) -join ',') -cne $artifact.gamepad) { throw 'Gamepad bindings changed during compilation' }
    $currentKeys=& "$tools/keyboard-map.ps1" -Project $Project -Sprites:$sprites
    if (($currentKeys -join ',') -cne $artifact.keyboard) { throw 'Keyboard bindings changed during compilation' }
    $currentPost=$null
    $null=& "$tools/read-post-settings.ps1" -Project $Project -Digest ([ref]$currentPost)
    if ($currentPost -cne $postDigest) { throw 'Post Processing changed during compilation' }
}
foreach ($value in $code.Schema,$code.Digest) {
    if ($value -cnotmatch '\A[0-9a-f]{64}\z') { throw 'Invalid source fingerprint' }
}
$artifact=[ordered]@{applicationId=$id.applicationId;schema=$code.Schema;sprites=$sprites;speed=$settings.speed}
$artifact.gamepad=(& "$tools/gamepad-map.ps1" -Map $gamepadMap) -join ','
$artifact.keyboard=$keyboardMap -join ','
$artifact.post=$postDigest
$fx=& "$tools/read-particle-settings.ps1" -Project $Project -Sprites:$sprites
$artifact.particles=if ($fx -and $fx.enabled) { $fx | ConvertTo-Json -Compress } else { '' }
foreach ($base in "$root/build","$root/build/web") {
    if (![Path]::Exists($base)) { [void][Directory]::CreateDirectory($base) }
    $null=Check-Item $base $true
}
$base=Check-Item "$root/build/web" $true
$dest=Join-Path $base "dev-$Profile"
if (!$Generation) {
    if ([Path]::Exists($dest)) { throw 'Use a new profile for the initial development build' }
} else {
    $null=Check-Item $dest $true
    $null=Check-Item "$dest/site" $true
    $config=Check-Item "$dest/source.json" $false
    $expected=Get-Content -Raw -LiteralPath $config | ConvertFrom-Json -AsHashtable
    foreach ($field in $artifact.Keys) {
        if ($expected[$field] -cne $artifact[$field]) { throw "Reload requires a new profile: $field changed" }
    }
    if ($expected.profile -cnotmatch '\A[0-9a-f]{32}\z' -or
        $expected.glue -cne (Hash (Check-Item "$dest/site/gameplay.mjs" $false))) {
        throw 'Invalid preview profile'
    }
    $target=Join-Path $dest "game-$Generation.bewang"
    if ([Path]::Exists($target)) { throw 'Use a fresh generation' }
}
$work=Join-Path $base ([guid]::NewGuid().ToString('N'))
$null=New-Item -Path $work -ItemType Directory
$clock=[Diagnostics.Stopwatch]::StartNew()
try {
    Copy-Item -LiteralPath "$root/src","$root/wang.toml" -Destination $work -Recurse
    $entry="$work/src/player_geometry.wang"
    & "$tools/stage-game.ps1" -Project $Project -Stage $work -Entry $entry -Speed $settings.speed
    $stagedFx=& "$tools/read-particle-settings.ps1" -Project $Project -Sprites:$sprites
    $actual=if ($stagedFx -and $stagedFx.enabled) { $stagedFx | ConvertTo-Json -Compress } else { '' }
    if ($actual -cne $artifact.particles) { throw 'Particles changed during staging' }
    $copy=& "$tools/reload-schema.ps1" -Source "$work/src/project" -PackageRoot $work
    if ($copy.Digest -cne $code.Digest -or $copy.Schema -cne $code.Schema) {throw 'Sources changed during staging'}
    $wang=Get-Wang
    & $wang check $entry
    if ($LASTEXITCODE) {throw 'Wang check failed'}
    if (!$Generation) {
        $group=($settings.palette -eq 1) ? 'night' : ''
        $graph=& "$tools/read-graph.ps1" -Graph "$Project/assets/game.graph.json" -AssetGroup $group
        $asset=$graph.Selected
        $opts=@{BaseScene="$work/base.bemesh";BaseTexture="$work/base.betex";Width=$settings.width;Height=$settings.height
            Project=$Project;PostDigest=$postDigest;KeyboardMap=$keyboardMap}
        if ($null -ne $gamepadMap) { $opts.GamepadMap=$gamepadMap }
        & "$tools/cook-scene.ps1" -Scene $asset.scene -Tint $asset.rgb -OutFile $opts.BaseScene
        & "$tools/cook-texture.ps1" -Texture $asset.texture -OutFile $opts.BaseTexture
        if ($asset.audio) {
            $opts.BaseAudio="$work/base.beaudio"
            & "$tools/cook-audio.ps1" -Audio $asset.audio -OutFile $opts.BaseAudio
        }
        if ([File]::Exists("$Project/assets/icon.svg")) {
            $opts.IconDir="$work/icons"
            & "$tools/icon.ps1" -Svg (Check-Item "$Project/assets/icon.svg" $false) -OutDir $opts.IconDir
        }
        $site="$work/site"
        & "$tools/pack-web.ps1" -Entry $entry -HotSchema $code.Schema -Game -Identity $id -Sprites:$sprites -OutDir $site @opts
        $artifact.profile=[guid]::NewGuid().ToString('N')
        $artifact.glue=Hash "$site/gameplay.mjs"
        $artifact.digest=$code.Digest
        $json=$artifact | ConvertTo-Json -Compress
        [File]::Move("$site/game.mjs","$site/game-host.mjs")
        [File]::WriteAllText("$site/game.mjs","const expected=$json;"+[char]10+[File]::ReadAllText("$PSScriptRoot/dev-game.mjs"))
        & node --check "$site/game.mjs"
        if ($LASTEXITCODE) {throw 'Invalid local preview module'}
        [void][Directory]::CreateDirectory("$work/preview")
        [File]::WriteAllText("$work/preview/source.json",$json)
        [Directory]::Move($site,"$work/preview/site")
        Check-CurrentSource
        [Directory]::Move("$work/preview",$dest)
        "Local preview: node web/serve-reload.mjs $Profile"
    } else {
        & "$PSScriptRoot/compile-game.ps1" -Entry $entry -Wang $wang -Stage $work -HotSchema $code.Schema -Sprites:$sprites
        if ((Hash "$work/gameplay.mjs") -cne $expected.glue) {throw 'Changed Emscripten bindings require a new development profile'}
        $wasm=[File]::ReadAllBytes("$work/gameplay.wasm")
        if (!$wasm.Length -or $wasm.Length -gt 32MB) {throw 'Invalid gameplay module size'}
        $header=@('BEW1',$Generation,$artifact.applicationId,$artifact.schema,$code.Digest,$expected.glue,[int]$sprites,$settings.speed,$expected.profile) -join ':'
        [byte[]]$text=[Text.Encoding]::ASCII.GetBytes($header+[char]10)
        [byte[]]$bytes=[byte[]]::new(32+$text.Length+$wasm.Length)
        $text.CopyTo($bytes,32)
        $wasm.CopyTo($bytes,32+$text.Length)
        $hash=[SHA256]::Create()
        try { $hash.ComputeHash($bytes,32,$bytes.Length-32).CopyTo($bytes,0) }
        finally { $hash.Dispose() }
        [File]::WriteAllBytes("$work/candidate",$bytes)
        Check-CurrentSource
        [File]::Move("$work/candidate",$target)
        "Local candidate: $target"
    }
    "Generation=$Generation digest=$($code.Digest) schema=$($code.Schema) elapsedMs=$($clock.ElapsedMilliseconds)"
} finally {
    # Only the unique, freshly created engine staging directory is disposable.
    if ([Path]::GetDirectoryName($work) -ceq $base -and [Path]::GetFileName($work) -cmatch '\A[a-f0-9]{32}\z') {
        [Directory]::Delete($work,$true)
    }
}
