#requires -Version 7.5
# Repository policy check plus a native smoke run, not a security sandbox.
param([string]$Gui="$PSScriptRoot/../../wang-gui",
      [string]$Editor="$PSScriptRoot/../../BlackEngine-Editor")
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$wang=Get-Wang
$guiRoot=(Get-Item -LiteralPath $Gui).FullName
$editorRoot=(Get-Item -LiteralPath $Editor).FullName
$package=Get-Content -LiteralPath "$guiRoot/wang.toml" -Raw
if ($package -notmatch 'entry\s*=\s*"src/gui\.wang"' -or $package -match '(?m)^\s*\[(?!package\])') {
    throw 'Expected standalone wang-gui without build hooks, plugins or dependencies'
}
$consumer=Get-Content -LiteralPath "$editorRoot/wang.toml" -Raw
if ($consumer -notmatch '(?m)^\s*gui\s*=\s*\{\s*path\s*=\s*"\.\./wang-gui"\s*\}' -or
    (Get-Item -LiteralPath "$editorRoot/../wang-gui").FullName -ne $guiRoot) {
    throw 'Expected Editor to import the standalone wang-gui package'
}
foreach ($root in $guiRoot,$editorRoot) {
    $files=@(Get-ChildItem -LiteralPath "$root/src" -Recurse -Force)
    foreach ($unit in $files) {
        if ($unit.LinkType -or (!$unit.PSIsContainer -and $unit.Extension -cne '.wang')) {
            throw "Not Wang source: $($unit.FullName)"
        }
        if ($unit.PSIsContainer) { continue }
        $source=[IO.File]::ReadAllText($unit.FullName)
        if ($source -match '(?m)^\s*(?:extern\b|import\s+"(?:.*\.\.[\\/]|[\\/]|[a-zA-Z]:))') { throw "Foreign import: $unit" }
        $calls=[regex]::Matches($source,'Ptr\s*\.\s*Resolve\s*\(')
        $allowed=[regex]::Matches($source,'Ptr\s*\.\s*Resolve\s*\(\s*"(?:user32|kernel32|opengl32|gdi32|gdiplus|dwmapi|shell32)\.dll"\s*,')
        if ($calls.Count -ne $allowed.Count) { throw "Review non-system FFI in $unit" }
    }
    "Source boundary: $root ($(@($files | Where-Object { !$_.PSIsContainer }).Count) Wang units)"
}
function Run-Wang {
    & $wang @args | ForEach-Object {
        if ($_ -match '\b[1-9]\d* unsupported\b') { throw "Incomplete suite: $_" }
        $_
    }
    if ($LASTEXITCODE) { throw "Wang failed: $args" }
}
Push-Location -LiteralPath $guiRoot
try {
    Run-Wang check src/gui.wang
    Run-Wang test tests
    if (!$IsWindows) { throw 'No verified native non-Windows backend yet' }
    Run-Wang test tests --native
    $out=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/gui-$([guid]::NewGuid().ToString('N'))").FullName
    Run-Wang build-bin examples/hello.wang --backend native --no-plugins -o $out
    & "$out/wang-gui.exe" "$out/frame.bmp"
    if ($LASTEXITCODE) { throw 'GPU sample failed' }
    Add-Type -AssemblyName System.Drawing
    $bmp=[Drawing.Bitmap]::new("$out/frame.bmp")
    try {
        $colors=[Collections.Generic.HashSet[int]]::new()
        for ($y=0;$y -lt $bmp.Height;$y+=3) {
            for ($x=0;$x -lt $bmp.Width;$x+=3) { [void]$colors.Add($bmp.GetPixel($x,$y).ToArgb()) }
        }
        if ($colors.Count -lt 6) { throw 'Unexpectedly blank GPU readback' }
        $bmp.Save("$out/frame.png",[Drawing.Imaging.ImageFormat]::Png)
        "GPU evidence: $out/frame.png ($($bmp.Width)x$($bmp.Height), sampled $($colors.Count) colors)"
    } finally { $bmp.Dispose() }
    # A near surface must occlude a later far draw, but not the UI overlay.
    Run-Wang build-bin examples/mesh.wang --backend native --no-plugins -o "$out/mesh"
    & "$out/mesh/wang-gui.exe" "$out/mesh.bmp"
    if ($LASTEXITCODE) { throw 'GPU mesh sample failed' }
    $bmp=[Drawing.Bitmap]::new("$out/mesh.bmp")
    try {
        $near=$bmp.GetPixel(121,121).ToArgb() -band 0xffffff
        $overlay=$bmp.GetPixel(99,85).ToArgb() -band 0xffffff
        if ($near -ne 0x50d698 -or $overlay -ne 0x9676ff) {
            throw ('Unexpected depth or overlay: near={0:X6}, UI={1:X6}' -f $near,$overlay)
        }
        $bmp.Save("$out/mesh.png",[Drawing.Imaging.ImageFormat]::Png)
        "GPU depth and UI overlay passed: $out/mesh.png"
    } finally { $bmp.Dispose() }
} finally { Pop-Location }
Push-Location -LiteralPath $editorRoot
try { Run-Wang check src/main.wang } finally { Pop-Location }
