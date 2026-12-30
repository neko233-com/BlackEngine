#requires -Version 7.5
[CmdletBinding()]
param(
    [string]$OutDir="$PSScriptRoot/../dist",
    [string]$Wang=$env:WANG_EXE,
    [string]$Wix,
    [string]$Icon="$PSScriptRoot/../../assets/branding/default/app.ico"
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
if (!$IsWindows -or ![Environment]::Is64BitProcess) {throw 'Windows x64 required'}
$root=Split-Path $PSScriptRoot
. "$PSScriptRoot/resolve-compiler.ps1"
$Wang=Resolve-PublishedEditorCompiler $Wang
if (!$Wix) {
    $Wix="$root/../build/wix5/wix.exe"
    if (!(Test-Path -LiteralPath $Wix)) {$Wix=(Get-Command wix.exe -CommandType Application).Source}
}
$Wix=(Get-Item -LiteralPath $Wix).FullName
$Wang=(Get-Item -LiteralPath $Wang).FullName
$Icon=(Get-Item -LiteralPath $Icon).FullName
if ((& $Wix --version) -notmatch '^5\.') {throw 'Use WiX 5: -Wix <path to wix.exe>'}
$session=[IO.Directory]::CreateDirectory("$root/build/msi-$([guid]::NewGuid().ToString('N'))").FullName
$stage=[IO.Directory]::CreateDirectory("$session/payload").FullName
$version='0.1.0'
$base="BlackEngine-Editor-$version-windows-x64.msi"
$exe='BlackEngine-Editor.exe'
$payload=[ordered]@{}
[xml]$xml=Get-Content -LiteralPath "$PSScriptRoot/editor.wxs" -Raw
function Hash([string]$Name) { (Get-FileHash -LiteralPath $Name -Algorithm SHA256).Hash.ToLowerInvariant() }
function Include([string]$Group,[string]$Id,[string]$Relative,[string]$From='') {
    $file=Join-Path $stage $Relative
    if ($From) {
        $item=Get-Item -LiteralPath $From
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Linked payload: $From"}
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
        [IO.File]::Copy($From,$file)
    }
    $component=$xml.SelectSingleNode("//*[local-name()='Component' and @Id='$Group']")
    $node=$xml.CreateElement('File',$xml.DocumentElement.NamespaceURI)
    $node.SetAttribute('Id',$Id)
    $node.SetAttribute('Source','$(var.Payload)\'+$Relative.Replace('/','\'))
    [void]$component.AppendChild($node)
    $payload.Add($Id,[ordered]@{path=$Relative;sha256=(Hash $file)})
}
function Package([string]$Group,[string]$Name,[string]$Folder) {
    $prefix="Sources/$Name"
    Include "$($Group)Project" "$($Group)Manifest" "$prefix/wang.toml" "$Folder/wang.toml"
    $toml=Get-Content -LiteralPath "$stage/$prefix/wang.toml" -Raw
    if ($Group -eq 'Editor') {
        # Keep the legacy offline reproduction tree self-contained.
        $toml=(ConvertTo-BeGuiPath -Manifest $toml -Path '../wang-gui').Replace('../packages/','../BlackEngine/packages/')
        [IO.File]::WriteAllText("$stage/$prefix/wang.toml",$toml)
        $payload.EditorManifest.sha256=Hash "$stage/$prefix/wang.toml"
    }
    if ($toml -cnotmatch '(?m)^name\s*=\s*"([^"]+)"\s*$' -or $Matches[1] -cne $Name -or
        $toml -cnotmatch '(?m)^version\s*=\s*"(\d+\.\d+\.\d+)"\s*$') {throw "Invalid package $Name"}
    $revision=$Matches[1]
    $dir=Get-Item -LiteralPath "$Folder/src"
    if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Linked source folder: $Name"}
    foreach ($item in Get-ChildItem -LiteralPath $dir.FullName -Force | Sort-Object Name) {
        if ($item.PSIsContainer -or $item.Name -cnotmatch '^([a-zA-Z0-9_-]+)\.wang$') {throw "Unsupported source layout: $item"}
        Include "$($Group)Code" ($Group+'_'+$Matches[1].Replace('-','_')) "$prefix/src/$($item.Name)" $item.FullName
    }
    return $revision
}
& "$PSScriptRoot/native-editor.ps1" -Verify "$root/dist/$exe"
Include Runtime EditorExe $exe "$root/dist/$exe"
if ((Get-Content -LiteralPath "$root/dist/SHA256SUMS.txt" -Raw).Trim() -cne "$($payload.EditorExe.sha256)  $exe") {throw 'Release digest mismatch'}
if ((Package Editor 'BlackEngine-Editor' $root) -cne $version) {throw 'Editor version mismatch'}
$gui=Package Gui 'wang-gui' "$guiRoot"
# Ship the same SDK used by the main editor. Collect only named project files.
foreach ($folder in 'examples','examples/Editor','examples/Editor/Commands','examples/hot-extensions') {
    $item=Get-Item -LiteralPath "$root/$folder" -Force
    if (!$item.PSIsContainer -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Invalid example folder: $folder"}
}
$toolbar=[ordered]@{
    ToolbarManifest='wang.toml'
    ExtensionSdk='EditorApi.wang'
    ExtensionEntry='Extensions.wang'
    ToolbarReport='Commands/Report.wang'
}
foreach ($file in $toolbar.GetEnumerator()) {
    $group=if ($file.Key -ceq 'ToolbarReport') {'ToolbarHandlers'} else {'ToolbarProject'}
    $exampleSource=if ($file.Key -ceq 'ExtensionSdk') {'hot-extensions'} else {'Editor'}
    Include $group $file.Key "Sources/BlackEngine-Editor/examples/Editor/$($file.Value)" "$root/examples/$exampleSource/$($file.Value)"
}
# Keep the editor's relative package path and its out-of-package entry intact.
# Closed dependency list: never copy the engine checkout.
$engine=(Get-Item -LiteralPath "$root/..").FullName
foreach ($folder in '.','packages','packages/player-emitter','packages/damage-motion','packages/damage-motion/src','src','src/particles','packages/spine43','src/lib','src/core',
    'packages/vfx','packages/vfx/src',
    'src/render','packages/wang-mmd','packages/wang-mmd/src','packages/wang-gltf','packages/wang-gltf/src',
    'packages/BlackEngine-IDE-OpenIdea','packages/BlackEngine-IDE-OpenIdea/src',
    'packages/BlackEngine-IDE-VSCode','packages/BlackEngine-IDE-VSCode/src',
    'packages/wang-aseprite','packages/wang-aseprite/src','packages/asset-library','packages/asset-library/src') {
    $item=Get-Item -LiteralPath "$engine/$folder" -Force
    if (!$item.PSIsContainer -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Invalid engine source folder: $folder"}
}
$emitter=[ordered]@{
    EmitterManifest='packages/player-emitter/wang.toml'
    EmitterSource='src/particles/PlayerEmitter.wang'
    EmitterVfx='packages/vfx/src/Vfx.wang'
}
foreach ($file in $emitter.GetEnumerator()) {
    $group=switch ($file.Key) { EmitterManifest {'EmitterProject'} EmitterVfx {'VfxCode'} default {'EmitterCode'} }
    Include $group $file.Key "Sources/BlackEngine/$($file.Value)" "$engine/$($file.Value)"
}
$spine=[ordered]@{
    SpineManifest='packages/spine43/wang.toml'
    SpineSource='src/lib/Spine43.wang'
    SpineMath='src/core/Bmath.wang'
    SpineImage='src/core/Image.wang'
    SpinePng='src/core/Png.wang'
}
foreach ($file in $spine.GetEnumerator()) {
    $group=switch ($file.Key) { SpineManifest {'SpineProject'} SpineSource {'SpineLib'} default {'SpineCore'} }
    Include $group $file.Key "Sources/BlackEngine/$($file.Value)" "$engine/$($file.Value)"
}
$inspectors=[ordered]@{
    MmdModel='packages/wang-mmd/src/Mmd.wang'
    MmdNames='packages/wang-mmd/src/LegacyName.wang'
    MmdCp932='packages/wang-mmd/src/Cp932.wang'
    MmdSpace='src/render/MmdSpace.wang'
    MmdStatic='src/render/MmdStatic.wang'
    MmdSkin='src/render/MmdSkin.wang'
    MmdMotion='src/render/MmdMotion.wang'
    MmdVmd='packages/wang-mmd/src/Vmd.wang'
    GltfLib='packages/wang-gltf/src/lib.wang'
    GltfRig='packages/wang-gltf/src/SkinnedAsset.wang'
    GltfPose='packages/wang-gltf/src/SkinPose.wang'
    AsepriteModel='packages/wang-aseprite/src/lib.wang'
    AsepriteZlib='packages/wang-aseprite/src/Zlib.wang'
    OpenIdeaArgs='packages/BlackEngine-IDE-OpenIdea/src/Arguments.wang'
    VsCodeArgs='packages/BlackEngine-IDE-VSCode/src/Arguments.wang'
    PngDeflate='src/core/Deflate.wang'
    PngDecode='src/core/PngDecode.wang'
    PngGzip='packages/asset-library/src/Gzip.wang'
    SimdPolicy='packages/asset-library/simd-policy/src/SimdPolicy.wang'
}
foreach ($file in $inspectors.GetEnumerator()) {
    $group=switch ($file.Key) {
        MmdSpace {'MmdRender'}
        MmdStatic {'MmdRender'}
        MmdSkin {'MmdRender'}
        MmdMotion {'MmdRender'}
        PngDeflate {'SpineCore'}
        PngDecode {'SpineCore'}
        PngGzip {'AssetLibraryCode'}
        SimdPolicy {'AssetLibraryCode'}
        MmdModel {'MmdCode'}
        MmdNames {'MmdCode'}
        MmdCp932 {'MmdCode'}
        MmdVmd {'MmdCode'}
        GltfLib {'GltfCode'}
        GltfRig {'GltfCode'}
        GltfPose {'GltfCode'}
        AsepriteModel {'AsepriteCode'}
        AsepriteZlib {'AsepriteCode'}
        OpenIdeaArgs {'OpenIdeaCode'}
        VsCodeArgs {'VsCodeCode'}
        default { throw "Unknown inspector source $($file.Key)" }
    }
    Include $group $file.Key "Sources/BlackEngine/$($file.Value)" "$engine/$($file.Value)"
}
# In the offline layout BlackEngine is a sibling of BlackEngine-Editor.
# Only adjust reviewed import lines in the staged copies and refresh their hashes.
$bindings=@{
    Editor_MeshData=@($inspectors.PngDecode)
    Editor_MeshMmd=@($inspectors.MmdModel,$inspectors.MmdSpace)
    Editor_MeshMmdMotion=@($inspectors.MmdSkin,$inspectors.MmdMotion,$inspectors.GltfPose)
    Editor_Models=@($inspectors.MmdStatic)
    Editor_Importer=@($inspectors.AsepriteModel,$spine.SpinePng)
    Editor_ScriptIde=@($inspectors.OpenIdeaArgs,$inspectors.VsCodeArgs)
}
foreach ($binding in $bindings.GetEnumerator()) {
    $record=$payload[$binding.Key]
    $staged=Join-Path $stage $record.path
    $source=[IO.File]::ReadAllText($staged)
    foreach ($unit in $binding.Value) {
        $old='import "../../'+$unit+'"'
        if (!$source.Contains($old)) { throw "Missing inspector import $old in $($record.path)" }
        $source=$source.Replace($old,('import "../../BlackEngine/'+$unit+'"'))
    }
    [IO.File]::WriteAllText($staged,$source)
    $record.sha256=Hash $staged
}
$editorToml=Get-Content -LiteralPath "$stage/Sources/BlackEngine-Editor/wang.toml" -Raw
Include MotionProject MotionManifest 'Sources/BlackEngine/packages/damage-motion/wang.toml' "$engine/packages/damage-motion/wang.toml"
Include MotionCode MotionSource 'Sources/BlackEngine/packages/damage-motion/src/Lib.wang' "$engine/packages/damage-motion/src/Lib.wang"
$motionToml=Get-Content -LiteralPath "$stage/Sources/BlackEngine/packages/damage-motion/wang.toml" -Raw
if ($editorToml -cnotmatch '(?m)^motion\s*=\s*\{\s*path\s*=\s*"\.\./BlackEngine/packages/damage-motion"\s*\}\s*$' -or
    $motionToml -cnotmatch '(?m)^entry\s*=\s*"src/Lib\.wang"\s*$') {
    throw 'Unexpected damage-motion package path or entry'
}
$spineToml=Get-Content -LiteralPath "$stage/Sources/BlackEngine/$($spine.SpineManifest)" -Raw
if ($editorToml -cnotmatch '(?m)^spine\s*=\s*\{\s*path\s*=\s*"\.\./BlackEngine/packages/spine43"\s*\}\s*$' -or
    $spineToml -cnotmatch '(?m)^entry\s*=\s*"\.\./\.\./src/lib/Spine43\.wang"\s*$') {
    throw 'Unexpected spine43 package path or entry'
}
$emitterToml=Get-Content -LiteralPath "$stage/Sources/BlackEngine/$($emitter.EmitterManifest)" -Raw
if ($editorToml -cnotmatch '(?m)^emitter\s*=\s*\{\s*path\s*=\s*"\.\./BlackEngine/packages/player-emitter"\s*\}\s*$' -or
    $emitterToml -cnotmatch '(?m)^entry\s*=\s*"\.\./\.\./src/particles/PlayerEmitter\.wang"\s*$') {
    throw 'Unexpected player-emitter package path or entry'
}
# The MSI treats these as ordinary private files, never Windows font registrations.
$fontsDir=Get-Item -LiteralPath "$guiRoot/fonts/private"
# Pin the renamed OFL derivatives so the similarly named upstream payloads
# cannot accidentally shadow a system installation of Noto SC.
$private=@{
    NotoSansSC='b588243e3fb6cb21d94f52374c6314f088aa44eb876402e954faab3c93443947'
    NotoSerifSC='b01a51a6be0933bbacc563f22251ac7fa6c27f072d63cb3e68b8dd35686ca334'
}
if ($fontsDir.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Refusing linked font directory'}
foreach ($face in 'NotoSansSC','NotoSerifSC') {
    $font="$face-Regular.ttf"
    $license="OFL-$face.txt"
    Include FontAssets "Private$face" "fonts/$font" "$($fontsDir.FullName)/$font"
    Include FontAssets "Notice$face" "fonts/$license" "$($fontsDir.FullName)/$license"
    $ttf=Get-Item -LiteralPath "$stage/fonts/$font"
    $signature=[Convert]::ToHexString([byte[]](Get-Content -LiteralPath $ttf.FullName -AsByteStream -TotalCount 4))
    if ((Hash $ttf.FullName) -cne $private[$face] -or
        (Hash "$stage/fonts/$license") -cne (Hash "$guiRoot/fonts/$license")) {
        throw "Mismatched BlackEngine derivative: $face. Run fonts/make-private.ps1 -Verify from wang-gui."
    }
    if ($signature -cne '00010000' -or $ttf.Length -lt 1048576 -or
        !(Select-String -LiteralPath "$stage/fonts/$license" -SimpleMatch 'SIL Open Font License, Version 1.1')) {
        throw "Missing or invalid static font or license: $face"
    }
}
# Build only the copied source; never touch dist/BlackEngine-Editor.exe.
Push-Location -LiteralPath "$stage/Sources/BlackEngine-Editor"
try {
    & "$PSScriptRoot/native-editor.ps1" -Wang $Wang -OutDir "$session/repro"
    if ($LASTEXITCODE -or (Hash "$session/repro/$exe") -cne $payload.EditorExe.sha256) {
        throw 'Staged source does not reproduce the binary. Rebuild dist with the matching Wang CLI.'
    }
} finally {Pop-Location}
[ordered]@{
    format='blackengine-editor-release/1'
    editor=$version
    gui=$gui
    compilerSHA256=(Hash $Wang)
    files=@($payload.Values)
} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$stage/release.json" -Encoding utf8NoBOM
Include Runtime ReleaseInfo 'release.json'
$payload.Values | ForEach-Object {"$($_.sha256)  $($_.path)"} | Set-Content -LiteralPath "$stage/SHA256SUMS.txt" -Encoding ascii
Include Runtime Digests 'SHA256SUMS.txt'
$xml.Save("$session/editor.wxs")
$msi=Join-Path $session $base
& $Wix build -arch x64 -d "Version=$version" -d "GuiVersion=$gui" -d "Payload=$stage" -d "Icon=$Icon" -d "ReleaseHash=$($payload.ReleaseInfo.sha256)" -o $msi "$session/editor.wxs" | Out-Host
if ($LASTEXITCODE) {throw 'WiX build failed'}
& $Wix msi decompile -o "$session/inspect.wxs" -x "$session/unpacked" $msi | Out-Host
if ($LASTEXITCODE) {throw 'MSI inspection failed'}
[xml]$expanded=Get-Content -LiteralPath "$session/inspect.wxs" -Raw
$package=$expanded.SelectSingleNode("//*[local-name()='Package']")
$link=$expanded.SelectSingleNode("//*[local-name()='Shortcut' and @Id='EditorLink']")
if ($package.GetAttribute('Scope') -cne 'perUser' -or $package.GetAttribute('Name') -cne 'BlackEngine-Editor' -or
    $package.GetAttribute('Version') -cne $version -or $link.GetAttribute('Name') -cne 'BlackEngine-Editor' -or
    $link.GetAttribute('Target') -cne '[#EditorExe]' -or $link.GetAttribute('Directory') -cne 'ProgramMenuFolder' -or
    $link.GetAttribute('Arguments') -cne '--project "[PROJECT_ROOT]" --engine "[ENGINE_ROOT]"') {throw 'MSI identity or shortcut mismatch'}
if ((Hash "$session/unpacked/Icon/Editor.ico") -cne (Hash $Icon)) {throw 'Shortcut icon mismatch'}
$fontComponent=$expanded.SelectSingleNode("//*[local-name()='Directory' and @Name='fonts']/*[local-name()='Component' and @Id='FontAssets']")
if (!$fontComponent -or $fontComponent.SelectNodes("*[local-name()='File']").Count -ne 4) {throw 'Private font package layout mismatch'}
if ($expanded.SelectNodes("//*[local-name()='Directory' and @Id='ToolbarExample']//*[local-name()='File']").Count -ne $toolbar.Count) {
    throw 'Toolbar example package layout mismatch'
}
foreach ($id in (@($emitter.Keys) + @($spine.Keys) + @($toolbar.Keys) + @($inspectors.Keys) + @($bindings.Keys))) {
    $path=$payload[$id].path.Split('/')
    $query="//*[local-name()='Directory' and @Id='Sources' and @Name='Sources']"
    foreach ($name in $path[1..($path.Length-2)]) { $query+="/*[local-name()='Directory' and @Name='$name']" }
    $query+="/*[local-name()='Component']/*[local-name()='File' and @Id='$id' and @Name='$($path[-1])']"
    if (!$expanded.SelectSingleNode($query)) {throw "Wrong MSI source path: $($payload[$id].path)"}
}
& "$PSScriptRoot/native-editor.ps1" -Verify "$session/unpacked/File/EditorExe"
$files=Get-ChildItem -LiteralPath "$session/unpacked/File" -File
if ($files.Count -ne $payload.Count) {throw "Cabinet count mismatch: $session"}
foreach ($f in $files) {
    if (!$payload.Contains($f.Name) -or $payload[$f.Name].sha256 -cne (Hash $f.FullName)) {throw "MSI mismatch: $f"}
}
$out=[IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)).FullName
$sum=Hash $msi
[IO.File]::Copy($msi,"$out/$base",$true)
"$sum  $base" | Set-Content -LiteralPath "$out/$base.sha256" -Encoding ascii
[ordered]@{package=(Join-Path $out $base);sha256=$sum;native=$payload.EditorExe.sha256;files=$files.Count;proof=$session} | ConvertTo-Json
