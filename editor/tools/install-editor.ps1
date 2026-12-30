#requires -Version 7.5
# Trusted local deployments only. Never launches the editor, project or engine.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Engine,
    [Parameter(Mandatory)][string]$Project,
    [string]$Package="$PSScriptRoot/../dist/BlackEngine-Editor-0.1.0-windows-x64.msi",
    [switch]$DryRun,
    [switch]$VerifyOnly
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or ![Environment]::Is64BitProcess) {throw 'Windows x64 required'}
if ($DryRun -and $VerifyOnly) {throw 'Choose DryRun or VerifyOnly'}
function Assert-EditorStopped {
    # A wildcard permits zero matches without suppressing enumeration errors.
    $found=@(Get-Process -Name 'BlackEngine-Editor*' -ErrorAction Stop |
        Where-Object ProcessName -IEQ 'BlackEngine-Editor')
    if ($found.Count) {
        throw 'BlackEngine-Editor is running. Close it normally or use tools/update-local-editor.ps1 for an authorized update.'
    }
}
if (!$DryRun -and !$VerifyOnly) {Assert-EditorStopped}
function No-Link([string]$Path) {
    $p=[IO.Path]::GetFullPath($Path)
    while ($p) {
        try {
            if ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint) {throw "Refusing link: $p"}
        } catch [IO.FileNotFoundException] {} catch [IO.DirectoryNotFoundException] {}
        $p=[IO.Path]::GetDirectoryName($p)
    }
}
function Trusted-Root([string]$Path,[string[]]$Required) {
    $p=[IO.Path]::TrimEndingDirectorySeparator((Get-Item -LiteralPath $Path).FullName)
    if ($p -notmatch '^[a-zA-Z]:\\.' -or $p -match '[\x00-\x1F"\[\]%]|\.\.' -or $p.Length -gt 220) {
        throw "Unsupported editor path: $p"
    }
    foreach ($name in $Required) {
        $child=Join-Path $p $name
        No-Link $child
        if (![IO.File]::Exists($child)) {throw "Required file missing: $child"}
    }
    return $p
}
function Hash([string]$Name) {(Get-FileHash -LiteralPath $Name).Hash.ToLowerInvariant()}
$engineDir=Trusted-Root $Engine @('tools/templates.ps1','assets/branding/default/app.ico')
$projectDir=Trusted-Root $Project @('blackengine.project.json','src/main.wang','game.settings.json','assets/game.graph.json')
$meta=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText("$projectDir/blackengine.project.json"))
try {
    $scenes=@($meta.RootElement.EnumerateObject() | Where-Object { $_.Name -ceq 'scene' })
    if ($scenes.Count -eq 0) {
        No-Link "$projectDir/assets/main.scene"
        if (Test-Path -LiteralPath "$projectDir/assets/main.scene") {throw 'Missing project scene declaration'}
        $scene='assets/game.scene.json'
    } elseif ($scenes.Count -eq 1 -and $scenes[0].Value.GetString() -ceq 'assets/main.scene') {
        $scene='assets/main.scene'
    } else {throw 'Invalid project scene declaration'}
    $null=Trusted-Root $projectDir @($scene)
} finally {$meta.Dispose()}
$msi=Get-Item -LiteralPath $Package
No-Link $msi.FullName
No-Link "$($msi.FullName).sha256"
if ($msi.Extension -ine '.msi' -or (Get-Content -LiteralPath "$($msi.FullName).sha256" -Raw).Trim() -cne "$(Hash $msi.FullName)  $($msi.Name)") {
    throw 'Installer checksum mismatch'
}
$installer=New-Object -ComObject WindowsInstaller.Installer
$db=$installer.OpenDatabase($msi.FullName,0)
function Property([string]$Name) {
    $q=$db.OpenView("SELECT Value FROM Property WHERE Property = '$Name'")
    try {[void]$q.Execute();$q.Fetch().StringData(1)} finally {[void]$q.Close()}
}
$version=Property 'ProductVersion'
$product=Property 'ProductCode'
$releaseHash=Property 'EditorReleaseSHA256'
if ($releaseHash -cnotmatch '\A[0-9a-f]{64}\z' -or (Property 'ProductName') -cne 'BlackEngine-Editor' -or $version -cne '0.1.0' -or
    [guid](Property 'UpgradeCode') -ne [guid]'5E27C451-BC65-41EC-A0F0-F63470E73D74') {throw 'Unexpected editor identity'}
[void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($db)
$dest=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'BlackEngine-Editor'
$exe=Join-Path $dest 'BlackEngine-Editor.exe'
$link=Join-Path ([Environment]::GetFolderPath('Programs')) 'BlackEngine-Editor.lnk'
$expected='--project "'+$projectDir+'" --engine "'+$engineDir+'"'
foreach ($p in $exe,$link,"$dest/release.json","$dest/SHA256SUMS.txt","$dest/Sources/BlackEngine-Editor/src","$dest/Sources/wang-gui/src") {No-Link $p}
$requiredFonts=@('fonts/NotoSansSC-Regular.ttf','fonts/NotoSerifSC-Regular.ttf','fonts/OFL-NotoSansSC.txt','fonts/OFL-NotoSerifSC.txt')
$requiredEmitter=@(
    'Sources/BlackEngine/packages/player-emitter/wang.toml'
    'Sources/BlackEngine/src/particles/PlayerEmitter.wang'
    'Sources/BlackEngine/packages/vfx/src/Vfx.wang'
)
$requiredMotion=@(
    'Sources/BlackEngine/packages/damage-motion/wang.toml'
    'Sources/BlackEngine/packages/damage-motion/src/Lib.wang'
)
$requiredSpine=@(
    'Sources/BlackEngine/packages/spine43/wang.toml'
    'Sources/BlackEngine/src/lib/Spine43.wang'
    'Sources/BlackEngine/src/core/Bmath.wang'
    'Sources/BlackEngine/src/core/Image.wang'
    'Sources/BlackEngine/src/core/Png.wang'
)
$requiredInspectors=@(
    'Sources/BlackEngine/packages/wang-mmd/src/Mmd.wang'
    'Sources/BlackEngine/packages/wang-mmd/src/LegacyName.wang'
    'Sources/BlackEngine/src/render/MmdSpace.wang'
    'Sources/BlackEngine/src/render/MmdStatic.wang'
    'Sources/BlackEngine/packages/wang-aseprite/src/lib.wang'
    'Sources/BlackEngine/packages/wang-aseprite/src/Zlib.wang'
    'Sources/BlackEngine/packages/BlackEngine-IDE-OpenIdea/src/Arguments.wang'
    'Sources/BlackEngine/packages/BlackEngine-IDE-VSCode/src/Arguments.wang'
    'Sources/BlackEngine/src/core/Deflate.wang'
)
$requiredMmdMotion=@(
    'Sources/BlackEngine-Editor/src/MeshMmdMotion.wang'
    'Sources/BlackEngine/src/render/MmdSkin.wang'
    'Sources/BlackEngine/src/render/MmdMotion.wang'
    'Sources/BlackEngine/packages/wang-mmd/src/Vmd.wang'
    'Sources/BlackEngine/packages/wang-mmd/src/Cp932.wang'
    'Sources/BlackEngine/packages/wang-gltf/src/lib.wang'
    'Sources/BlackEngine/packages/wang-gltf/src/SkinnedAsset.wang'
    'Sources/BlackEngine/packages/wang-gltf/src/SkinPose.wang'
)
$requiredMeshPng=@(
    'Sources/BlackEngine/src/core/PngDecode.wang'
    'Sources/BlackEngine/packages/asset-library/src/Gzip.wang'
    'Sources/BlackEngine/packages/asset-library/simd-policy/src/SimdPolicy.wang'
)
$toolbarRoot='Sources/BlackEngine-Editor/examples/Editor'
$toolbarFiles=@("$toolbarRoot/wang.toml","$toolbarRoot/EditorApi.wang","$toolbarRoot/Extensions.wang","$toolbarRoot/Commands/Report.wang")
foreach ($asset in ($requiredFonts + $requiredEmitter + $requiredSpine + $requiredMotion + $requiredInspectors + $requiredMmdMotion + $requiredMeshPng + $toolbarFiles)) {No-Link (Join-Path $dest $asset)}
$report=[ordered]@{product=$product;version=$version;exe=$exe;shortcut=$link;arguments=$expected;verified=$false}
if ($DryRun) {$report | ConvertTo-Json;return}
if (!$VerifyOnly) {
    # Reentrant when invoked from update-local-editor on the same thread.
    $gate=[Threading.Mutex]::new($false,'Local\BlackEngineEditorLocalUpdate')
    try {
        if (!$gate.WaitOne(0)) {throw 'Another local Editor update is active'}
        try {
            $argsList=@('/i',('"'+$msi.FullName+'"'),'/qn','/norestart','MSIRESTARTMANAGERCONTROL=Disable',
                ('ENGINE_ROOT="'+$engineDir+'"'),('PROJECT_ROOT="'+$projectDir+'"'))
            if ($installer.ProductState($product) -eq 5) {$argsList+=@('REINSTALL=ALL','REINSTALLMODE=omus')}
            Assert-EditorStopped
            $p=Start-Process -WindowStyle Hidden -Wait -PassThru -FilePath "$env:SystemRoot/System32/msiexec.exe" -ArgumentList $argsList
            if ($p.ExitCode) {throw "MSI returned $($p.ExitCode)"}
            Assert-EditorStopped
        } finally {$gate.ReleaseMutex()}
    } finally {$gate.Dispose()}
}
if ($installer.ProductState($product) -ne 5 -or ![IO.File]::Exists($link)) {throw 'Editor product or shortcut not installed'}
$shortcut=(New-Object -ComObject WScript.Shell).CreateShortcut($link)
if ($shortcut.TargetPath -ine $exe -or $shortcut.Arguments -cne $expected) {throw 'Installed shortcut mismatch'}
if ((Hash "$dest/release.json") -cne $releaseHash) {throw 'Installed release not from this MSI'}
$manifest=Get-Content -LiteralPath "$dest/release.json" -Raw | ConvertFrom-Json
if ($manifest.format -cne 'blackengine-editor-release/1' -or $manifest.editor -cne $version) {throw 'Installed manifest mismatch'}
$digests=[Collections.Generic.List[string]]::new()
$known=@{}
foreach ($entry in $manifest.files) {
    if ($entry.path -cnotin $requiredFonts -and $entry.path -cnotin $requiredEmitter -and $entry.path -cnotin $requiredMotion -and $entry.path -cnotin $requiredSpine -and $entry.path -cnotin $toolbarFiles -and
        $entry.path -cnotin $requiredInspectors -and $entry.path -cnotin $requiredMmdMotion -and $entry.path -cnotin $requiredMeshPng -and
        $entry.path -cnotmatch '\A(?:BlackEngine-Editor\.exe|Sources/(?:BlackEngine-Editor|wang-gui)/(?:wang\.toml|src/[a-zA-Z0-9_-]+\.wang))\z') {throw 'Invalid manifest path'}
    $path=Join-Path $dest $entry.path
    No-Link $path
    $known.Add($entry.path,$entry.sha256)
    if ((Hash $path) -cne $entry.sha256) {throw "Installed checksum mismatch: $path"}
    $digests.Add("$($entry.sha256)  $($entry.path)")
}
foreach ($name in 'BlackEngine-Editor.exe','Sources/BlackEngine-Editor/wang.toml','Sources/BlackEngine-Editor/src/main.wang',
                  'Sources/wang-gui/wang.toml','Sources/wang-gui/src/Gui.wang') {
    if (!$known.ContainsKey($name)) {throw "Missing installed component: $name"}
}
foreach ($asset in $requiredFonts) {
    if (!$known.ContainsKey($asset)) {throw "Installer has no private font asset: $asset"}
}
$report.fonts=Join-Path $dest 'fonts'
foreach ($name in $requiredEmitter) {
    if (!$known.ContainsKey($name)) {throw "Missing installed player-emitter source: $name"}
}
$report.emitterSources=Join-Path $dest 'Sources/BlackEngine'
if ($known.ContainsKey('Sources/BlackEngine-Editor/src/RigPreview.wang') -or @($requiredSpine | Where-Object { $known.ContainsKey($_) }).Count) {
    foreach ($name in $requiredSpine) {
        if (!$known.ContainsKey($name)) { throw "Missing installed Spine source: $name" }
    }
}
if ($known.ContainsKey('Sources/BlackEngine-Editor/src/DamagePreview.wang') -or @($requiredMotion | Where-Object { $known.ContainsKey($_) }).Count) {
    foreach ($name in $requiredMotion) {
        if (!$known.ContainsKey($name)) { throw "Missing installed damage animation source: $name" }
    }
}
# Earlier releases predate MMD. New inspector sources must arrive together.
$meshUnit='Sources/BlackEngine-Editor/src/MeshMmd.wang'
$hasMotion=@($requiredMmdMotion | Where-Object { $known.ContainsKey($_) }).Count
if ($hasMotion -and $hasMotion -ne $requiredMmdMotion.Count) { throw 'Incomplete MMD animation inspector sources' }
if ($hasMotion -or $known.ContainsKey($meshUnit) -or @($requiredInspectors | Where-Object { $known.ContainsKey($_) }).Count) {
    foreach ($name in ($requiredInspectors + $meshUnit + 'Sources/BlackEngine-Editor/src/Models.wang' + 'Sources/BlackEngine-Editor/src/Importer.wang' + 'Sources/BlackEngine/src/core/Png.wang')) {
        if (!$known.ContainsKey($name)) { throw "Missing installed inspector source: $name" }
    }
}
# Older mesh inspectors did not import the texture decoder.
$meshData='Sources/BlackEngine-Editor/src/MeshData.wang'
$meshPngCount=@($requiredMeshPng | Where-Object { $known.ContainsKey($_) }).Count
$usesMeshPng=$known.ContainsKey($meshData) -and
    (Select-String -LiteralPath (Join-Path $dest $meshData) -CaseSensitive -Quiet -Pattern '^\s*import\s+"[^"]*/PngDecode\.wang"')
if ($meshPngCount -or $usesMeshPng) {
    if ($meshPngCount -ne $requiredMeshPng.Count -or !$usesMeshPng -or
        !(Select-String -LiteralPath (Join-Path $dest $meshData) -CaseSensitive -SimpleMatch -Quiet -Pattern 'import "../../BlackEngine/src/core/PngDecode.wang"')) {
        throw 'Incomplete mesh texture inspector sources'
    }
}
# The installed project example must include the SDK and its imported module.
$exampleCount=@($toolbarFiles | Where-Object { $known.ContainsKey($_) }).Count
if ($exampleCount -ne $toolbarFiles.Count) {throw 'Incomplete extension example in release manifest'}
$report.toolbarExample=Join-Path $dest $toolbarRoot
$digests.Add("$(Hash "$dest/release.json")  release.json")
if ((Get-Content -LiteralPath "$dest/SHA256SUMS.txt" -Raw).Trim() -cne ($digests -join [Environment]::NewLine)) {throw 'Installed digest index mismatch'}
& "$PSScriptRoot/native-editor.ps1" -Verify $exe
$report.verified=$true
$report.native=$known['BlackEngine-Editor.exe']
$report.files=$known.Count
$report | ConvertTo-Json
