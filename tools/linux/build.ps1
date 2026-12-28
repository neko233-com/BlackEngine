#requires -Version 7.7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutDir,[Parameter(Mandatory)][string]$BaseScene,
    [ValidateRange(240,8192)][int]$Width=1920,[ValidateRange(240,8192)][int]$Height=1080,
    [string]$BaseTexture,[string]$BaseAudio,[string]$MainScene,[string]$IconDir,
    [switch]$Game,[switch]$Sprites,[string]$Project,[string]$ModuleDirectory,
    [System.Collections.IDictionary]$Identity,[int[]]$KeyboardMap,[int[]]$GamepadMap,
    [string]$SignedCodeUrl,[string]$SignedCodePublicKey,[string]$SignedCodeChannel,[long]$SignedCodeMinimumEpoch,
    [string]$PresentationUrl,[string]$PresentationPublicKey,[string]$PresentationChannel,[switch]$FollowDisplay
)
$ErrorActionPreference='Stop'
if (!$IsLinux -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
    [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') { throw 'Linux Vulkan Player builds require a native x64 Linux host' }
if ($Sprites) { throw 'Linux Vulkan Player requires a 3D project' }
if ($GamepadMap -and (($GamepadMap -join ',') -cne ((& "$PSScriptRoot/../gamepad-map.ps1") -join ','))) {
    throw 'Linux Vulkan Player currently supports keyboard input only'
}
if ($Game -and (!$ModuleDirectory -or !$Identity -or !$Project)) { throw 'Linux project Player requires the verified project and WBC inventory' }
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/tools/player-boundary.ps1"
. "$root/tools/wang.ps1"
$presentation=$null
$presentationKey=$null
if($PresentationUrl -or $PresentationPublicKey -or $PresentationChannel){
    if(!$Game -or !$PresentationUrl -or !$PresentationPublicKey -or $PresentationChannel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z'){
        throw 'Linux presentation requires a project, HTTPS URL, public key and channel'
    }
    $endpoint=$null
    if(![uri]::TryCreate($PresentationUrl,[UriKind]::Absolute,[ref]$endpoint) -or $endpoint.Scheme -cne 'https' -or
        $endpoint.UserInfo -or $endpoint.Query -or $endpoint.Fragment -or $endpoint.HostNameType -eq [UriHostNameType]::IPv6 -or
        $PresentationUrl.Contains([char]92) -or $endpoint.AbsoluteUri.Length -gt 1024){throw 'Expected a direct HTTPS presentation URL'}
    Assert-BePlayerInput $PresentationPublicKey
    $key=Get-Item -LiteralPath $PresentationPublicKey -Force
    if($key.PSIsContainer -or $key.LinkType -or ($key.Attributes -band [IO.FileAttributes]::ReparsePoint)){
        throw 'Expected a regular P-256 SPKI public-key file'
    }
    $presentationKey=[byte[]]::new(91)
    $keyStream=[IO.File]::Open($key.FullName,'Open','Read','Read')
    try{
        if($keyStream.Length -ne $presentationKey.Length){throw 'Expected a canonical P-256 SPKI public key'}
        $keyStream.ReadExactly($presentationKey)
    }finally{$keyStream.Dispose()}
    if(![Convert]::ToHexStringLower($presentationKey).StartsWith('3059301306072a8648ce3d020106082a8648ce3d03010703420004')){
        throw 'Expected an uncompressed P-256 SPKI public key'
    }
    $public=[Security.Cryptography.ECDsa]::Create()
    try{
        $used=0
        $public.ImportSubjectPublicKeyInfo($presentationKey,[ref]$used)
        if($used -ne $presentationKey.Length){throw 'Expected exactly one presentation public key'}
    }finally{$public.Dispose()}
    $presentation=[ordered]@{url=$endpoint.AbsoluteUri.TrimEnd('/');channel=$PresentationChannel;applicationId=$Identity.applicationId}
}
$signedCode=$null
$protected=$PSBoundParameters.ContainsKey('SignedCodeUrl') -or $PSBoundParameters.ContainsKey('SignedCodePublicKey') -or
    $PSBoundParameters.ContainsKey('SignedCodeChannel') -or $PSBoundParameters.ContainsKey('SignedCodeMinimumEpoch')
if($protected){
    if(!$Game -or !$SignedCodeUrl -or !$SignedCodePublicKey -or $SignedCodeChannel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z' -or
        $SignedCodeMinimumEpoch -lt 1){throw 'Signed Linux gameplay requires a project, URL, public key, channel and minimum epoch'}
    $endpoint=$null
    if(![uri]::TryCreate($SignedCodeUrl,[UriKind]::Absolute,[ref]$endpoint) -or $endpoint.Scheme -cne 'https' -or
        $endpoint.UserInfo -or $endpoint.Query -or $endpoint.Fragment -or $endpoint.HostNameType -eq [UriHostNameType]::IPv6 -or
        $SignedCodeUrl.Contains([char]92) -or $endpoint.AbsoluteUri.Length -gt 2048){throw 'Expected a direct HTTPS signed WBC endpoint'}
    Assert-BePlayerInput $SignedCodePublicKey
    $key=Get-Item -LiteralPath $SignedCodePublicKey -Force
    if($key.PSIsContainer -or $key.LinkType -or ($key.Attributes -band [IO.FileAttributes]::ReparsePoint)){
        throw 'Expected a regular Ed25519 public-key file'
    }
    $keyStream=[IO.File]::Open($key.FullName,'Open','Read','Read')
    $raw=[byte[]]::new(32)
    try{
        if($keyStream.Length -ne 32){throw 'Expected exactly 32 bytes of raw Ed25519 public key'}
        $keyStream.ReadExactly($raw)
    }finally{$keyStream.Dispose()}
    $signedCode=[ordered]@{format='be.signed-code-player/1';url=$endpoint.AbsoluteUri;
        publicKeyHex=[Convert]::ToHexStringLower($raw);applicationId=$Identity.applicationId;
        channel=$SignedCodeChannel;minimumEpoch=$SignedCodeMinimumEpoch}
}
$wang=Get-Wang
$compiler=Get-BeSha256File $wang
$dest=[IO.Path]::GetFullPath($OutDir,(Get-Location).Path)
$parent=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)).FullName
$existing=Get-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
if ($existing -and (!$existing.PSIsContainer -or $existing.LinkType -or [IO.Directory]::EnumerateFileSystemEntries($dest).GetEnumerator().MoveNext())) {
    throw 'Linux Player requires an empty and unlinked output directory'
}
$post=$null
if ($Game) {
    if ([IO.File]::Exists("$Project/src/Duo.wang")) { throw 'Linux Vulkan Player does not support the Duo entry' }
    $particles=& "$root/tools/read-particle-settings.ps1" -Project $Project
    $post=& "$root/tools/read-post-settings.ps1" -Project $Project
    if ($particles -and $particles.enabled) {
        throw 'Linux Vulkan Player does not support particles in this profile'
    }
}
$temp=[IO.Directory]::CreateDirectory((Join-Path $parent ('.be-linux-player-'+[guid]::NewGuid().ToString('N')))).FullName
try {
    Assert-BePlayerInput $BaseScene
    [IO.File]::Copy((Get-Item -LiteralPath $BaseScene).FullName,"$temp/scene.bemesh")
    Copy-BeDesktopMedia $temp $BaseTexture $BaseAudio
    $title='BlackEngine Player'
    if ($Game) {
        $snapshot=& "$root/tools/player-identity.ps1" -Project $Project
        if ($snapshot.applicationId -cne $Identity.applicationId -or $snapshot.version -cne $Identity.version -or
            $snapshot.build -ne $Identity.build -or $snapshot.title -cne $Identity.title) {
            throw 'Linux Player identity changed during staging'
        }
        $set=Read-BePlayerModules $ModuleDirectory 'linux' $Identity.applicationId $Identity.version $Identity.build
        if (!$set.Manifest.wbcComplete) { throw 'Linux Vulkan Player requires complete gameplay WBC' }
        foreach ($file in $set.Files.Keys) { [IO.File]::WriteAllBytes("$temp/$file",$set.Files[$file]) }
        $embed=& "$PSScriptRoot/build-embed.ps1" -Protected:$protected
        if ($embed.compiler -cne $compiler) { throw 'Wang Release compiler changed during Linux Player staging' }
        [IO.File]::Copy($embed.library,"$temp/libwang_embed.so")
        $title=$Identity.title
    }
    $keys=& "$root/tools/keyboard-map.ps1" -Map $KeyboardMap
    $config=[ordered]@{format='be.linux-player/1';title=$title;width=$Width;height=$Height;game=$Game.IsPresent;keyboard=$keys;
        followDisplay=$FollowDisplay.IsPresent}
    $logger=& "$root/tools/read-logger-settings.ps1" -Project $Project
    if ($logger.DebugConsole) { $config.consoleMask=$logger.mask }
    if($protected){$config.signedCode=$signedCode}
    if($presentation){
        $config.presentation=$presentation
        [IO.File]::WriteAllBytes("$temp/presentation-spki.der",$presentationKey)
    }
    $hud=$Game -and !$Sprites -and (Get-Content -LiteralPath "$ModuleDirectory/modules.json" -Raw | ConvertFrom-Json).compiled -ccontains 'src/runtime/PlayerHud.wang'
    if ($presentation -or $logger.DebugConsole -or $hud) {
        [IO.File]::Copy("$root/assets/fonts/NotoSansSC-Regular.ttf","$temp/presentation-font.ttf")
        [IO.File]::Copy("$root/assets/fonts/OFL-NotoSansSC.txt","$temp/OFL-NotoSansSC.txt")
    }
    if($post){[IO.File]::WriteAllText("$temp/post.json",($post | ConvertTo-Json -Compress))}
    [IO.File]::WriteAllText("$temp/player.json",($config | ConvertTo-Json -Compress))
    & "$PSScriptRoot/compile-shaders.ps1" -OutDir $temp -Presentation:([bool]($presentation -or $logger.DebugConsole -or ($post -and $post.enabled))) | ForEach-Object { Write-Verbose $_ }
    $result=Invoke-BeBuildBin -Wang $wang -Entry "$PSScriptRoot/Player.wang" -OutDir $temp -RequireOwnership -ExtraArgs @(
        '--backend','native','--no-plugins','--target','x86_64-unknown-linux-gnu','--strip-editor') -TimeoutSeconds 600
    [IO.File]::Move($result.Exe,"$temp/BlackEnginePlayer")
    if ((Get-BeSha256File $wang) -cne $compiler) { throw 'Wang Release compiler changed during Linux Player compilation' }
    $previousState=$env:XDG_STATE_HOME
    $probeState=Join-Path $temp '.headless-state'
    Push-Location -LiteralPath $temp
    try {
        if($protected){$env:XDG_STATE_HOME=$probeState}
        Invoke-BeProcess "$temp/BlackEnginePlayer" @('--headless') 60 -SlotWaitSeconds 20
    } finally {
        Pop-Location
        $env:XDG_STATE_HOME=$previousState
        if([IO.Directory]::Exists($probeState)){Remove-Item -LiteralPath $probeState -Recurse -Force}
    }
    $sums=foreach ($file in Get-ChildItem -LiteralPath $temp -File | Sort-Object Name) {
        (Get-BeSha256File $file.FullName)+'  '+$file.Name
    }
    [IO.File]::WriteAllLines("$temp/SHA256SUMS.txt",[string[]]$sums)
    if ([IO.Directory]::Exists($dest)) { [IO.Directory]::Delete($dest,$false) }
    [IO.Directory]::Move($temp,$dest)
    "Player=$dest/BlackEnginePlayer"
} finally {
    if ([IO.Directory]::Exists($temp)) { Remove-Item -LiteralPath $temp -Force -Recurse }
}
