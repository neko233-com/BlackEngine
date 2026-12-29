#requires -Version 7.5
# Repository policy check plus a native smoke run, not a security sandbox.
param([string]$Gui,[switch]$SourceOnly,
      [string]$Editor="$PSScriptRoot/../editor")
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$wang=Get-Wang
. "$PSScriptRoot/resolve-gui.ps1"
. "$PSScriptRoot/../scripts/bmp.ps1"
$editorRoot=(Get-Item -LiteralPath $Editor).FullName
$guiRoot=Get-BeGuiRoot -Editor $editorRoot
if($Gui -and (Get-Item -LiteralPath $Gui).FullName -ne $guiRoot){
    throw 'Expected the Git checkout pinned by the editor lock'
}
# Additional imports belong to specific editor units only. Keep the standalone
# library independent of engine sources and of editor-only platform bindings.
$engineImports=@{
    'main.wang'=@('graphics/DesktopRuntime')
    'Browser.wang'=@('ui/TextField','render/MmdTextures')
    'CanvasDesigner.wang'=@('ui/CanvasAsset','ui/ProgressBar','core/Image')
    'CanvasDesignerView.wang'=@('ui/ProgressBar')
    'CanvasDevice.wang'=@('graphics/CanvasGl','ui/WorldCanvas')
    'CanvasDraft.wang'=@('ui/CanvasAsset','ui/Canvas','ui/ProgressBar')
    'CanvasInspector.wang'=@('core/Image','ui/CanvasStage')
    'CanvasModels.wang'=@('core/PngDecode','core/Bmath','core/Scene','ui/Batch','ui/CanvasAsset','ui/ModelView')
    'GameUi.wang'=@('ui/SceneUi','ui/CanvasSystem')
    'QuickKeys.wang'=@('ui/SceneUi')
    'SpineHost.wang'=@('lib/spine/Runtime','graphics/SpineGL')
    'Importer.wang'=@('core/Png')
    'MeshData.wang'=@('core/PngDecode','render/MmdTextures')
    'Texdecode.wang'=@('core/Image','core/PngDecode','core/RasterDecode')
    'MeshMmd.wang'=@('render/MmdSpace')
    'MeshMmdMotion.wang'=@('render/MmdSkin','render/MmdMotion')
    'Models.wang'=@('render/MmdStatic')
    'PanelStorage.wang'=@('ui/CanvasAsset')
}
$editorLibraries=@{
    'AudioPlayer.wang'='winmm|msvcrt'
    'Host.wang'='ole32'
    'LayoutDialog.wang'='comdlg32'
    'PerfStream.wang'='msvcrt'
    'ScriptIde.wang'='advapi32|comdlg32'
    'Texdecode.wang'='shlwapi|ole32|d3d11|d2d1'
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
            if ($unit.Name -ceq 'MeshMmd.wang') { $reviewed+='../../packages/wang-mmd/src/Mmd.wang' }
            if ($unit.Name -ceq 'MeshMmdMotion.wang') { $reviewed+='../../packages/wang-gltf/src/SkinPose.wang' }
            if ($unit.Name -ceq 'Importer.wang') { $reviewed+='../../packages/wang-aseprite/src/lib.wang' }
            if ($unit.Name -ceq 'ScriptIde.wang') { $reviewed+=@('../../packages/BlackEngine-IDE-OpenIdea/src/Arguments.wang','../../packages/BlackEngine-IDE-VSCode/src/Arguments.wang') }
            if ($editorLibraries.ContainsKey($unit.Name)) { $libs+='|'+$editorLibraries[$unit.Name] }
            if ($unit.Name -ceq 'Scene.wang') {
                # Existing GL clear-color declaration takes float32 ABI parameters.
                $source=$source -creplace '(?m)^extern "opengl32\.dll" \{\s*fn GlClearColor\(r:float32,g:float32,b:float32,a:float32\);\s*\}', ''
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
        $platformLibraries=@()
        if ($root -eq $guiRoot) {
            $platformLibraries=[regex]::Matches($source,'Ptr\s*\.\s*Resolve\s*\(\s*"(?:/usr/lib/(?:libobjc\.A|libSystem\.B)\.dylib|/System/Library/Frameworks/(?:AppKit|Foundation|CoreText|CoreGraphics|CoreFoundation|OpenGL)\.framework/[A-Za-z]+|libSystem\.B\.dylib|libGL\.so\.1|libc\.so\.6|libX11\.so\.6|libXft\.so\.2|libfontconfig\.so\.1|libgdk_pixbuf-2\.0\.so\.0|libgobject-2\.0\.so\.0|libglib-2\.0\.so\.0)"\s*,')
        }
        if ($root -eq $editorRoot -and $unit.DirectoryName -eq (Join-Path $editorRoot 'src') -and $unit.Name -ceq 'Texdecode.wang') {
            # Retrieve the active NSOpenGLContext for GUI texture ownership.
            $platformLibraries=[regex]::Matches($source,'Ptr\s*\.\s*Resolve\s*\(\s*"/usr/lib/libobjc\.A\.dylib"\s*,\s*"(?:objc_getClass|sel_registerName|objc_msgSend)"\s*\)')
        }
        if ($root -eq $editorRoot -and $unit.DirectoryName -eq (Join-Path $editorRoot 'src') -and $unit.Name -ceq 'Pointer.wang') {
            $platformLibraries=[regex]::Matches($source,'Ptr\s*\.\s*Resolve\s*\(\s*(?:"/usr/lib/libobjc\.A\.dylib"\s*,\s*"(?:objc_getClass|sel_registerName|objc_msgSend)"|"/System/Library/Frameworks/CoreGraphics\.framework/CoreGraphics"\s*,\s*"CGEventSourceKeyState"|"libX11\.so\.6"\s*,\s*"(?:XGetInputFocus|XQueryPointer|XKeysymToKeycode|XQueryKeymap)")\s*\)')
        }
        # Host.wang is the reviewed POSIX bridge: its dynamic Resolve targets
        # PosixLib() (libSystem.B.dylib on macOS, libc.so.6 on Linux) or a
        # local `lib` alias. Linux may also resolve dlsym in libdl.so.2. No other editor unit may resolve non-literal libs.
        $posix=[regex]::Matches($source,'Ptr\s*\.\s*Resolve\s*\(\s*(?:(?:PosixLib\(\)|lib)\s*,|"libdl\.so\.2"\s*,\s*"dlsym"\s*\))')
        if ($root -ne $editorRoot -or $unit.Name -cne 'Host.wang') { $posix=@() }
        if ($calls.Count -ne ($allowed.Count + $posix.Count + $platformLibraries.Count)) { throw "Review non-system FFI in $unit" }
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
    $hostPlatform = Get-BeHostPlatform
    if (!(Test-BeWangGuiHostBackend -GuiRoot $guiRoot -Platform $hostPlatform)) {
        throw "wang-gui native backend unavailable for host platform '$hostPlatform'"
    }
    Run-Wang test tests --native
    $out=$run.FullName
    $shots=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/shots/gui").FullName
    $exe=Get-BeExecutableName 'wang-gui'
    Invoke-BeBuildBin -Wang $wang -Entry 'examples/hello.wang' -OutDir $out -Root $guiRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 900
    Invoke-BeProcess "$out/$exe" @("$out/frame.bmp") 90
    $bmp=Read-BeBmpInfo "$out/frame.bmp"
    $colors=Get-BeBmpSampleColors $bmp 3
    if ($colors -lt 6) { throw 'Unexpectedly blank GPU readback' }
    $framePng="$shots/frame.png"
    if (!(Convert-BeBmpToPng "$out/frame.bmp" $framePng)) { $framePng="$shots/frame.bmp"; Copy-Item -LiteralPath "$out/frame.bmp" -Destination $framePng -Force }
    "GPU evidence: $framePng ($($bmp.Width)x$($bmp.Height), sampled $colors colors)"
    # A near surface must occlude a later far draw, but not the UI overlay.
    Invoke-BeBuildBin -Wang $wang -Entry 'examples/mesh.wang' -OutDir "$out/mesh" -Root $guiRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 900
    Invoke-BeProcess "$out/mesh/$exe" @("$out/mesh.bmp") 90
    $bmp=Read-BeBmpInfo "$out/mesh.bmp"
    $near=Get-BeBmpPixel $bmp 121 121
    $overlay=Get-BeBmpPixel $bmp 99 85
    if ($near -ne 0x50d698 -or $overlay -ne 0x9676ff) {
        throw ('Unexpected depth or overlay: near={0:X6}, UI={1:X6}' -f $near,$overlay)
    }
    $meshPng="$shots/mesh.png"
    if (!(Convert-BeBmpToPng "$out/mesh.bmp" $meshPng)) { $meshPng="$shots/mesh.bmp"; Copy-Item -LiteralPath "$out/mesh.bmp" -Destination $meshPng -Force }
    "GPU depth and UI overlay passed: $meshPng"
    # Directed HWND message probes remain Windows-only harnesses.
    if ($IsWindows) {
        foreach($probe in 'multi_window_hwnd','studio_hwnd'){
            $dir=Join-Path $out $probe
            Invoke-BeBuildBin -Wang $wang -Entry "tests/$Probe.wang" -OutDir $dir -Root $guiRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 900
            Invoke-BeProcess "$dir/$exe" @("$dir/main.bmp","$dir/second.bmp") 90
            foreach($view in 'main','second'){
                $bmp=Read-BeBmpInfo "$dir/$view.bmp"
                $colors=Get-BeBmpSampleColors $bmp 5
                if($colors -lt 4){throw "Blank GPU readback for $probe $view"}
                $target=Join-Path $shots "$probe-$view.png"
                if (!(Convert-BeBmpToPng "$dir/$view.bmp" $target)) { $target=Join-Path $shots "$probe-$view.bmp"; Copy-Item -LiteralPath "$dir/$view.bmp" -Destination $target -Force }
                "GPU evidence: $target ($($bmp.Width)x$($bmp.Height), sampled $colors colors)"
            }
        }
    } else {
        "Windows HWND probes skipped on $hostPlatform"
    }
} finally { Pop-Location; Close-BeRunCache $run }
Push-Location -LiteralPath $editorRoot
try { Run-Wang check src/main.wang } finally { Pop-Location }
