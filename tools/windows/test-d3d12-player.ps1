#requires -Version 7.5
# Build two real packages. Inspect their MSI payloads and run each PE from
# an isolated hidden probe with its own profile. No installation or global input.
param([ValidateSet('both','demo2d','demo3d')][string]$Template='both',[switch]$MarkersOnly)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/renderer-probe.ps1"
function Test-Markers {
    $wgl="WGL renderer: GPU 4.6"+[char]10+'BE3 GL_TEXTURE_2D_ARRAY depth=2 required=2'
    $dx="D3D12 renderer: GPU hardware=1 featureLevel=12_0"+[char]10+'BE3 D3D12_TEXTURE2DARRAY depth=2 required=2'
    $null=Get-PlayerRenderer $wgl wgl
    $null=Get-PlayerRenderer $dx d3d12
    $cases=@(
        ,@('wgl',$dx)
        ,@('wgl',$wgl.Replace('GPU','GDI Generic'))
        ,@('d3d12',$wgl)
        ,@('d3d12',$dx.Replace('GPU','Microsoft Basic Render Driver'))
        ,@('d3d12',$dx.Replace('GPU','WARP'))
        ,@('d3d12',$dx.Replace('hardware=1','hardware=0'))
        ,@('d3d12',$dx.Replace('featureLevel=12_0','featureLevel=11_0'))
        ,@('d3d12',$dx.Replace('D3D12_TEXTURE2DARRAY','GL_TEXTURE_2D_ARRAY'))
        ,@('d3d12',$dx.Replace('required=2','required=3'))
        ,@('d3d12',$dx.Replace('D3D12 renderer','WGL renderer'))
        ,@('d3d12',($dx+[char]10+$wgl))
        ,@('d3d12',($dx+[char]10+$dx))
    )
    foreach ($case in $cases) {
        try { $null=Get-PlayerRenderer -Log $case[1] -GraphicsBackend $case[0] }
        catch {
            if ($_.Exception.Message -notmatch '^(Expected exactly one|Invalid or software|Bad D3D12_)') { throw }
            continue
        }
        throw "Unexpected renderer acceptance: $case"
    }
    "PASS renderer markers: two accepted, $($cases.Count) rejected"
}
Test-Markers
if ($MarkersOnly) { return }
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Windows x64 required' }
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$PSScriptRoot/msvc.ps1"
. "$PSScriptRoot/read-frame.ps1"
$wix=if ($env:WIX_EXE) { $env:WIX_EXE }
    elseif (Test-Path "$root/build/wix5/wix.exe") { "$root/build/wix5/wix.exe" }
    else { (Get-Command wix -CommandType Application).Source }
$out=[IO.Directory]::CreateDirectory("$root/build/d3d12-player/$([guid]::NewGuid().ToString('N'))").FullName
"Evidence: $out"

# These interior points in the pinned, 960x540 start frames must remain
# recognisable. Unlike a nonblank check, this catches inverted rows and R/B.
function Assert-Orientation([string]$Path,[bool]$Sprites) {
    $bmp=[Drawing.Bitmap]::new($Path)
    try {
        if ($bmp.Width -ne 960 -or $bmp.Height -ne 540) { throw 'Wrong capture size' }
        if ($Sprites) {
            $warm=$bmp.GetPixel(90,30)  # health
            $cool=$bmp.GetPixel(90,45)  # charge
        } else {
            $warm=$bmp.GetPixel(480,180) # distant crystal
            $cool=$bmp.GetPixel(480,295) # platform beneath the actor
        }
        if ($warm.R -lt 190 -or $warm.B -gt 135 -or $warm.R -le $warm.G -or
            $cool.R -gt 155 -or $cool.G -lt 175 -or $cool.B -lt 190) {
            throw "Wrong frame orientation, palette or channel order: $warm / $cool"
        }
    } finally { $bmp.Dispose() }
}

# Inspect the packaged image as data, never load the EXE into this process.
function Read-FxcShader([System.Reflection.PortableExecutable.PEReader]$Pe,[int]$Resource) {
    $table=$Pe.PEHeaders.PEHeader.ResourceTableDirectory
    $r=$Pe.GetSectionData($table.RelativeVirtualAddress).GetReader(0,$table.Size).ReadBytes($table.Size)
    $pos=0
    foreach ($key in 10,$Resource,-1) { # RCDATA, numeric ID, unique language
        $count=[int][BitConverter]::ToUInt16($r,$pos+12)+[BitConverter]::ToUInt16($r,$pos+14)
        $entries=@(for ($i=0; $i -lt $count; $i++) {
            $entry=$pos+16+8*$i
            if ($key -eq -1 -or [BitConverter]::ToUInt32($r,$entry) -eq $key) { $entry }
        })
        if ($entries.Count -ne 1) { throw "Expected unique RCDATA/$Resource" }
        $next=[BitConverter]::ToInt32($r,$entries[0]+4)
        if (($next -lt 0) -ne ($key -ge 0)) { throw 'Malformed PE shader directory' }
        $pos=$next -band 0x7fffffff
    }
    $rva=[BitConverter]::ToInt32($r,$pos)
    $size=[BitConverter]::ToInt32($r,$pos+4)
    if ($size -lt 44 -or $size -gt 1MB) { throw "Invalid RCDATA/$Resource size" }
    $blob=$Pe.GetSectionData($rva).GetReader(0,$size).ReadBytes($size)
    $count=[BitConverter]::ToInt32($blob,28)
    if ([Text.Encoding]::ASCII.GetString($blob,0,4) -cne 'DXBC' -or [BitConverter]::ToInt32($blob,20) -ne 1 -or
        [BitConverter]::ToInt32($blob,24) -ne $size -or $count -lt 3 -or $count -gt 64) {
        throw "Invalid DXBC header in RCDATA/$Resource"
    }
    # Reject two copies of the same stage, not just two matches for the DXBC magic.
    $profile,$token=if ($Resource -eq 305) { 'vs_5_0',0x10050 } else { 'ps_5_0',0x50 }
    $tags=@(for ($i=0; $i -lt $count; $i++) {
        $start=[BitConverter]::ToInt32($blob,32+4*$i)
        if ($start -lt 32+4*$count -or $start -gt $size-8) { throw 'Invalid DXBC chunk offset' }
        $length=[BitConverter]::ToInt32($blob,$start+4)
        if ($length -lt 0 -or $length -gt $size-$start-8) { throw 'Invalid DXBC chunk size' }
        $tag=[Text.Encoding]::ASCII.GetString($blob,$start,4)
        if ($tag -cin 'SHEX','SHDR') {
            if ($length -lt 12 -or [BitConverter]::ToUInt32($blob,$start+8) -ne $token -or
                [BitConverter]::ToUInt32($blob,$start+12)*4 -ne $length) { throw "Invalid $profile in RCDATA/$Resource" }
        }
        $tag
    })
    if (@($tags -cmatch '^(SHEX|SHDR)$').Count -ne 1 -or 'ISGN' -cnotin $tags -or 'OSGN' -cnotin $tags) {
        throw "Missing $profile program or signatures"
    }
    [ordered]@{resource=$Resource;profile=$profile;bytes=$size;sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($blob))}
}

function Get-ShaderReport([string]$Exe) {
    # Also catch UTF-16 source. Compiled reflection may contain symbol names, not declarations.
    $text=[Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($Exe)).Replace([string][char]0,'')
    if ($text -match 'cbuffer\s+Player\s*:|Texture2DArray\s*<\s*float4\s*>|(?:VSMain|PSMain)\s*\(|:\s*SV_(Position|Target)') {
        throw 'Found embedded HLSL declarations in the release image'
    }
    $pe=[System.Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($Exe))
    try {
        Read-FxcShader $pe 305
        Read-FxcShader $pe 306
    } finally { $pe.Dispose() }
}

function Assert-Package([string]$Id,[string]$Dir) {
    $bin="$Dir/windows"
    $exe="$bin/BlackEnginePlayer.exe"
    $msi=@(Get-ChildItem -LiteralPath $bin -Filter '*.msi' -File)
    if ($msi.Count -ne 1) { throw 'Expected one packaged MSI' }
    & $wix msi decompile -x "$Dir/payload" -o "$Dir/installer.wxs" $msi[0].FullName
    if ($LASTEXITCODE) { throw 'MSI extraction failed' }
    $contents=@(Get-ChildItem "$Dir/payload" -File -Recurse | Get-FileHash)
    foreach ($item in 'BlackEnginePlayer.exe','update-bundle.ps1','update-player.ps1') {
        if ((Get-FileHash -LiteralPath "$bin/$item").Hash -cnotin $contents.Hash) { throw "MSI omitted or changed $item" }
    }
    $imports=& "$vc/bin/Hostx64/x64/dumpbin.exe" /nologo /dependents $exe
    if ($LASTEXITCODE) { throw 'dumpbin failed' }
    $imports | Set-Content "$Dir/imports.txt"
    $names=@($imports.Trim() -match '^[\w.-]+\.dll$')
    $required='d3d12.dll','dxgi.dll'
    if ([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($exe)).Contains('BE_TEST_DX_LOSS')) {
        throw 'Shipping executable contains the private device removal probe'
    }
    foreach ($dll in $required) {
        if ($dll -notin $names) { throw "Missing PE import: $dll" }
    }
    if ($names -match '^(opengl32|d3d11|vulkan-1|WebView2Loader|mscoree)\.dll$') { throw "Unexpected graphics or VM dependency: $names" }
    # Check the PE's own imports only. A system graphics driver may load a compiler itself.
    if ($names -match '^(d3dcompiler_.*|dxcompiler)\.dll$') { throw "Unexpected shader compiler import: $names" }
    $shaders=Get-ShaderReport $exe

    $gameProof=Get-Content -Raw "$bin/evidence/game.json" | ConvertFrom-Json
    $settings=Get-Content -Raw "$bin/evidence/settings.json" | ConvertFrom-Json
    $frames=Get-Content -Raw "$bin/evidence/frames.json" | ConvertFrom-Json
    if (!$gameProof.reference -or !$settings.staleRejected -or !$settings.badChunkRejected -or
        !$settings.pinnedMain -or $settings.gpuReuses -ne 3) { throw 'Missing template-specific gameplay/update proof' }
    $sprites=$Id -eq 'demo2d'
    $moveTag=$sprites ? 'sprites-move' : 'game-move'
    $game=$true
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $frameWidth=960
    $frameHeight=540
    $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
    $start.UseShellExecute=$false
    $start.WindowStyle='Hidden'
    $start.CreateNoWindow=$true
    $start.WorkingDirectory=$Dir
    $start.Environment['LOCALAPPDATA']=[IO.Directory]::CreateDirectory("$Dir/profile").FullName
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    try {
        $initial=Read-Frame initial 0 -Png
        $before=$frame.Clone()
        $loaded=@($proc.Modules | Where-Object { $_.ModuleName -in $required })
        foreach ($dll in $required) {
            $lib=@($loaded | Where-Object ModuleName -eq $dll)
            if ($lib.Count -ne 1 -or [IO.Path]::GetDirectoryName($lib[0].FileName) -ine [Environment]::SystemDirectory) {
                throw "Not using the system $dll"
            }
        }
        $null=Read-Frame focus 65
        $null=Read-Frame right -VirtualKey 68 -Press
        $null=Read-Frame tick8 -ElapsedNs 133333334
        $null=Read-Frame tick16 -ElapsedNs 133333334
        $moved=Read-Frame tick24 -ElapsedNs 133333334 -Png
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(5000) -or $proc.ExitCode) { throw 'Packaged native player failed to exit' }
        $playerLog=$trace.GetAwaiter().GetResult()
        $renderer=Get-PlayerRenderer $playerLog d3d12
        Get-GameTrace 0
    } finally {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $trace.GetAwaiter().GetResult() | Set-Content "$Dir/renderer.txt"
        $proc.Dispose()
    }
    if ($initial -eq $moved -or $initial -cne ($frames | Where-Object tag -eq 'base').sha256 -or
        $moved -cne ($frames | Where-Object tag -eq $moveTag).sha256) { throw 'Release no longer reproduces build readbacks' }
    Assert-Orientation "$Dir/initial.png" $sprites
    $expected=$sprites ? 82.4 : 1.92
    if ([Math]::Abs($states.tick24.x-$expected) -gt 0.001) { throw 'Input did not move the player as expected' }
    $inks=[Collections.Generic.HashSet[int]]::new()
    $changed=0
    # Compare RGB, ignoring alpha, sampling the whole drawable at 2x2 intervals.
    for ($y=0;$y -lt $frameHeight;$y+=2) {
        for ($x=0;$x -lt $frameWidth;$x+=2) {
            $i=4*($y*$frameWidth+$x)
            $rgb=[BitConverter]::ToInt32($frame,$i) -band 0xFFFFFF
            if ($rgb -ne ([BitConverter]::ToInt32($before,$i) -band 0xFFFFFF)) { $changed++ }
            [void]$inks.Add($rgb)
        }
    }
    if ($inks.Count -lt 12 -or $changed -lt 25) { throw "Insufficient color or motion: $($inks.Count)/$changed" }
    [ordered]@{
        template=$Id;renderer=$renderer;imports=$names;loaded=$loaded.FileName;shaders=$shaders
        msi=(Get-FileHash $msi[0].FullName).Hash;exe=(Get-FileHash $exe).Hash
        colors=$inks.Count;changedSamples=$changed;readbacks=$frames.Count;replay=$metrics
    } | ConvertTo-Json -Depth 6 | Set-Content "$Dir/report.json"
    "PASS $Id $($renderer.Backend) $($renderer.Adapter) readbacks=$($frames.Count) colors=$($inks.Count) changed=$changed"
}
foreach ($id in 'demo2d','demo3d') {
    if ($Template -ne 'both' -and $Template -ne $id) { continue }
    $dir=[IO.Directory]::CreateDirectory("$out/$id").FullName
    & "$root/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project "$dir/game"
    if ($LASTEXITCODE) { throw "Template failed: $id" }
    & "$root/tools/player.ps1" windows -Project "$dir/game" -GraphicsBackend d3d12 -OutDir "$dir/windows" *> "$dir/build.log"
    Assert-Package $id $dir
}
