#requires -Version 7.5
# Compare exact BE2, BTX1, BTX2 or BAK1 bytes across platforms. Inspect the PE as data, never load it.
param(
    [Parameter(ParameterSetName='Image')][string]$Texture = "$PSScriptRoot/../assets/player.texture.json",
    [Parameter(Mandatory,ParameterSetName='Sound')][string]$Audio,
    [Parameter(Mandatory,ParameterSetName='Geometry')][string]$Scene,
    [Parameter(ParameterSetName='Geometry')][string]$Tint,
    [Parameter(ParameterSetName='Geometry')][switch]$AdditionalMain,
    [string]$Dist = "$PSScriptRoot/../dist",
    [string]$Project,
    [switch]$AppBundle,
    [switch]$Summary,
    [switch]$Installed
)
$ErrorActionPreference = 'Stop'
$apk = 'blackengine-game.apk'
$install = 'BlackEngine Player'
if ($PSBoundParameters.ContainsKey('Project')) {
    $identity = & "$PSScriptRoot/player-identity.ps1" -Project $Project
    if (!$PSBoundParameters.ContainsKey('Dist')) { $Dist = "$Dist/projects/$($identity.applicationId)" }
    $apk = "android/$apk"
    $install = "BlackEngine/Apps/$($identity.applicationId)"
}
$Dist = (Get-Item -LiteralPath $Dist).FullName
$resource, $format, $suffix = if ($Scene) { 303,'BE2','bemesh' } elseif ($Audio) { 302,'BAK1','beaudio' } else { 301,'BTX1','betex' }
$baseName = if ($AdditionalMain) { 'main' } else { 'base' }
$appleName = if ($AdditionalMain) { 'main' } else { 'default' }
if ($AdditionalMain) { $resource = 304 }
function Read-PeAsset([string]$Path) {
    $reader = [System.Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($Path))
    try {
        $d = $reader.PEHeaders.PEHeader.ResourceTableDirectory
        if ($d.Size -lt 16) { throw 'Missing .rsrc' }
        $r = $reader.GetSectionData($d.RelativeVirtualAddress).GetReader(0,$d.Size).ReadBytes($d.Size)
        $pos = 0
        foreach ($id in 10,$resource,-1) { # RCDATA / resource ID / language
            $count = [int][BitConverter]::ToUInt16($r,$pos+12) + [BitConverter]::ToUInt16($r,$pos+14)
            $found = $false
            for ($i=0; $i -lt $count; $i++) {
                $entry = $pos + 16 + $i*8
                if ($id -ge 0 -and [BitConverter]::ToUInt32($r,$entry) -ne $id) { continue }
                $offset = [BitConverter]::ToInt32($r,$entry+4)
                if (($offset -lt 0) -ne ($id -ge 0)) { throw 'Malformed PE directory' }
                $pos = $offset -band 0x7fffffff
                $found = $true
                break
            }
            if (!$found) { throw "Missing RCDATA/$resource in $Path" }
        }
        $rva = [BitConverter]::ToInt32($r,$pos)
        $len = [BitConverter]::ToInt32($r,$pos+4)
        if ($len -ne $expectedLength) { throw "PE resource size mismatch: $len" }
        $data = $reader.GetSectionData($rva).GetReader(0,$len).ReadBytes($len)
        return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data))
    } finally { $reader.Dispose() }
}
function Read-ArchiveAsset([string]$Path, [string]$Name) {
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $files = @($zip.Entries | Where-Object { $_.FullName -ceq $Name })
        if ($files.Count -ne 1 -or $files[0].Length -ne $expectedLength) { throw "Missing or invalid $Name in $Path" }
        $entry = $files[0].Open()
        try { return (Get-FileHash -InputStream $entry -Algorithm SHA256).Hash }
        finally { $entry.Dispose() }
    } finally { $zip.Dispose() }
}
$temp = Join-Path ([IO.Path]::GetTempPath()) ("be-check-" + [guid]::NewGuid() + ".$suffix")
try {
    if ($Audio) { $cookLog = & "$PSScriptRoot/cook-audio.ps1" -Audio $Audio -OutFile $temp }
    elseif ($Scene) {
        $color = @{}
        if ($Tint) { $color.Tint=$Tint }
        $cookLog = & "$PSScriptRoot/cook-scene.ps1" -Scene $Scene -OutFile $temp @color
    } else { $cookLog = & "$PSScriptRoot/cook-texture.ps1" -Texture $Texture -OutFile $temp }
    if (!$Summary) { $cookLog }
    $expected = (Get-FileHash -LiteralPath $temp).Hash
    if (!$Audio -and !$Scene) { $format = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($temp),0,4) }
    $expectedLength = (Get-Item -LiteralPath $temp).Length
} finally { [IO.File]::Delete($temp) }
$results = [ordered]@{
    Windows = Read-PeAsset "$Dist/windows/BlackEnginePlayer.exe"
    Android = Read-ArchiveAsset "$Dist/$apk" "assets/$baseName.$suffix"
    iOSSource = Read-ArchiveAsset "$Dist/ios/BlackEngine-iOS.zip" "Player/$appleName.$suffix"
    Web = (Get-FileHash -LiteralPath "$Dist/web/$baseName.$suffix").Hash
}
if ($AppBundle) {
    $bundle = [IO.Path]::ChangeExtension($apk,'aab')
    $results.AndroidAppBundle = Read-ArchiveAsset "$Dist/$bundle" "base/assets/$baseName.$suffix"
}
if ($Installed) {
    if (!$IsWindows) { throw 'Checking installed EXE requires Windows' }
    $results.Installed = Read-PeAsset "$env:LOCALAPPDATA/$install/BlackEnginePlayer.exe"
}
foreach ($entry in $results.GetEnumerator()) {
    if ($entry.Value -cne $expected) { throw "$format mismatch: $($entry.Name)" }
    if (!$Summary) { "$($entry.Name) $format $expectedLength $($entry.Value)" }
}
if ($Summary) { [ordered]@{format=$format;bytes=$expectedLength;sha256=$expected;copies=$results.Count} }
