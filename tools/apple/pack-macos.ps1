#requires -Version 7.7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Entry,
    [Parameter(Mandatory)][string]$OutDir,
    [Parameter(Mandatory)][string]$BaseScene,
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$ModuleDirectory,
    [string]$BaseTexture,
    [string]$BaseAudio,
    [string]$MainScene,
    [Parameter(Mandatory)][System.Collections.IDictionary]$Identity,
    [ValidateRange(240,8192)][int]$Width=1920,
    [ValidateRange(240,8192)][int]$Height=1080,
    [switch]$Game,
    [switch]$FollowDisplay,
    [int[]]$KeyboardMap,
    [int[]]$GamepadMap,
    [string]$PresentationUrl,
    [string]$PresentationPublicKey,
    [string]$PresentationChannel,
    [string]$SignedCodeUrl,
    [string]$SignedCodePublicKey,
    [string]$SignedCodeChannel,
    [long]$SignedCodeMinimumEpoch
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if(!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne [Runtime.InteropServices.Architecture]::Arm64 -or
   [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne [Runtime.InteropServices.Architecture]::Arm64){
    throw 'macOS Metal Player packaging requires a native Apple Silicon arm64 host.'
}
if(!$Game){throw 'macOS Metal Player packaging requires a gameplay project.'}
if($MainScene){
    throw 'macOS Metal Player currently supports one base scene without an alternate startup mesh.'
}
. "$root/tools/player-boundary.ps1"
. "$root/tools/wang.ps1"
. "$PSScriptRoot/metal-host-lock.ps1"
$wang=Get-Wang
$compilerHash=(Get-FileHash -LiteralPath $wang -Algorithm SHA256).Hash.ToLowerInvariant()
$defaultGamepad=& "$root/tools/gamepad-map.ps1"
$selectedGamepad=& "$root/tools/gamepad-map.ps1" -Map $GamepadMap
if(($selectedGamepad -join ',') -cne ($defaultGamepad -join ',')){
    throw 'macOS Metal Player currently supports keyboard input only; restore the default gamepad bindings.'
}
$appIdentity=& "$root/tools/player-identity.ps1" -Identity $Identity

function Read-FeedKey([string]$Path,[int]$Limit){
    $file=Get-Item -LiteralPath $Path -Force
    if($file.PSIsContainer -or $file.LinkType -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
       $file.Length -lt 1 -or $file.Length -gt $Limit){throw 'Expected a regular pinned feed public key'}
    return ,([IO.File]::ReadAllBytes($file.FullName))
}
function Check-FeedUrl([string]$Url,[string]$Channel){
    $address=$null
    if($Url.Length -gt 1024 -or $Url -cmatch '[\x00-\x20\x7f\\]' -or
       ![uri]::TryCreate($Url,[UriKind]::Absolute,[ref]$address) -or $address.Scheme -cne 'https' -or
       !$address.Host -or $address.UserInfo -or $address.Query -or $address.Fragment -or
       $Channel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z'){
        throw 'Expected an HTTPS feed URL and a valid channel ID'
    }
    return $address.AbsoluteUri.TrimEnd('/')
}
$presentation=$null;$presentationKey=$null;$signedCode=$null
if($PresentationUrl -or $PresentationPublicKey -or $PresentationChannel){
    if(!$PresentationUrl -or !$PresentationPublicKey -or !$PresentationChannel){throw 'Incomplete presentation feed configuration'}
    $presentation=[ordered]@{url=(Check-FeedUrl $PresentationUrl $PresentationChannel);channel=$PresentationChannel}
    $presentationKey=Read-FeedKey $PresentationPublicKey 256
    $public=[Security.Cryptography.ECDsa]::Create()
    try{
        $read=0
        $public.ImportSubjectPublicKeyInfo($presentationKey,[ref]$read)
        if($read -ne $presentationKey.Length -or $public.ExportParameters($false).Curve.Oid.Value -cne '1.2.840.10045.3.1.7'){
            throw 'Presentation feed requires a P-256 SPKI key'
        }
        if($presentationKey.Length -ne 91 -or ![Convert]::ToHexStringLower($presentationKey).StartsWith('3059301306072a8648ce3d020106082a8648ce3d03010703420004')){
            throw 'Presentation feed requires canonical uncompressed P-256 SPKI'
        }
    }finally{$public.Dispose()}
}
if($SignedCodeUrl -or $SignedCodePublicKey -or $SignedCodeChannel -or $SignedCodeMinimumEpoch){
    if(!$SignedCodeUrl -or !$SignedCodePublicKey -or !$SignedCodeChannel -or $SignedCodeMinimumEpoch -lt 1){
        throw 'Incomplete signed code configuration'
    }
    $public=Read-FeedKey $SignedCodePublicKey 32
    if($public.Length -ne 32){throw 'Signed code feed requires a 32-byte Ed25519 public key'}
    $signedCode=[ordered]@{format='be.signed-code-player/1';url=(Check-FeedUrl $SignedCodeUrl $SignedCodeChannel)
        publicKeyHex=[Convert]::ToHexStringLower($public);applicationId=$appIdentity.applicationId
        channel=$SignedCodeChannel;minimumEpoch=$SignedCodeMinimumEpoch}
}
$projectRoot=(Get-Item -LiteralPath $Project -Force)
if(!$projectRoot.PSIsContainer -or $projectRoot.LinkType){throw 'Expected an unlinked macOS gameplay project directory'}
$projectMeta=Get-Content -LiteralPath "$($projectRoot.FullName)/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable -DateKind String
if($projectMeta.format -cne 'blackengine.project/1' -or $projectMeta.template -cne 'demo3d' -or
   $projectMeta.gameplay -cnotin 'src/gameplay.wang','src/GamePlay.wang'){
    throw 'macOS Metal Player currently requires a Demo3D Wang gameplay project.'
}
if([IO.File]::Exists("$($projectRoot.FullName)/src/Duo.wang")){throw 'macOS Metal Player does not support the Duo game entry.'}
$particles=& "$root/tools/read-particle-settings.ps1" -Project $projectRoot.FullName
$postDigest=$null
$post=& "$root/tools/read-post-settings.ps1" -Project $projectRoot.FullName -Digest ([ref]$postDigest)
if($particles -and $particles.enabled){
    throw 'macOS Metal Player does not yet support project particles.'
}
$entryFile=Get-Item -LiteralPath $Entry -Force
if($entryFile.PSIsContainer -or $entryFile.LinkType -or $entryFile.Name -cne 'MacMetalPlayer.wang' -or
   $entryFile.Directory.Name -cne 'src'){
    throw 'Expected a staged src/MacMetalPlayer.wang entry.'
}
Assert-BePlayerInput $BaseScene
$moduleSet=Read-BePlayerModules $ModuleDirectory 'macos' $appIdentity.applicationId $appIdentity.version $appIdentity.build
if(!$moduleSet.Manifest.wbcComplete){throw "macOS requires complete native-interpreter gameplay WBC: $($moduleSet.Manifest.blocked)"}

# Resolve only the checked-out package selected by editor/wang.lock. The
# renderer is part of that dependency and must not come from a dirty sibling.
$guiHost=Resolve-BeMacMetalHost -Editor "$root/editor"
$guiFile=Get-Item -LiteralPath $guiHost.Path -Force

# The dylib is accepted only from the offline exact-tag/compiler/hash receipt.
$requiresPublisher=[bool]$signedCode
if (Get-BeInstalledBundle) {
    if ($requiresPublisher) {throw 'Protected code updates require the publisher build profile'}
    $sdk=Get-BeSdkLock
    $runtimePin=Get-Content "$root/platforms/runtime.lock.json" -Raw | ConvertFrom-Json
    $library=Get-Item "$root/sdk/macos-arm64/libwang_embed.dylib"
    if ($sdk.commit -cne $runtimePin.commit -or $compilerHash -cne $sdk.assets['macos-arm64'].compilerSha256) {throw 'Unexpected macOS runtime release'}
    $embed=@{installed=$true;abiVersion=$sdk.abi;wangVersion=$sdk.version;wangTag=$sdk.tag;tagCommit=$sdk.commit
        compiler=@{path=$wang;sha256=$compilerHash}
        macosRuntime=@{path=$library.FullName;bytes=$library.Length;sha256=$runtimePin.macOS;valid=$true;publisherArchives=$false}}
} else {
    $embed=& "$PSScriptRoot/build-embed.ps1" -Action Ensure -PublisherArchives:$requiresPublisher | ConvertFrom-Json -AsHashtable -DateKind String
}
if(!$embed.installed -or !$embed.compiler -or $embed.compiler.path -cne [IO.Path]::GetFullPath($wang) -or
   $embed.compiler.sha256 -cne $compilerHash -or $embed.abiVersion -ne 2 -or !$embed.macosRuntime.valid -or
   $embed.macosRuntime.publisherArchives -ne $requiresPublisher){
    throw 'macOS Player requires the verified wang-embed Release macOS arm64 dylib built by the selected Get-Wang compiler.'
}
$runtime=Get-Item -LiteralPath $embed.macosRuntime.path -Force
if($runtime.PSIsContainer -or $runtime.LinkType -or ($runtime.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
   $runtime.Length -ne $embed.macosRuntime.bytes -or
   (Get-FileHash -LiteralPath $runtime.FullName -Algorithm SHA256).Hash.ToLowerInvariant() -cne $embed.macosRuntime.sha256){
    throw 'Pinned macOS Embed runtime changed after receipt verification.'
}
$runtimeArch=& xcrun lipo -archs $runtime.FullName
if($LASTEXITCODE -ne 0 -or $runtimeArch.Trim() -cne 'arm64'){throw "Expected an arm64-only Wang Embed dylib, got: $runtimeArch"}
if($signedCode){
    $symbols=& xcrun nm -gU $runtime.FullName
    if($LASTEXITCODE){throw 'Cannot inspect approved Wang Embed signed update exports'}
    foreach($name in '_wang_embed_enable_signed_updates','_wang_embed_apply_signed_update','_wang_embed_signed_update_epoch'){
        if(!(($symbols -join "`n") -match ('(?m)\s'+[regex]::Escape($name)+'$'))){
            throw '[blocked] the approved macOS Embed SDK lacks the protected signed update ABI'
        }
    }
}

$destination=[IO.Path]::GetFullPath($OutDir,(Get-Location).Path)
$parent=[IO.Path]::GetDirectoryName($destination)
[void][IO.Directory]::CreateDirectory($parent)
$existing=Get-Item -LiteralPath $destination -Force -ErrorAction SilentlyContinue
if($existing -and (!$existing.PSIsContainer -or $existing.LinkType -or [IO.Directory]::EnumerateFileSystemEntries($destination).GetEnumerator().MoveNext())){
    throw 'macOS Player requires a new or empty, unlinked output directory.'
}
$temp=[IO.Directory]::CreateDirectory((Join-Path $parent ('.be-macos-player-'+[guid]::NewGuid().ToString('N')))).FullName
try{
    $stageRoot=$entryFile.Directory.Parent.FullName
    $stagedGui=Join-Path $entryFile.Directory.FullName 'metal_host.wang'
    if([IO.File]::Exists($stagedGui)){throw 'Staged Metal host already exists; refusing to replace Player input.'}
    [IO.File]::Copy($guiFile.FullName,$stagedGui)
    if((Get-FileHash -LiteralPath $stagedGui -Algorithm SHA256).Hash.ToLowerInvariant() -cne
       (Get-FileHash -LiteralPath $guiFile.FullName -Algorithm SHA256).Hash.ToLowerInvariant()){
        throw 'Locked Metal host changed while staging.'
    }

    $app=Join-Path $temp 'BlackEngine.app'
    $contents=[IO.Directory]::CreateDirectory((Join-Path $app 'Contents')).FullName
    $macos=[IO.Directory]::CreateDirectory((Join-Path $contents 'MacOS')).FullName
    $resources=[IO.Directory]::CreateDirectory((Join-Path $contents 'Resources')).FullName
    $frameworks=[IO.Directory]::CreateDirectory((Join-Path $contents 'Frameworks')).FullName
    $buildOut=Join-Path $temp 'native-build'
    $configPath=Join-Path $entryFile.Directory.FullName 'MacPlayerConfig.wang'
    if([IO.File]::Exists($configPath)){throw 'Staged macOS Player config already exists.'}
    $configSource='@Version("1")'+[Environment]::NewLine+
        'pub const width: int64 = '+$Width+';'+[Environment]::NewLine+
        'pub const height: int64 = '+$Height+';'+[Environment]::NewLine
    [IO.File]::WriteAllText($configPath,$configSource,[Text.UTF8Encoding]::new($false))
    Invoke-BeProcess $wang @('check',$entryFile.FullName,'--strip-editor') 120 -SlotWaitSeconds 30 | ForEach-Object { Write-Verbose $_ }
    $built=Invoke-BeBuildBin -Wang $wang -Root $stageRoot -Entry $entryFile.FullName -OutDir $buildOut `
        -ExtraArgs @('--backend','native','--no-plugins','--strip-editor') -TimeoutSeconds 900 -SlotWaitSeconds 30 -RequireOwnership
    if((Get-FileHash -LiteralPath $wang -Algorithm SHA256).Hash.ToLowerInvariant() -cne $compilerHash){
        throw 'Wang Release compiler changed while building the macOS Player.'
    }
    $binary=Join-Path $macos 'BlackEngine'
    [IO.File]::Copy($built.Exe,$binary)
    [IO.Directory]::Delete($buildOut,$true)
    $binaryArch=& xcrun lipo -archs $binary
    if($LASTEXITCODE -ne 0 -or $binaryArch.Trim() -cne 'arm64'){
        throw "Expected an arm64-only macOS Metal Player, got: $binaryArch"
    }

    # Stripped Wang executables can be smaller than 1 MB. Require executable
    # Mach-O load commands and a valid arm64 signature, independent of size.
    $commands=& xcrun otool -l $binary | Out-String
    if($LASTEXITCODE -ne 0 -or $commands -cnotmatch '(?m)^\s*cmd LC_MAIN\s*$' -or
       $commands -cnotmatch '(?m)^\s*sectname __text\s*$'){throw 'Invalid macOS Player Mach-O executable.'}
    foreach($leaf in 'gameplay.wanglib','gameplay.pack.json','modules.json'){
        $bytes=$moduleSet.Files[$leaf]
        [IO.File]::WriteAllBytes((Join-Path $resources $leaf),$bytes)
    }
    [IO.File]::Copy((Get-Item -LiteralPath $BaseScene).FullName,(Join-Path $resources 'default.bemesh'))
    Copy-BeDesktopMedia $resources $BaseTexture $BaseAudio
    [IO.File]::Copy($runtime.FullName,(Join-Path $frameworks 'libwang_embed.dylib'))
    if($post){
        $postBytes=[IO.File]::ReadAllBytes((Join-Path $projectRoot.FullName 'assets/post.json'))
        if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($postBytes)) -cne $postDigest){
            throw 'Project post profile changed while building the macOS Player.'
        }
        [IO.File]::WriteAllBytes((Join-Path $resources 'post.json'),$postBytes)
    }
    if(($post -and $post.enabled) -or $presentation){
        $shader=& "$root/tools/windows/post-shader.ps1" -Backend metal-dynamic
        [IO.File]::WriteAllText((Join-Path $resources 'post.metal'),$shader)
    }
    if($presentation){
        [IO.File]::WriteAllBytes((Join-Path $resources 'presentation-spki.der'),$presentationKey)
    }
    $keys=& "$root/tools/keyboard-map.ps1" -Map $KeyboardMap
    $logger=& "$root/tools/read-logger-settings.ps1" -Project $Project
    $receipt=[ordered]@{
        debugConsole=$logger.DebugConsole;logMask=$logger.mask
        format='be.macos-metal-player/1';applicationId=$appIdentity.applicationId;title=$appIdentity.title
        version=$appIdentity.version;build=$appIdentity.build;platform='macos';architecture='arm64';renderer='Metal'
        frameWidth=$Width;frameHeight=$Height;followDisplay=[bool]$FollowDisplay
        wangCompiler=[ordered]@{path=[IO.Path]::GetFullPath($wang);sha256=$compilerHash}
        gui=[ordered]@{tag=$guiHost.Tag;commit=$guiHost.Commit;metalHostSha256=$guiHost.Sha256}
        embed=[ordered]@{wangVersion=$embed.wangVersion;tag=$embed.wangTag;commit=$embed.tagCommit;abi=2;sha256=$embed.macosRuntime.sha256
            publisherArchives=$embed.macosRuntime.publisherArchives}
        sceneSha256=(Get-FileHash -LiteralPath $BaseScene -Algorithm SHA256).Hash.ToLowerInvariant()
        gameplaySha256=(Get-BeSha256File (Join-Path $ModuleDirectory 'gameplay.wanglib'));keyboard=$keys
        postProfileSha256=if($postDigest){$postDigest.ToLowerInvariant()}else{''}
    }
    if($presentation){$receipt.presentation=$presentation}
    if($signedCode){$receipt.signedCode=$signedCode}
    [IO.File]::WriteAllText((Join-Path $resources 'player.json'),($receipt|ConvertTo-Json -Depth 6 -Compress),[Text.UTF8Encoding]::new($false))
    $display=[Security.SecurityElement]::Escape([string]$appIdentity.title)
    $identifier=[Security.SecurityElement]::Escape([string]$appIdentity.applicationId)
    $version=[Security.SecurityElement]::Escape([string]$appIdentity.version)
    $plist=@"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>BlackEngine</string>
  <key>CFBundleIdentifier</key><string>$identifier</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>BlackEngine</string>
  <key>CFBundleDisplayName</key><string>$display</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$($appIdentity.build)</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
"@
    [IO.File]::WriteAllText((Join-Path $contents 'Info.plist'),$plist,[Text.UTF8Encoding]::new($false))
    $null=& plutil -lint (Join-Path $contents 'Info.plist')
    if($LASTEXITCODE -ne 0){throw 'macOS Info.plist validation failed.'}
    # Sign the final app once all resources are in place. This is a local
    # ad-hoc build, independent of a developer identity or signing keychain.
    & codesign --force --sign - --timestamp=none $app
    if($LASTEXITCODE -ne 0){throw 'Cannot sign the local macOS Player.'}
    & codesign --verify --strict --deep $app
    if($LASTEXITCODE -ne 0){throw 'Invalid macOS Player code signature.'}
    $zip=Join-Path $temp 'BlackEngine-macos-arm64.zip'
    & ditto -c -k --sequesterRsrc --keepParent $app $zip
    if($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $zip -PathType Leaf)){throw 'Could not create the macOS arm64 app ZIP.'}
    $sum=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText((Join-Path $temp 'BlackEngine-macos-arm64.zip.sha256'),"$sum  BlackEngine-macos-arm64.zip`n",[Text.UTF8Encoding]::new($false))
    if([IO.Directory]::Exists($destination)){[IO.Directory]::Delete($destination,$false)}
    [IO.Directory]::Move($temp,$destination)
    "App=$destination/BlackEngine.app"
    "Zip=$destination/BlackEngine-macos-arm64.zip"
    "SHA256=$sum"
}finally{
    if([IO.Directory]::Exists($temp)){Remove-Item -LiteralPath $temp -Force -Recurse}
}
