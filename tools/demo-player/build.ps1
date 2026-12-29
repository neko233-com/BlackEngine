#requires -Version 7.5
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][ValidateSet('demo2d','demo3d')][string]$Id,
    [Parameter(Mandatory)][string]$OutFile,
    [switch]$Verify
)
$ErrorActionPreference='Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'platform: native demo player requires Windows x64'
}
. "$PSScriptRoot/../wang.ps1"
. "$PSScriptRoot/../windows/msvc.ps1"
$wang=Get-Wang
$runtime=if ($env:WANG_AOT_SRC) { (Get-Item -LiteralPath $env:WANG_AOT_SRC).FullName }
         else { [IO.Path]::GetFullPath("$PSScriptRoot/../../../wang/crates/wang-aot/src") }
foreach ($file in 'runtime.c','runtime_types.c','sync_runtime.c','log_runtime.c') {
    if (![IO.File]::Exists("$runtime/$file")) { throw "Missing matching Wang AOT runtime source: $file (set WANG_AOT_SRC)" }
}
function Plain-Path($Path) {
    $item=Get-Item -Force -LiteralPath $Path
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing link: $Path" }
    return $item
}
function Copy-Sources($Source,$Dest) {
    $null=Plain-Path $Source
    $null=[IO.Directory]::CreateDirectory($Dest)
    foreach ($item in Get-ChildItem -LiteralPath $Source -Force) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked source: $item" }
        if ($item.PSIsContainer) { Copy-Sources $item.FullName "$Dest/$($item.Name)" }
        elseif ($item.Extension -eq '.wang') { Copy-Item -LiteralPath $item.FullName -Destination $Dest }
    }
}
$projectPath=(Plain-Path $Project).FullName
$settings=& "$PSScriptRoot/../read-game-settings.ps1" -Project $projectPath
$title,$speed,$palette,$width,$height=$settings.title,$settings.speed,$settings.palette,$settings.width,$settings.height
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if ([IO.Path]::GetFileName($dest) -ine 'Game.exe') { throw 'Expected output file Game.exe' }
$folder=[IO.Path]::GetDirectoryName($dest)
$build=[IO.Path]::GetFullPath("$projectPath/build")
foreach ($path in $build,$folder) {
    if ([IO.Path]::Exists($path)) { $null=Plain-Path $path }
    $null=[IO.Directory]::CreateDirectory($path)
}
$stagePath="$build/be-game"
if ([IO.Path]::Exists($stagePath)) {
    $null=Plain-Path $stagePath
    Remove-Item -LiteralPath $stagePath -Recurse -Force
}
$stage=[IO.Directory]::CreateDirectory($stagePath).FullName
$objectCacheRoot="$build/.be-build-cache"
try {
    $svg="$projectPath/assets/icon.svg"
    $icons="$PSScriptRoot/../../assets/branding/default"
    if ([IO.Path]::Exists("$projectPath/assets")) { $null=Plain-Path "$projectPath/assets" }
    if ([IO.Path]::Exists($svg)) {
        $null=Plain-Path $svg
        $icons="$stage/icons"
        & "$PSScriptRoot/../icon.ps1" -Svg $svg -OutDir $icons
    }
    $plan=& "$PSScriptRoot/../project-graph.ps1" -Project $projectPath
    & "$PSScriptRoot/../cook-scene.ps1" -Scene $plan.MainScene -Tint $plan.MainTint -OutFile "$stage/main.bemesh"
    Copy-Item -LiteralPath "$icons/app.ico" -Destination "$stage/app.ico"
    Copy-Item -LiteralPath "$PSScriptRoot/../windows/BlackEngine.manifest" -Destination "$stage/BlackEngine.manifest"
    Push-Location -LiteralPath $stage
    try {
        @('1 24 "BlackEngine.manifest"','1 ICON "app.ico"','303 RCDATA "main.bemesh"') | Set-Content -LiteralPath game.rc -Encoding ascii
        & $rc /nologo /fo game.res game.rc
        if ($LASTEXITCODE) { throw 'Failed to embed Windows icon' }
    } finally { Pop-Location }
    Copy-Sources "$projectPath/src" "$stage/src"
    if (![IO.File]::Exists("$stage/src/main.wang")) { throw 'Missing template entry src/main.wang' }
    @('[package]','name="game"','version="1.0.0"','entry="adapter.wang"') | Set-Content -LiteralPath "$stage/wang.toml"
    Copy-Item -LiteralPath "$PSScriptRoot/$Id.wang.in" -Destination "$stage/adapter.wang"
    # The host calls the generated C entry once to initialize Wang globals.
    # Retain ABI methods in the reachability graph without running gameplay,
    # the project's offline replay, or writing into the binary probe pipe.
    Add-Content -LiteralPath "$stage/adapter.wang" -Value @'

fn main() {
    if (false) {
        const s = tick(initial(), 0, 0, 0, 0);
        pixels(s, view(0), Ptr.Null(), 0);
        score(s);
        position(s);
        mode(s);
        option(s, 0);
        pilot(s);
    }
}
'@
    try { Invoke-BeProcess $wang @('check',"$stage/src/main.wang") 120 }
    catch { throw "Wang game check failed: $_" }
    try {
        $objectBuild=Invoke-BeBuildBin -Wang $wang -Entry "$stage/adapter.wang" -OutDir "$stage/obj" `
            -ExtraArgs @('--mode','app','--backend','native','--no-plugins') -TimeoutSeconds 600 `
            -ArtifactName 'game.obj' -Root $stage -CacheRoot $objectCacheRoot
    } catch { throw "Wang native object emission failed: $_" }
    if (![IO.File]::Exists("$stage/obj/game.obj")) { throw 'Wang native object emission failed' }
    # Only validated integers are emitted, including the UTF-16 title.
    $units=($title.ToCharArray() | ForEach-Object {[int]$_}) -join ','
    $type=if ($Id -eq 'demo2d') {2} else {3}
    & "$PSScriptRoot/emit.ps1" -Stage $stage -TitleUnits $units -Kind $type -Speed $speed -Palette $palette -Width $width -Height $height
    $compiler="$vc/bin/Hostx64/x64/cl.exe"
    $flags=@('/nologo','/MT','/O2','/utf-8','/guard:cf','/Gy',"/I$vc/include","/I$include/ucrt","/I$include/shared","/I$include/um")
    $objects=@("$stage/obj/game.obj","$stage/game.res")
    foreach ($unit in 'arena','runtime_types','log_runtime','sync_runtime') {
        $src=if ($unit -eq 'arena') { "$stage/arena.c" } else { "$runtime/$unit.c" }
        & $compiler @flags /c /TC /DWANG_FREESTANDING "/I$runtime" "/Fo$stage/$unit.obj" $src
        if ($LASTEXITCODE) { throw "Native runtime compile failed: $unit" }
        $objects+="$stage/$unit.obj"
    }
    $exe="$stage/Game.exe"
    $link=@('/MANIFEST:NO','/SUBSYSTEM:WINDOWS','/MACHINE:X64','/OPT:REF','/OPT:ICF','/DYNAMICBASE','/NXCOMPAT','/HIGHENTROPYVA','/GUARD:CF',
            "/LIBPATH:$vc/lib/x64", "/LIBPATH:$lib/ucrt/x64", "/LIBPATH:$lib/um/x64",'user32.lib','gdi32.lib','ws2_32.lib')
    & $compiler @flags /std:c++17 /EHsc "/Fo$stage/host.obj" "/Fe$exe" "$stage/host.cpp" @objects /link @link
    if ($LASTEXITCODE) { throw 'Native game link failed' }
    $reader=[Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($exe))
    try {
        $pe=$reader.PEHeaders
        if ($reader.HasMetadata -or $pe.CoffHeader.Machine -ne 'Amd64' -or $pe.PEHeader.Subsystem -ne 'WindowsGui') { throw 'Expected native GUI PE' }
    } finally { $reader.Dispose() }
    if ($Verify) {
        # The ICO stores lossless PNG images. Check the exact selected
        # payloads as well as the Win32 resource loaded in the running game.
        $image=[Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($exe))
        foreach ($edge in 16,32,48,256) {
            $png=[IO.File]::ReadAllBytes("$icons/icon-$edge.png")
            if (!$image.Contains([Text.Encoding]::Latin1.GetString($png),[StringComparison]::Ordinal)) {
                throw "Missing $edge px application icon in Game.exe"
            }
        }
        "Windows icon 16/32/48/256 verified sha256=$((Get-FileHash -LiteralPath "$icons/icon-256.png").Hash)"
        & "$PSScriptRoot/probe.ps1" -Exe $exe -OutputDir $folder -Kind $type -Speed $speed -Palette $palette -Width $width -Height $height
    }
    [IO.File]::Move($exe,$dest,$true)
    "Game=$dest native=Cranelift-x64 template=$Id speed=$speed palette=$palette size=$($width)x$height sha256=$((Get-FileHash -LiteralPath $dest).Hash)"
} finally {
    $owned=Plain-Path $stage
    if ($owned.Parent.FullName -ne $build -or $owned.Name -ne 'be-game') { throw 'Unexpected staging directory' }
    Remove-Item -LiteralPath $owned.FullName -Recurse -Force
}
