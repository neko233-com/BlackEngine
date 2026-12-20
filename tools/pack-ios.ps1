#requires -Version 7.5
# Export only; archive.ps1 signs on the Mac.
param(
    [string]$Entry = "$PSScriptRoot/../src/PlayerGeometry.wang",
    [string]$OutFile = "$PSScriptRoot/../dist/ios/BlackEngine-iOS.zip",
    [string]$UpdateUrl,
    [string]$PublicKey,
    [string]$BaseTexture,
    [string]$BaseAudio,
    [string]$AssetGroup,
    [switch]$Bundle,
    [ValidateRange(240,8192)][int]$Width=1920,
    [ValidateRange(240,8192)][int]$Height=1080,
    [string]$IconDir="$PSScriptRoot/../assets/branding/default",
    [string]$BaseScene,
    [System.Collections.IDictionary]$Identity,
    [switch]$Game,
    [switch]$Sprites,
    [string]$MainScene,
    [int[]]$GamepadMap,
    [string]$Project,
    [string]$PostDigest,
    [ValidateSet('Auto','Required','Off')][string]$WebFallback='Auto'
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/player-boundary.ps1"
foreach ($path in $Entry,$BaseScene,$MainScene,$BaseTexture,$BaseAudio,$PublicKey,"$IconDir/apple-1024.png") {
    Assert-BePlayerInput $path
}
$postVolume = $null
$postStart = $null
if ($PSBoundParameters.ContainsKey('Project') -or $PSBoundParameters.ContainsKey('PostDigest')) {
    if (!$Game -or !$Project) { throw 'iOS Post Processing requires -Game and -Project' }
    $postVolume = & "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$postStart)
    if ($PSBoundParameters.ContainsKey('PostDigest') -and $PostDigest -cne [string]$postStart) {
        throw 'Post Processing changed during staging. Rebuild the player.'
    }
}
if ($AssetGroup -and (!$Bundle -or $AssetGroup -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z')) {
    throw 'AssetGroup requires -Bundle and a valid package ID'
}
if ($Bundle -and (!$UpdateUrl -or !$PublicKey)) { throw 'BE4 requires an HTTPS URL and SPKI key' }
. "$PSScriptRoot/wang.ps1"
if ($PSBoundParameters.ContainsKey('GamepadMap') -and !$Game) { throw 'GamepadMap requires -Game' }
$GamepadMap = & "$PSScriptRoot/gamepad-map.ps1" -Map $GamepadMap
if ($Game -and !$BaseScene) { throw 'Project gameplay requires BaseScene' }
if ([bool]$Game -ne [bool]$Identity) { throw 'iOS project gameplay requires project identity' }
if ($Game) {
    $app = & "$PSScriptRoot/player-identity.ps1" -Identity $Identity
    if ($app.title -match '\$[({]') { throw 'iOS display name cannot contain build setting substitutions' }
} else {
    $app = [ordered]@{applicationId='com.neko233.blackengine.player';version='0.3.0';build=1;title='BlackEngine'}
}
if ($Sprites -and (!$Game -or !$BaseTexture)) { throw 'Sprites requires Game and BaseTexture' }
# A non-default group remains the startup scene. The separately cooked
# project main mesh is an asset only; never use it to mask an invalid base.
$mainData = $null
if ($PSBoundParameters.ContainsKey('MainScene')) {
    $mainData = & "$PSScriptRoot/read-main-mesh.ps1" -BaseScene $BaseScene -MainScene $MainScene
}
$wang = Get-Wang
$cppEmitter = Test-BeWangCppEmitter $wang
$embedGame = $Game -and $Sprites -and !$cppEmitter
if (!$cppEmitter -and !$embedGame) {
    throw "Current Wang compiler lacks --emit-cpp; iOS packaging requires a C++ emitter or a sprites project with wang-embed (set WANG_EXE / BE_WANG_EMBED_LIB)."
}
$dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if (!$dest.EndsWith('.zip')) { throw 'Expected a .zip destination' }
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
$temp = [IO.Directory]::CreateTempSubdirectory('be-ios-').FullName
$zip = "$dest.$([guid]::NewGuid()).tmp"
try {
    $player = [IO.Directory]::CreateDirectory("$temp/Player").FullName
    if ($BaseAudio) {
        Copy-Item -LiteralPath $BaseAudio -Destination "$player/default.beaudio"
        & "$PSScriptRoot/update-player.ps1" -Audio -ValidatePayload ([IO.File]::ReadAllBytes("$player/default.beaudio"))
    }
    $depth = 1
    if ($BaseTexture) {
        Copy-Item -LiteralPath $BaseTexture -Destination "$player/default.betex"
        & "$PSScriptRoot/update-player.ps1" -Texture -Sprites:$Sprites -ValidatePayload ([IO.File]::ReadAllBytes("$player/default.betex")) -LayerCount ([ref]$depth)
    }
    if ($null -ne $mainData) { [IO.File]::WriteAllBytes("$player/main.bemesh",$mainData) }
    $sceneHash = ''
    if ($PSBoundParameters.ContainsKey('BaseScene')) {
        $mesh = Get-Item -LiteralPath $BaseScene
        if ($mesh.PSIsContainer -or $mesh.Length -gt 8650836) { throw 'Invalid embedded BE2 size' }
        $bytes = [IO.File]::ReadAllBytes($mesh.FullName)
        $required = 0
        & "$PSScriptRoot/update-player.ps1" -Scene -ValidatePayload $bytes -LayerCount ([ref]$required)
        if ($required -gt $depth -or ($required -gt 1 -and $UpdateUrl -and !$Bundle)) { throw 'Missing or incompatible embedded BE2 texture layers' }
        [IO.File]::WriteAllBytes("$player/default.bemesh",$bytes)
        $sceneHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
    }
    $scope = if ($Game) { $app.applicationId } else { '' }
    ('enum SceneBuild { static let sha256 = "' + $sceneHash + '"; static let applicationID = "' + $scope + '" }') | Set-Content "$player/SceneBuild.swift"
    "let beGamepadMap: [Int32] = [$($GamepadMap -join ',')]" | Add-Content "$player/SceneBuild.swift"
    foreach ($name in 'archive.ps1','project.yml','SignatureProbe.swift','GamepadProbe.swift') { Copy-Item -LiteralPath "$PSScriptRoot/ios/$name" -Destination $temp }
    $catalog = "$player/Assets.xcassets"
    $set = [IO.Directory]::CreateDirectory("$catalog/AppIcon.appiconset").FullName
    '{"info":{"version":1,"author":"xcode"}}' | Set-Content -LiteralPath "$catalog/Contents.json"
    '{"images":[{"filename":"AppIcon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"version":1,"author":"xcode"}}' | Set-Content -LiteralPath "$set/Contents.json"
    Copy-Item -LiteralPath "$IconDir/apple-1024.png" -Destination "$set/AppIcon.png"
    $spec = [IO.File]::ReadAllText("$temp/project.yml")
    if ($Game) {
        Copy-Item -LiteralPath "$PSScriptRoot/ios/GameController.plist" -Destination $temp
        $base = '        GENERATE_INFOPLIST_FILE: YES'
        if (!$spec.Contains($base)) { throw 'Missing iOS Info.plist generation' }
        $spec = $spec.Replace($base,$base+[Environment]::NewLine+'        INFOPLIST_FILE: GameController.plist')
    }
    if ($Height -gt $Width) {
        $spec = $spec.Replace('UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight','UIInterfaceOrientationPortrait')
    }
    # One quoted scalar per key. A display name is not a YAML fragment, path or target name.
    $properties = [ordered]@{
        PRODUCT_BUNDLE_IDENTIFIER = $app.applicationId
        MARKETING_VERSION = $app.version
        CURRENT_PROJECT_VERSION = [string]$app.build
        INFOPLIST_KEY_CFBundleDisplayName = $app.title
    }
    foreach ($field in $properties.Keys) {
        $pattern = [regex]::new("(?m)^        ${field}: [^\r\n]+")
        if ($pattern.Matches($spec).Count -ne 1) { throw "Expected exactly one iOS build setting: $field" }
        $value = [Text.Json.JsonSerializer]::Serialize([string]$properties[$field], [string])
        $spec = $pattern.Replace($spec,[Text.RegularExpressions.MatchEvaluator]{ param($match) "        ${field}: $value" })
    }
    $app | ConvertTo-Json | Set-Content -LiteralPath "$temp/player-identity.json" -Encoding utf8NoBOM
    foreach ($name in 'Player.metal','Player.swift','PlayerUI.swift','PadState.swift','AppleGamepad.swift','PlayerAudio.swift','Behavior.swift','Feed.swift','BundleFeed.swift','UpdateSignature.swift') { Copy-Item -LiteralPath "$PSScriptRoot/ios/$name" -Destination $player }
    if ($UpdateUrl -or $PublicKey) {
        $uri = [uri]$UpdateUrl
        if (!$PublicKey -or !$uri.IsAbsoluteUri -or !$uri.Host -or $uri.Scheme -ne 'https' -or $uri.UserInfo -or $uri.Query -or $uri.Fragment) {
            throw 'Expected HTTPS base and P-256 public key'
        }
        $der = [IO.File]::ReadAllBytes((Get-Item -LiteralPath $PublicKey).FullName)
        $key = [Security.Cryptography.ECDsa]::Create()
        try {
            $n = 0
            $key.ImportSubjectPublicKeyInfo($der, [ref]$n)
            if ($n -ne $der.Length -or $key.ExportParameters($false).Curve.Oid.Value -ne '1.2.840.10045.3.1.7') { throw 'Expected P-256 SPKI' }
        } finally { $key.Dispose() }
        @{ url=$uri.AbsoluteUri; spki=[Convert]::ToBase64String($der); bundle=[bool]$Bundle; assetGroup=$AssetGroup } | ConvertTo-Json | Set-Content "$player/updates.json"
    }
    $conditions = @()
    if ($embedGame) {
        $embedLib = $env:BE_WANG_EMBED_LIB
        if (!$embedLib) {
            $candidate = Join-Path (Split-Path (Split-Path $wang)) 'aarch64-apple-ios-sim/release/libwang_embed.a'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { $embedLib = $candidate }
        }
        if (!$embedLib -or !(Test-Path -LiteralPath $embedLib -PathType Leaf)) {
            throw 'BE_WANG_EMBED_LIB must point to libwang_embed.a built for iOS (wang-embed).'
        }
        Copy-Item -LiteralPath "$PSScriptRoot/ios/WangGame.swift" -Destination $player
        Copy-Item -LiteralPath "$PSScriptRoot/ios/WangEmbed.h" -Destination $player
        Copy-Item -LiteralPath $embedLib -Destination "$player/libwang_embed.a"
        & $wang build-lib "$Project/src/gameplay.wang" --format 1 --target ios -o "$player/gameplay.wanglib" | Out-Null
        if (Test-Path -LiteralPath "$Project/assets/hd/mini/manifest.json" -PathType Leaf) {
            Copy-Item -LiteralPath "$Project/assets/hd/mini" -Destination "$player/hd" -Recurse
        }
        if (Test-Path -LiteralPath "$Project/game.settings.json" -PathType Leaf) {
            Copy-Item -LiteralPath "$Project/game.settings.json" -Destination "$player/game.json"
        }
        @'
#include "WangEmbed.h"
#include <stdint.h>
int32_t BEPrepare(void);
int32_t BEGameEnabled(void);
void *BEGameCreate(void);
void BEGameDestroy(void *game);
int32_t BEGameSpeed(void *game, int32_t speed);
int32_t BEGameFrame(void *game, int32_t ticks, int32_t buttons, float *out68);
int32_t BESpritesEnabled(void);
int32_t BEGameSprites(void *game, int32_t width, int32_t height, float *out8192);
int32_t BEGameTexts(void *game, int32_t width, int32_t height, float *out, int32_t capacity);
int32_t BEGameLayout(void *game, int32_t top, int32_t bottom, int32_t left, int32_t right, int32_t capLeft, int32_t capTop, int32_t capRight, int32_t capBottom);
float *BEGeometry(int32_t *count);
void BEFree(float *ptr);
float BEYaw(int64_t elapsed);
int64_t BEStep(int64_t cursor, int64_t ticks, int64_t event, int64_t after,
               int64_t next, int64_t primary, int64_t secondary, int64_t speed);
'@ | Set-Content "$player/Bridge.h"
        $spec = $spec.Replace('    betex:
      buildPhase: resources', '    betex:
      buildPhase: resources
    wanglib:
      buildPhase: resources')
        $anchor = '        OTHER_LDFLAGS: "$(inherited) -lc++"'
        if (!$spec.Contains($anchor)) { throw 'Missing iOS linker setting' }
        $spec = $spec.Replace($anchor, '        LIBRARY_SEARCH_PATHS: "$(inherited) $(PROJECT_DIR)/Player"
        OTHER_LDFLAGS: "$(inherited) -lwang_embed -lresolv -framework Security"')
    } else {
    try { Invoke-BeProcess $wang @('build',$Entry,'--no-plugins','--emit-cpp','--mode','app','-o',$player) 600 }
    catch { throw "Wang AOT export failed: $_" }
    $units = @(Get-ChildItem $player -Filter '*.cpp')
    if ($units.Count -ne 1) { throw 'Expected one generated player translation unit' }
    $source = Get-Content $units[0].FullName -Raw
    $start = $source.LastIndexOf('int main(int argc, char** argv)')
    if ($start -lt 0 -or !$source.Contains('fn_m0__player_geometry(') -or !$source.Contains('fn_m0__player_yaw(') -or !$source.Contains('fn_m0__player_step(')) { throw 'Unsupported Wang ABI' }
    @'
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
int32_t BEPrepare(void);
int32_t BEGameEnabled(void);
void *BEGameCreate(void);
void BEGameDestroy(void *game);
int32_t BEGameSpeed(void *game, int32_t speed);
int32_t BEGameFrame(void *game, int32_t ticks, int32_t buttons, float *out68);
int32_t BESpritesEnabled(void);
int32_t BEGameSprites(void *game, int32_t width, int32_t height, float *out8192);
int32_t BEGameTexts(void *game, int32_t width, int32_t height, float *out, int32_t capacity);
int32_t BEGameLayout(void *game, int32_t top, int32_t bottom, int32_t left, int32_t right, int32_t capLeft, int32_t capTop, int32_t capRight, int32_t capBottom);
float *BEGeometry(int32_t *count);
void BEFree(float *ptr);
float BEYaw(int64_t elapsed);
int64_t BEStep(int64_t cursor, int64_t ticks, int64_t event, int64_t after,
               int64_t next, int64_t primary, int64_t secondary, int64_t speed);
#ifdef __cplusplus
}
#endif
'@ | Set-Content "$player/Bridge.h"
    $bridge = @'
#include "Bridge.h"
int32_t BEPrepare(void) {
    try {
        w_register_interfaces();
        w_register_readonly_fields();
        w_init_globals();
        return 1;
    } catch (...) { return 0; }
}
float *BEGeometry(int32_t *count) {
    *count = 0;
    try {
        if (!BEPrepare()) return nullptr;
        auto geometry = fn_m0__player_geometry({});
        if (!geometry.arr || geometry.arr->size() > 2162709) return nullptr;
        for (const auto &v : *geometry.arr) if (!v.is_number()) return nullptr;
        auto ptr = static_cast<float *>(std::malloc(geometry.arr->size()*sizeof(float)));
        if (!ptr) return nullptr;
        for (const auto &v : *geometry.arr) ptr[(*count)++] = v.number();
        return ptr;
    } catch (...) { return nullptr; }
}
void BEFree(float *ptr) { std::free(ptr); }
float BEYaw(int64_t elapsed) {
    try { return fn_m0__player_yaw({WValue::integer(elapsed)}).number(); }
    catch (...) { std::terminate(); }
}
int64_t BEStep(int64_t cursor, int64_t ticks, int64_t event, int64_t after,
               int64_t next, int64_t primary, int64_t secondary, int64_t speed) {
    try {
        return fn_m0__player_step({WValue::integer(cursor),WValue::integer(ticks),
            WValue::integer(event),WValue::integer(after),WValue::integer(next),
            WValue::integer(primary),WValue::integer(secondary),WValue::integer(speed)}).i;
    } catch (...) { std::terminate(); }
}
'@
    [IO.File]::WriteAllText($units[0].FullName, $source.Substring(0,$start) + $bridge)
    $conditions = @()
    if ($Game) {
        & "$PSScriptRoot/emit-game.ps1" -Unit $units[0].FullName
        if ($source.Contains('static WValue fn_m0__project_vfx_create(')) {
            & "$PSScriptRoot/emit-mobile-particles.ps1" -Unit $units[0].FullName -Bridge "$player/Bridge.h"
            Copy-Item -LiteralPath "$PSScriptRoot/ios/Particle.metal" -Destination $player
            $conditions += 'BE_PARTICLES'
        }
        if ($postVolume -and $postVolume.enabled) {
            Copy-Item -LiteralPath "$PSScriptRoot/ios/Post.swift" -Destination $player
            # Reuse the native grading math. Metal passes its texture explicitly
            # instead of accessing a global sampler like GLSL/HLSL.
            $effect = & "$PSScriptRoot/windows/post-shader.ps1" -Volume $postVolume -Backend effect
            $metal = [IO.File]::ReadAllText("$PSScriptRoot/ios/Post.metal")
            $signature = 'float4 applyVolume('
            if (!$effect.Contains($signature) -or !$metal.Contains('// POST_EFFECT')) { throw 'Invalid Metal post template' }
            $effect = $effect.Replace($signature,$signature+'SceneTexture sourceColor, ')
            [IO.File]::WriteAllText("$player/Post.metal",$metal.Replace('// POST_EFFECT',$effect))
            $conditions += 'BE_POST'
        }
        Add-Content -LiteralPath $units[0].FullName -Value 'int32_t BEGameEnabled(void) { return 1; }'
    } else {
        Add-Content -LiteralPath $units[0].FullName -Value @'

int32_t BEGameEnabled(void) { return 0; }
void *BEGameCreate(void) { return nullptr; }
void BEGameDestroy(void *) {}
int32_t BEGameSpeed(void *, int32_t) { return 0; }
int32_t BEGameFrame(void *, int32_t, int32_t, float *) { return 0; }
'@
    }
    if ($Sprites -ne (Select-String -LiteralPath $units[0].FullName -SimpleMatch '#define BE_PROJECT_SPRITES 1' -Quiet)) {
        throw 'Sprite ABI does not match the selected player'
    }
    Add-Content -LiteralPath $units[0].FullName -Value @'
#ifdef BE_PROJECT_SPRITES
int32_t BESpritesEnabled(void) { return 1; }
#else
int32_t BESpritesEnabled(void) { return 0; }
int32_t BEGameSprites(void *, int32_t, int32_t, float *) { return -1; }
#endif
'@
    Add-Content -LiteralPath $units[0].FullName -Value @'
int32_t BEGameTexts(void *, int32_t, int32_t, float *, int32_t) { return 0; }
int32_t BEGameLayout(void *, int32_t, int32_t, int32_t, int32_t, int32_t, int32_t, int32_t, int32_t) { return 0; }
'@
    if (& "$PSScriptRoot/ios/stage-fallback.ps1" -Root $temp -Spec ([ref]$spec) -Inputs $PSBoundParameters -Mode $WebFallback) {
        $conditions += 'BE_WEB_FALLBACK'
    }
    }
    if ($conditions.Count) {
        $anchor = '        SWIFT_OBJC_BRIDGING_HEADER: Player/Bridge.h'
        if (!$spec.Contains($anchor)) { throw 'Missing Swift player bridging setting' }
        $condition = '        SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited) '+($conditions -join ' ')+'"'
        $spec = $spec.Replace($anchor,$anchor+[char]10+$condition)
    }
    [IO.File]::WriteAllText("$temp/project.yml",$spec)
    Assert-BePlayerTree $temp
    [IO.Compression.ZipFile]::CreateFromDirectory($temp, $zip)
    if ($Project) {
        $postEnd = $null
        $null = & "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$postEnd)
        if ($postEnd -cne $postStart) { throw 'Post Processing changed during build. Rebuild the player.' }
    }
    [IO.File]::Move($zip,$dest,$true)
    "iOS source export (requires XcodeGen + Xcode): $dest SHA256=$((Get-FileHash $dest).Hash)"
} finally {
    [IO.File]::Delete($zip)
    $base = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath())
    $item = Get-Item -LiteralPath $temp
    if ($item.Parent.FullName -eq $base -and $item.Name.StartsWith('be-ios-') -and !$item.LinkType) {
        Remove-Item -Recurse -Force -LiteralPath $item.FullName
    }
}
