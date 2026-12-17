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
    ToolbarApi='toolbar_api.wang'
    ToolbarEntry='toolbar.wang'
    ToolbarReport='Commands/report.wang'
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
    Check $item.Key "Sources/BlackEngine-Editor/examples/Editor/$($item.Value)" "$root/examples/Editor/$($item.Value)"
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
        # The green Review dropdown is the first left-of-Play item. Require
        # enough width for the lane and inspect its fill plus the chevron.
        if ($bmp.Width -lt 1920 -or $bmp.Height -lt 1080) {throw 'Use at least a 1920 x 1080 client area'}
        $left=168
        $right=$left+88
        $green=0
        $arrow=0
        for ($y=22;$y -lt 52;$y++) {
            for ($x=$left;$x -lt $right;$x++) {
                $rgb=$bmp.GetPixel($x,$y).ToArgb() -band 0xffffff
                if ($rgb -eq 0x284334) { $green++ }
                if ($x -ge ($right-17) -and $x -lt ($right-7) -and $rgb -eq 0xe4efeb) { $arrow++ }
            }
        }
        if ($stage -eq 'registered') {
            if ($green -lt 1600 -or $arrow -lt 12) { throw "Dropdown not drawn ($green / $arrow)" }
        } elseif ($green -ne 0 -or (Test-Path -LiteralPath "$project/Editor/toolbar.beui")) {
            throw "Toolbar present before registration: $stage"
        }
        [ordered]@{stage=$stage;width=$bmp.Width;height=$bmp.Height;green=$green;arrow=$arrow;sha256=(Digest "$dir/scene.png")}
    } finally { $bmp.Dispose() }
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
    if (Test-Path -LiteralPath "$project/Editor/toolbar.beui") {throw 'Unexpected registration before explicit command'}
    & "$engine/tools/editor-tool.ps1" -Project $project -Command Register
    $manifest=Get-Content -LiteralPath "$project/Editor/toolbar.beui"
    if ($LASTEXITCODE -or $manifest.Count -ne 6 -or $manifest[1] -cnotmatch '^review\tgreen\tDropdown\tReview\t画面审查\tleft$' -or
        @($manifest -cmatch '\tgroup:review$').Count -ne 4) {throw 'Unexpected registered toolbar'}
    if ($AllowForeground) { $frames+=Frame 'registered' }
    if ($before -cne ((Get-FileHash -LiteralPath $assets).Hash -join ':') -or (Test-Path "$project/build")) { throw 'Project changed or built' }
    [ordered]@{msi=$msiHash;installed=$false;files=$digests;frames=$frames} | ConvertTo-Json -Depth 5 | Set-Content "$out/proof.json"
    "PASS: verified cabinet, native repro, opt-in registration. Window frames: $($frames.Count). No installation. $out"
} finally {
    Pop-Location
    $env:WANG_EXE=$oldWang
    $env:LOCALAPPDATA=$oldProfile
}
