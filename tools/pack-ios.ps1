#requires -Version 7.5
# Export only; archive.ps1 signs on the Mac.
# iOS uses the wang-embed interpreter host exclusively. The Wang C++ emitter
# backend has been retired and is no longer part of this pipeline.
param(
    [string]$Entry = "$PSScriptRoot/../src/PlayerGeometry.wang",
    [string]$OutFile = "$PSScriptRoot/../dist/ios/BlackEngine-iOS.zip",
    [string]$UpdateUrl,
    [string]$PublicKey,
    [string]$PresentationUrl,
    [string]$PresentationPublicKey,
    [string]$PresentationChannel,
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
    [string]$ModuleDirectory,
    [string]$PostDigest
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/player-boundary.ps1"
foreach ($path in $Entry,$BaseScene,$MainScene,$BaseTexture,$BaseAudio,$PublicKey,$PresentationPublicKey,"$IconDir/apple-1024.png") {
    Assert-BePlayerInput $path
}
$presentationEnabled = [bool]($PresentationUrl -or $PresentationPublicKey -or $PresentationChannel)
if ($presentationEnabled) {
    $presentationBase = $null
    if (!$PresentationPublicKey -or $PresentationChannel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z' -or
        ![uri]::TryCreate($PresentationUrl,[UriKind]::Absolute,[ref]$presentationBase) -or
        $presentationBase.Scheme -cne 'https' -or !$presentationBase.Host -or
        $presentationBase.UserInfo -or $presentationBase.Query -or $presentationBase.Fragment) {
        throw 'iOS presentation requires an HTTPS base, P-256 SPKI key and channel'
    }
    $publisher = Get-Item -LiteralPath $PresentationPublicKey -Force
    if ($publisher.PSIsContainer -or $publisher.LinkType -or $publisher.Length -ne 91) {
        throw 'Expected a regular P-256 SPKI file for iOS presentation'
    }
    $presentationDER = [IO.File]::ReadAllBytes($publisher.FullName)
    $key = [Security.Cryptography.ECDsa]::Create()
    try {
        $read = 0
        $key.ImportSubjectPublicKeyInfo($presentationDER,[ref]$read)
        if ($read -ne $presentationDER.Length -or $key.ExportParameters($false).Curve.Oid.Value -ne '1.2.840.10045.3.1.7') {
            throw 'Expected P-256 SPKI for iOS presentation'
        }
    } finally { $key.Dispose() }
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
if (!$Game -or !$Project) {
    throw 'iOS export requires a Wang gameplay project (-Game -Project <dir>).'
}
if (!$BaseScene) { throw 'Project gameplay requires BaseScene' }
if (!$Identity) { throw 'iOS project gameplay requires project identity' }
if ($Sprites -and !$BaseTexture) { throw 'Sprites requires Game and BaseTexture' }
$template=(Get-Content -Raw -LiteralPath "$Project/blackengine.project.json" | ConvertFrom-Json).template
if ($template -cnotin 'demo2d','demo3d' -or ($template -ceq 'demo2d') -ne $Sprites.IsPresent) { throw 'iOS template and pipeline disagree' }
$gameplay = (Get-Content -Raw -LiteralPath "$Project/blackengine.project.json" | ConvertFrom-Json).gameplay
if ($gameplay -isnot [string] -or $gameplay -cnotin 'src/gameplay.wang','src/GamePlay.wang' -or !(Test-Path -LiteralPath "$Project/$gameplay" -PathType Leaf)) {
    throw "Invalid or missing Wang gameplay entry: $gameplay"
}
$app = & "$PSScriptRoot/player-identity.ps1" -Identity $Identity
if ($app.title -match '\$[({]') { throw 'iOS display name cannot contain build setting substitutions' }
# A non-default group remains the startup scene. The separately cooked
# project main mesh is an asset only; never use it to mask an invalid base.
$mainData = $null
if ($PSBoundParameters.ContainsKey('MainScene')) {
    $mainData = & "$PSScriptRoot/read-main-mesh.ps1" -BaseScene $BaseScene -MainScene $MainScene
}
if (!$ModuleDirectory) { throw 'The iOS interpreter requires the verified WBC module set from tools/player.ps1' }
$moduleSet=Read-BePlayerModules $ModuleDirectory 'ios' $app.applicationId $app.version $app.build
if (!$moduleSet.Manifest.wbcComplete) { throw "iOS requires complete interpreter code: $($moduleSet.Manifest.blocked)" }
$wang = Get-Wang
$installed=[bool](Get-BeInstalledBundle)
if ($installed) {
    $support=& "$PSScriptRoot/platform-runtime.ps1" -Target ios -Action Install
    . "$PSScriptRoot/player-host.ps1"
    $generator=Get-BeXcodeGen -Ensure
    if (!$generator) {throw 'Run be platform install ios before exporting an Xcode project'}
    $targets=foreach ($leaf in $support.entries.Keys) {
        @{triple=$leaf.Split('/')[0];library=(Join-Path $support.root $leaf);present=$true;sha256=$support.entries[$leaf].sha256}
    }
    $embed=@{installed=$true;wangVersion=$support.version;wangTag=$support.tag;tagCommit=$support.commit
        abiVersion=$support.abi;headerSha256=$support.headerSha256;targets=$targets
        compiler=@{path=$wang;sha256=(Get-BeSdkLock).assets[(Get-BeBootstrapTarget)].compilerSha256}}
} else {
    $embed=& "$PSScriptRoot/apple/build-embed.ps1" -Action Ensure | ConvertFrom-Json -AsHashtable -DateKind String
}
if(!$embed.installed -or !$embed.compiler -or $embed.compiler.path -cne [IO.Path]::GetFullPath($wang) -or
    $embed.compiler.sha256 -cne (Get-FileHash -LiteralPath $wang -Algorithm SHA256).Hash.ToLowerInvariant() -or
    $embed.abiVersion -ne 2 -or
    $embed.headerSha256 -cne (Get-FileHash -LiteralPath "$PSScriptRoot/ios/WangEmbed.h" -Algorithm SHA256).Hash.ToLowerInvariant()) {
    throw 'iOS export requires wang-embed Release built by the selected Get-Wang compiler.'
}
$deviceEmbed=@($embed.targets | Where-Object {$_.triple -ceq 'aarch64-apple-ios'})
$simulatorEmbed=@($embed.targets | Where-Object {$_.triple -ceq 'aarch64-apple-ios-sim'})
$macEmbed=@($embed.targets | Where-Object {$_.triple -ceq 'aarch64-apple-darwin'})
if($deviceEmbed.Count -ne 1 -or $simulatorEmbed.Count -ne 1 -or
    !$deviceEmbed[0].present -or !$simulatorEmbed[0].present -or (!$installed -and ($macEmbed.Count -ne 1 -or !$macEmbed[0].present))) {
    throw 'Pinned Apple arm64 wang-embed outputs are incomplete.'
}
$embedLib=[IO.Path]::GetFullPath($simulatorEmbed[0].library)
if($env:BE_WANG_EMBED_LIB) {
    $explicitEmbed=[IO.Path]::GetFullPath($env:BE_WANG_EMBED_LIB)
    if($explicitEmbed -cne $embedLib){throw 'BE_WANG_EMBED_LIB must resolve to the pinned aarch64-apple-ios-sim Release library.'}
}
if((Get-FileHash -LiteralPath $embedLib -Algorithm SHA256).Hash.ToLowerInvariant() -cne $simulatorEmbed[0].sha256) {
    throw 'Pinned iOS simulator wang-embed library hash changed.'
}
foreach($required in $deviceEmbed[0],$simulatorEmbed[0]) {
    if(!(Test-Path -LiteralPath $required.library -PathType Leaf) -or
        (Get-FileHash -LiteralPath $required.library -Algorithm SHA256).Hash.ToLowerInvariant() -cne $required.sha256) {
        throw "Pinned Apple Embed hash changed: $($required.triple)"
    }
}
$dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if (!$dest.EndsWith('.zip')) { throw 'Expected a .zip destination' }
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
$temp = [IO.Directory]::CreateTempSubdirectory('be-ios-').FullName
$zip = "$dest.$([guid]::NewGuid()).tmp.zip"
try {
    $player = [IO.Directory]::CreateDirectory("$temp/Player").FullName
    if ($BaseAudio) {
        Copy-Item -LiteralPath $BaseAudio -Destination "$player/default.beaudio"
        & "$PSScriptRoot/update-player.ps1" -Audio -ValidatePayload ([IO.File]::ReadAllBytes("$player/default.beaudio"))
    }
    $depth = 1
    if ($BaseTexture) {
        Copy-Item -LiteralPath $BaseTexture -Destination "$player/default.betex"
    } else {
        [IO.File]::WriteAllBytes("$player/default.betex",[Convert]::FromHexString('425458310100000001000000FFFFFFFF'))
    }
    & "$PSScriptRoot/update-player.ps1" -Texture -EmbeddedPlatform ios -Sprites:$Sprites -ValidatePayload ([IO.File]::ReadAllBytes("$player/default.betex")) -LayerCount ([ref]$depth)
    if ($null -ne $mainData) { [IO.File]::WriteAllBytes("$player/main.bemesh",$mainData) }
    $mesh = Get-Item -LiteralPath $BaseScene
    if ($mesh.PSIsContainer -or $mesh.Length -gt 138674680) { throw 'Invalid embedded mesh size' }
    $bytes = [IO.File]::ReadAllBytes($mesh.FullName)
    $required = 0
    & "$PSScriptRoot/update-player.ps1" -Scene -ValidatePayload $bytes -LayerCount ([ref]$required)
    if ($required -gt $depth -or ($required -gt 1 -and $UpdateUrl -and !$Bundle)) { throw 'Missing or incompatible embedded BE2 texture layers' }
    [IO.File]::WriteAllBytes("$player/default.bemesh",$bytes)
    $sceneHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
    ('enum SceneBuild { static let sha256 = "' + $sceneHash + '"; static let applicationID = "' + $app.applicationId + '" }') | Set-Content "$player/SceneBuild.swift"
    "let beGamepadMap: [Int32] = [$($GamepadMap -join ',')]" | Add-Content "$player/SceneBuild.swift"
    $exportFiles=@('archive.ps1','project.yml')
    if(!$installed){$exportFiles+=@('SignatureProbe.swift','GamepadProbe.swift')}
    foreach ($name in $exportFiles) { Copy-Item -LiteralPath "$PSScriptRoot/ios/$name" -Destination $temp }
    $catalog = "$player/Assets.xcassets"
    $set = [IO.Directory]::CreateDirectory("$catalog/AppIcon.appiconset").FullName
    '{"info":{"version":1,"author":"xcode"}}' | Set-Content -LiteralPath "$catalog/Contents.json"
    '{"images":[{"filename":"AppIcon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"version":1,"author":"xcode"}}' | Set-Content -LiteralPath "$set/Contents.json"
    Copy-Item -LiteralPath "$IconDir/apple-1024.png" -Destination "$set/AppIcon.png"
    $spec = [IO.File]::ReadAllText("$temp/project.yml")
    Copy-Item -LiteralPath "$PSScriptRoot/ios/GameController.plist" -Destination $temp
    $base = '        GENERATE_INFOPLIST_FILE: YES'
    if (!$spec.Contains($base)) { throw 'Missing iOS Info.plist generation' }
    $spec = $spec.Replace($base,$base+[Environment]::NewLine+'        INFOPLIST_FILE: GameController.plist')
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
    foreach ($name in 'Player.metal','Player.swift','MetalSubmission.swift','PlayerUI.swift','PadState.swift','AppleGamepad.swift','PlayerAudio.swift','Behavior.swift','Feed.swift','BundleFeed.swift','UpdateSignature.swift','Bem3.swift') { Copy-Item -LiteralPath "$PSScriptRoot/ios/$name" -Destination $player }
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
    Copy-Item -LiteralPath "$PSScriptRoot/ios/WangGame.swift" -Destination $player
    $logger=& "$PSScriptRoot/read-logger-settings.ps1" -Project $Project
    $logSource=[IO.File]::ReadAllText("$PSScriptRoot/ios/GameLogger.swift").Replace('var switches = 14',"var switches = $($logger.mask)")
    [IO.File]::WriteAllText("$player/GameLogger.swift",$logSource)
    if ($logger.DebugConsole) {
        Copy-Item -LiteralPath "$PSScriptRoot/ios/DebugConsole.swift" -Destination $player
        $playerSource=[IO.File]::ReadAllText("$player/Player.swift").Replace('// BE_CONSOLE_INSTALL','DebugConsole.install(on: screen)')
        [IO.File]::WriteAllText("$player/Player.swift",$playerSource)
    }
    "let beSpritePipeline: Int32 = $([int]$Sprites.IsPresent)" | Add-Content "$player/SceneBuild.swift"
    Copy-Item -LiteralPath "$PSScriptRoot/ios/WangEmbed.h","$PSScriptRoot/GeometryPages.h" -Destination $player
    $deviceEmbedDir=[IO.Directory]::CreateDirectory("$temp/Embed/ios-device").FullName
    $simulatorEmbedDir=[IO.Directory]::CreateDirectory("$temp/Embed/ios-simulator").FullName
    Copy-Item -LiteralPath $deviceEmbed[0].library -Destination "$deviceEmbedDir/libwang_embed.a"
    Copy-Item -LiteralPath $embedLib -Destination "$simulatorEmbedDir/libwang_embed.a"
    $embedReceipt=[ordered]@{format='be.ios-embed-lock/1';wangVersion=$embed.wangVersion;wangTag=$embed.wangTag
        abiVersion=$embed.abiVersion;headerSha256=$embed.headerSha256;tagCommit=$embed.tagCommit;compilerSha256=$embed.compiler.sha256
        libraries=[ordered]@{
            device=[ordered]@{triple='aarch64-apple-ios';path='Embed/ios-device/libwang_embed.a';sha256=$deviceEmbed[0].sha256}
            simulator=[ordered]@{triple='aarch64-apple-ios-sim';path='Embed/ios-simulator/libwang_embed.a';sha256=$simulatorEmbed[0].sha256}
        }}
    if (!$installed) { $embedReceipt.libraries.macos=[ordered]@{triple='aarch64-apple-darwin';sha256=$macEmbed[0].sha256} }
    [IO.File]::WriteAllText("$player/embed-release.json",($embedReceipt|ConvertTo-Json -Depth 5 -Compress),[Text.UTF8Encoding]::new($false))
    Copy-Item -LiteralPath "$PSScriptRoot/ios/embed-lock.ps1" -Destination "$temp/embed-lock.ps1"
    Copy-Item -LiteralPath "$PSScriptRoot/../editor/wang-release.json" -Destination "$temp/wang-release.json"
    # The interpreter and the manifest must refer to the same stripped bytes.
    foreach ($leaf in $moduleSet.Files.Keys) { [IO.File]::WriteAllBytes("$player/$leaf",$moduleSet.Files[$leaf]) }
    $modules = & "$PSScriptRoot/platform-modules.ps1" -Action Activate -Project $Project -Platform ios -OutDir $player | ConvertFrom-Json
    if (!$modules.activated -and $modules.reason -ceq "disabled") { throw "iOS platform module is disabled in blackengine.project.json" }
    if ($Project) {Copy-BePlayerHdLayers $Project "$player/hd"}
    if (Test-Path -LiteralPath "$Project/game.settings.json" -PathType Leaf) {
        Copy-Item -LiteralPath "$Project/game.settings.json" -Destination "$player/game.json"
    }
    @'
#include "WangEmbed.h"
#include "GeometryPages.h"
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
float BEYaw(void *game, int64_t elapsed);
int64_t BEStep(void *game, int64_t cursor, int64_t ticks, int64_t event, int64_t after,
               int64_t next, int64_t primary, int64_t secondary, int64_t speed);
'@ | Set-Content "$player/Bridge.h"
    if ($spec -cnotmatch '(?m)^    wanglib:\s*$') {
        $spec = $spec.Replace('    betex:', "    wanglib:`n      buildPhase: resources`n    betex:")
    }
    if ([regex]::Matches($spec,'(?m)^    wanglib:\r?\n      buildPhase: resources\r?$').Count -ne 1) {
        throw 'Missing or ambiguous iOS gameplay resource setting'
    }
    $anchor = '        OTHER_LDFLAGS: "$(inherited) -lc++"'
    if (!$spec.Contains($anchor)) { throw 'Missing iOS linker setting' }
    $spec = $spec.Replace($anchor, '        LIBRARY_SEARCH_PATHS[sdk=iphoneos*]: "$(inherited) $(PROJECT_DIR)/Embed/ios-device"
        LIBRARY_SEARCH_PATHS[sdk=iphonesimulator*]: "$(inherited) $(PROJECT_DIR)/Embed/ios-simulator"
        OTHER_LDFLAGS: "$(inherited) -lwang_embed -lresolv -framework Security"')
    $conditions = @()
    if ($presentationEnabled) {
        foreach ($name in 'Post.swift','PresentationFeed.swift','WangPresentation.swift') {
            Copy-Item -LiteralPath "$PSScriptRoot/ios/$name" -Destination $player
        }
        $runtime = & "$PSScriptRoot/ios/build-presentation.ps1" -OutFile "$player/presentation.wanglib" | ConvertFrom-Json
        [ordered]@{url=$presentationBase.AbsoluteUri; spki=[Convert]::ToBase64String($presentationDER);
            channel=$PresentationChannel; runtimeSha256=$runtime.sha256} | ConvertTo-Json -Compress |
            Set-Content -LiteralPath "$player/presentation.json" -Encoding utf8NoBOM
        $initial = if ($postVolume -and $postVolume.enabled) {
            @($postVolume.brightness,$postVolume.contrast,$postVolume.saturation,$postVolume.vignette_strength,
              $postVolume.vignette_radius,$postVolume.bloom_threshold,$postVolume.bloom_strength,[int]$postVolume.tonemap)
        } else { @(0,256,256,0,256,190,0,0) }
        "let beInitialGrade = WangPresentation.Grade(enabled: $(([bool]($postVolume -and $postVolume.enabled)).ToString().ToLowerInvariant()), words: [$($initial -join ',')])" |
            Add-Content -LiteralPath "$player/SceneBuild.swift" -Encoding utf8NoBOM
        $metal = & "$PSScriptRoot/ios/presentation-post.ps1"
        [IO.File]::WriteAllText("$player/Post.metal",$metal)
        $conditions += 'BE_POST','BE_PRESENTATION'
    } elseif ($postVolume -and $postVolume.enabled) {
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
    if ($conditions.Count) {
        $anchor = '        SWIFT_OBJC_BRIDGING_HEADER: Player/Bridge.h'
        if (!$spec.Contains($anchor)) { throw 'Missing Swift player bridging setting' }
        $condition = '        SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited) '+($conditions -join ' ')+'"'
        $spec = $spec.Replace($anchor,$anchor+[char]10+$condition)
    }
    if($Project -and [IO.File]::Exists("$Project/vendor/BlackEngine-Live2D/be-live2d.json")){
        . "$PSScriptRoot/live2d/mobile.ps1"
        if(New-BeLive2DMobile $Project $player){$spec=Install-BeLive2DIos $player $spec}
    }
    [IO.File]::WriteAllText("$temp/project.yml",$spec)
    if ($installed) {
        Push-Location $temp
        try {
            & $generator generate --spec project.yml | Out-Host
            if ($LASTEXITCODE -or ![IO.File]::Exists("$temp/BlackEngine.xcodeproj/project.pbxproj")) {throw 'Xcode project generation failed'}
        } finally {Pop-Location}
    }
    Assert-BePlayerTree $temp -NoSources
    [IO.Compression.ZipFile]::CreateFromDirectory($temp, $zip)
    Assert-BePublishedModules $zip $moduleSet.Manifest
    if ($Project) {
        $postEnd = $null
        $null = & "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$postEnd)
        if ($postEnd -cne $postStart) { throw 'Post Processing changed during build. Rebuild the player.' }
    }
    [IO.File]::Move($zip,$dest,$true)
    "iOS source export: $dest SHA256=$((Get-FileHash $dest).Hash)"
} finally {
    [IO.File]::Delete($zip)
    $base = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath())
    $item = Get-Item -LiteralPath $temp
    if ($item.Parent.FullName -eq $base -and $item.Name.StartsWith('be-ios-') -and !$item.LinkType) {
        Remove-Item -Recurse -Force -LiteralPath $item.FullName
    }
}
