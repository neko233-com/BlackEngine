#requires -Version 7.7
# Extract the repository's current MSI with WiX; do not run Windows Installer.
param([switch]$AllowForeground, [string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
if ($AllowForeground -and ([Console]::IsInputRedirected -or (Read-Host 'Open temporary editor windows? Type YES') -cne 'YES')) {
    throw 'Foreground window verification not confirmed'
}
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$engine=(Get-Item -LiteralPath "$root/..").FullName
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$wix="$engine/build/wix5/wix.exe"
if (!(Test-Path -LiteralPath $wix)) { $wix=(Get-Command wix.exe -CommandType Application).Source }
if ((& $wix --version) -notmatch '^5\.') { throw 'WiX 5 required' }
$name='BlackEngine-Editor-0.1.0-windows-x64.msi'
$exe='BlackEngine-Editor.exe'
$out=[IO.Directory]::CreateDirectory("$root/build/toolbar-package-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/Game"
$bin="$out/bin"
$cab="$out/unpacked/File"
"Evidence: $out"

function Digest([string]$file) {
    $item=Get-Item -LiteralPath $file -Force
    # Cargo hard-links the release CLI from its deps directory.
    if ($item.PSIsContainer -or ($item.LinkType -and $file -cne $wang) -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Not a plain file: $file"
    }
    (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
}
$msiHash=Digest "$root/dist/$name"
$exeHash=Digest "$root/dist/$exe"
if ((Get-Content -LiteralPath "$root/dist/$name.sha256" -Raw).Trim() -cne "$msiHash  $name" -or
    (Get-Content -LiteralPath "$root/dist/SHA256SUMS.txt" -Raw).Trim() -cne "$exeHash  $exe") {
    throw 'Missing or stale local distribution checksums'
}
& $wix msi decompile -o "$out/inspect.wxs" -x "$out/unpacked" "$root/dist/$name"
if ($LASTEXITCODE -or (Digest "$root/dist/$name") -cne $msiHash) { throw 'MSI extraction failed or package changed' }
$release=Get-Content -Raw -LiteralPath "$cab/ReleaseInfo" | ConvertFrom-Json
if ($release.format -cne 'blackengine-editor-release/1' -or $release.editor -cne '0.1.0' -or
    $release.compilerSHA256 -cne (Digest $wang)) { throw 'Wrong package version or compiler' }
# Fixed IDs and destination names. Never interpret an extracted path as code.
$runtime=[ordered]@{EditorExe=$exe}
foreach ($face in 'NotoSansSC','NotoSerifSC') {
    $runtime["Private$face"]="fonts/$face-Regular.ttf"
    $runtime["Notice$face"]="fonts/OFL-$face.txt"
}
$example=[ordered]@{
    ToolbarManifest='wang.toml'
    ExtensionSdk='EditorApi.wang'
    ExtensionEntry='Extensions.wang'
    ToolbarReport='Commands/Report.wang'
}
$digests=[ordered]@{}
function Check([string]$id,[string]$path,[string]$reference) {
    $sha=Digest "$cab/$id"
    $record=@($release.files | Where-Object path -CEQ $path)
    if ($record.Count -ne 1 -or $record[0].sha256 -cne $sha -or $sha -cne (Digest $reference)) {
        throw "Untrusted or stale cabinet entry: $id"
    }
    $digests[$id]=$sha
}
foreach ($item in $runtime.GetEnumerator()) {
    $ref=if ($item.Key -ceq 'EditorExe') { "$root/dist/$exe" }
         else { "$guiRoot/fonts/private/$([IO.Path]::GetFileName($item.Value))" }
    Check $item.Key $item.Value $ref
}
foreach ($item in $example.GetEnumerator()) {
    $exampleSource=if ($item.Key -ceq 'ExtensionSdk') {'hot-extensions'} else {'Editor'}
    Check $item.Key "Sources/BlackEngine-Editor/examples/Editor/$($item.Value)" "$root/examples/$exampleSource/$($item.Value)"
}
function Stage($items,[string]$target) {
    foreach ($item in $items.GetEnumerator()) {
        $to=Join-Path $target $item.Value
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
        [IO.File]::Copy("$cab/$($item.Key)",$to,$false)
        if ((Digest $to) -cne $digests[$item.Key]) {throw "Copy changed: $to"}
    }
}

function Frame([string]$stage) {
    $dir=[IO.Directory]::CreateDirectory("$out/$stage").FullName
    & "$bin/$exe" --project $project --engine $engine --smoke $dir | Out-Host
    if ($LASTEXITCODE -or !(Test-Path "$dir/scene.bmp")) { throw "No native frame for $stage" }
    Measure-ToolbarFrame $stage $dir
}
function Measure-ToolbarFrame([string]$stage,[string]$dir) {
    $bmp=[Drawing.Bitmap]::new("$dir/scene.bmp")
    try {
        $bmp.Save("$dir/scene.png",[Drawing.Imaging.ImageFormat]::Png)
        # A fresh process must never auto-register a copied project extension.
        if ($bmp.Width -lt 1920 -or $bmp.Height -lt 1080) {throw 'Use at least a 1920 x 1080 client area'}
        $left=265
        # The English and Chinese captions need 88 and 98 pixels.
        $right=$left+98
        $green=0
        $arrow=0
        for ($y=22;$y -lt 52;$y++) {
            for ($x=$left;$x -lt $right;$x++) {
                $rgb=$bmp.GetPixel($x,$y).ToArgb() -band 0xffffff
                if ($rgb -eq 0x284334) { $green++ }
                if ($x -ge ($left+71) -and $x -lt ($right-7) -and $rgb -eq 0xe4efeb) { $arrow++ }
            }
        }
        if ($stage -ceq 'static') {
            if ($green -lt 1600 -or $arrow -lt 12) { throw "Static dropdown missing ($green / $arrow)" }
        } elseif ($green -ne 0 -or (Test-Path -LiteralPath "$project/Editor/toolbar.beui")) {
            throw "Toolbar present before trust: $stage"
        }
        [ordered]@{stage=$stage;width=$bmp.Width;height=$bmp.Height;green=$green;arrow=$arrow;sha256=(Digest "$dir/scene.png")}
    } finally { $bmp.Dispose() }
}
function Invoke-Example([string]$Action,[string]$Target) {
    $data=[ordered]@{project=$project;action=$Action;path=$Target;payload='{"language":"en"}'}
    $request=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($data | ConvertTo-Json -Compress)))
    Invoke-BeProcess (Join-Path $PSHOME 'pwsh.exe') @('-NoProfile','-NonInteractive','-File',"$engine/tools/editor-extension.ps1",'-Request',$request) 30 -SlotWaitSeconds 30
}
$oldProfile=$env:LOCALAPPDATA
$oldWang=$env:WANG_EXE
Push-Location -LiteralPath $root
try {
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    $env:WANG_EXE=$wang
    & "$root/tools/native-editor.ps1" -Wang $wang -OutDir "$out/repro"
    if ($LASTEXITCODE -or (Digest "$out/repro/$exe") -cne $digests.EditorExe) { throw 'Repackage the current source before testing' }
    Stage $runtime $bin
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE -or (Test-Path "$project/Editor")) {throw 'Expected a new project without Editor tools'}
    $assets=@("$project/game.settings.json","$project/player.settings.json","$project/assets/main.scene")
    $before=(Get-FileHash -LiteralPath $assets).Hash -join ':'
    Add-Type -AssemblyName System.Drawing
    $frames=@()
    if ($AllowForeground) { $frames+=Frame 'clean' }
    Stage $example "$project/Editor"
    if ($AllowForeground) { $frames+=Frame 'copied' }
    $manifest=@(Invoke-Example 'register' '')
    if ($manifest.Count -ne 13 -or $manifest[0] -cne 'BEEXT1' -or $manifest[1] -cnotmatch '^tool\treview\tgreen\tDropdown\tReview\t画面审查\tleft$' -or
        @($manifest -cmatch '\tgroup:review$').Count -ne 4 -or @($manifest -cmatch '\tCallback\t').Count -ne 2) {throw 'Unexpected annotated toolbar'}
    $reply=@(Invoke-Example 'command' 'report')
    if ($reply.Count -ne 2 -or $reply[0] -cne 'BEACTION1' -or $reply[1] -cnotmatch '^status\tCheck camera framing') {throw 'Packaged callback did not run'}
    if (Test-Path -LiteralPath "$project/Editor/toolbar.beui") {throw 'Extension created a static manifest'}
    if ($AllowForeground) {
        # Positive control for the same pixels, without trusting scripts on open.
        $static="BEUI1`nreview`tgreen`tDropdown`tReview`t画面审查`tleft`nentry`tgreen`tFind`tFind object`t查找对象`tgroup:review`n"
        [IO.File]::WriteAllText("$project/Editor/toolbar.beui",$static)
        $frames+=Frame 'static'
    }
    if ($before -cne ((Get-FileHash -LiteralPath $assets).Hash -join ':') -or (Test-Path "$project/build")) { throw 'Project changed or built' }
    [ordered]@{msi=$msiHash;installed=$false;files=$digests;frames=$frames} | ConvertTo-Json -Depth 5 | Set-Content "$out/proof.json"
    "PASS: verified cabinet, native repro, opt-in registration. Window frames: $($frames.Count). No installation. $out"
} finally {
    Pop-Location
    $env:WANG_EXE=$oldWang
    $env:LOCALAPPDATA=$oldProfile
}
