#requires -Version 7.5
# Repository policy check plus a native smoke run, not a security sandbox.
param([string]$Gui,[switch]$SourceOnly,
      [string]$Editor="$PSScriptRoot/../editor")
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$wang=Get-Wang
. "$PSScriptRoot/resolve-gui.ps1"
$editorRoot=(Get-Item -LiteralPath $Editor).FullName
$guiRoot=Get-BeGuiRoot -Editor $editorRoot
if($Gui -and (Get-Item -LiteralPath $Gui).FullName -ne $guiRoot){
    throw 'Expected the Git checkout pinned by the editor lock'
}
# Additional imports belong to specific editor units only. Keep the standalone
# library independent of engine sources and of editor-only platform bindings.
$engineImports=@{
    'browser.wang'=@('ui/text_field')
    'canvas_designer.wang'=@('ui/canvas_asset','core/image')
    'canvas_device.wang'=@('graphics/canvas_gl','ui/world_canvas')
    'canvas_draft.wang'=@('ui/canvas_asset')
    'canvas_inspector.wang'=@('core/image','ui/canvas_stage')
    'panel_storage.wang'=@('ui/canvas_asset')
}
$editorLibraries=@{
    'audio_player.wang'='winmm|msvcrt'
    'host.wang'='ole32'
    'layout_dialog.wang'='comdlg32'
    'perf_stream.wang'='msvcrt'
    'script_ide.wang'='advapi32|comdlg32'
    'texdecode.wang'='shlwapi|ole32|d3d11|d2d1'
}
foreach ($root in $guiRoot,$editorRoot) {
    $files=@(Get-ChildItem -LiteralPath "$root/src" -Recurse -Force)
    foreach ($unit in $files) {
        if ($unit.LinkType -or (!$unit.PSIsContainer -and $unit.Extension -cne '.wang')) {
            throw "Not Wang source: $($unit.FullName)"
        }
        if ($unit.PSIsContainer) { continue }
        $source=[IO.File]::ReadAllText($unit.FullName)
        $libs='user32|kernel32|opengl32|gdi32|gdiplus|dwmapi|shell32'
        $reviewed=@()
        if ($root -eq $editorRoot -and $unit.DirectoryName -eq (Join-Path $editorRoot 'src')) {
            foreach ($path in $engineImports[$unit.Name]) { $reviewed+="../../src/$path.wang" }
            if ($editorLibraries.ContainsKey($unit.Name)) { $libs+='|'+$editorLibraries[$unit.Name] }
            if ($unit.Name -ceq 'scene.wang') {
                # Existing GL clear-color declaration takes float32 ABI parameters.
                $source=$source -creplace '(?m)^extern "opengl32\.dll" \{\s*fn glClearColor\(r:float32,g:float32,b:float32,a:float32\);\s*\}', ''
            }
        }
        if ($source -match '(?m)^\s*(?:pub\s+)?extern\b') {throw "Foreign declaration: $unit"}
        foreach ($match in [regex]::Matches($source,'(?m)^\s*import\s+"([^"]+)"')) {
            $path=$match.Groups[1].Value
            if ($path -match '(^[\\/]|^[a-zA-Z]:|\.\.[\\/])' -and $path -cnotin $reviewed) {
                throw "Foreign import in $unit ($path)"
            }
        }
        $calls=[regex]::Matches($source,'Ptr\s*\.\s*Resolve\s*\(')
        $allowed=[regex]::Matches($source,('Ptr\s*\.\s*Resolve\s*\(\s*"(?:'+$libs+')\.dll"\s*,'))
        if ($calls.Count -ne $allowed.Count) { throw "Review non-system FFI in $unit" }
    }
    "Source boundary: $root ($(@($files | Where-Object { !$_.PSIsContainer }).Count) Wang units)"
}
if($SourceOnly){return}
function Run-Wang {
    Invoke-BeProcess $wang $args 900 | ForEach-Object {
        if ($_ -match '\b[1-9]\d* unsupported\b') { throw "Incomplete suite: $_" }
        $_
    }

}
$run=New-BeRunCache
Push-Location -LiteralPath $guiRoot
try {
    Run-Wang check src/gui.wang
    Run-Wang test tests
    if (!$IsWindows) { throw 'No verified native non-Windows backend yet' }
    Run-Wang test tests --native
    $out=$run.FullName
    $shots=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/shots/gui").FullName
    Run-Wang build-bin examples/hello.wang --backend native --no-plugins -o $out
    Invoke-BeProcess "$out/wang-gui.exe" @("$out/frame.bmp") 90
    Add-Type -AssemblyName System.Drawing
    $bmp=[Drawing.Bitmap]::new("$out/frame.bmp")
    try {
        $colors=[Collections.Generic.HashSet[int]]::new()
        for ($y=0;$y -lt $bmp.Height;$y+=3) {
            for ($x=0;$x -lt $bmp.Width;$x+=3) { [void]$colors.Add($bmp.GetPixel($x,$y).ToArgb()) }
        }
        if ($colors.Count -lt 6) { throw 'Unexpectedly blank GPU readback' }
        $bmp.Save("$shots/frame.png",[Drawing.Imaging.ImageFormat]::Png)
        "GPU evidence: $shots/frame.png ($($bmp.Width)x$($bmp.Height), sampled $($colors.Count) colors)"
    } finally { $bmp.Dispose() }
    # A near surface must occlude a later far draw, but not the UI overlay.
    Run-Wang build-bin examples/mesh.wang --backend native --no-plugins -o "$out/mesh"
    Invoke-BeProcess "$out/mesh/wang-gui.exe" @("$out/mesh.bmp") 90
    $bmp=[Drawing.Bitmap]::new("$out/mesh.bmp")
    try {
        $near=$bmp.GetPixel(121,121).ToArgb() -band 0xffffff
        $overlay=$bmp.GetPixel(99,85).ToArgb() -band 0xffffff
        if ($near -ne 0x50d698 -or $overlay -ne 0x9676ff) {
            throw ('Unexpected depth or overlay: near={0:X6}, UI={1:X6}' -f $near,$overlay)
        }
        $bmp.Save("$shots/mesh.png",[Drawing.Imaging.ImageFormat]::Png)
        "GPU depth and UI overlay passed: $shots/mesh.png"
    } finally { $bmp.Dispose() }
    # Run the exact probes shipped with the locked package. Their directed
    # HWND messages and pixel assertions are independent of editor settings.
    foreach($probe in 'multi_window_hwnd','studio_hwnd'){
        $dir=Join-Path $out $probe
        Run-Wang build-bin "tests/$probe.wang" --backend native --no-plugins -o $dir
        Invoke-BeProcess "$dir/wang-gui.exe" @("$dir/main.bmp","$dir/second.bmp") 90
        foreach($view in 'main','second'){
            $bmp=[Drawing.Bitmap]::new("$dir/$view.bmp")
            try {
                $colors=[Collections.Generic.HashSet[int]]::new()
                for($y=0;$y -lt $bmp.Height;$y+=5){
                    for($x=0;$x -lt $bmp.Width;$x+=5){[void]$colors.Add($bmp.GetPixel($x,$y).ToArgb())}
                }
                if($colors.Count -lt 4){throw "Blank GPU readback for $probe $view"}
                $target=Join-Path $shots "$probe-$view.png"
                $bmp.Save($target,[Drawing.Imaging.ImageFormat]::Png)
                "GPU evidence: $target ($($bmp.Width)x$($bmp.Height), sampled $($colors.Count) colors)"
            } finally { $bmp.Dispose() }
        }
    }
} finally { Pop-Location; Close-BeRunCache $run }
Push-Location -LiteralPath $editorRoot
try { Run-Wang check src/main.wang } finally { Pop-Location }
