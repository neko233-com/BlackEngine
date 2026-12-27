#requires -Version 7.7
# Package the native Editor against a verified public compiler. This is a
# source-workspace Edition and does not build or install the full engine.
[CmdletBinding()]
param([string]$WangExe,[Parameter(Mandatory)][string]$OutDir)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$editor=Split-Path -Parent $PSScriptRoot
$engine=Split-Path -Parent $editor
. "$PSScriptRoot/resolve-compiler.ps1"
. "$engine/tools/resolve-gui.ps1"
if(!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64'){
    throw 'This Editor package requires a native macOS arm64 host'
}
$lock=Get-BeEditorRelease
$wang=Resolve-EditorCompiler $WangExe
$hostLibrary=Join-Path (Split-Path -Parent $wang) 'libwang_host.dylib'
$pin=$lock.assets['macos-arm64']
function Assert-WangRelease {
    if((Get-BeSha256File $wang) -cne $pin.compilerSha256 -or (Get-BeSha256File $hostLibrary) -cne $pin.hostSha256){
        throw "Select the verified Wang $($lock.version) macOS arm64 release binary with -WangExe"
    }
}
Assert-WangRelease
$version=Invoke-BeProcess $wang @('--version') 15 -SlotWaitSeconds 25
if(($version -join "`n").Trim() -cne "wang $($lock.version)"){throw 'Editor language version does not match the release record'}
$gui=Get-BeGuiRoot -Editor $editor
$guiPin=Read-BeGuiPin ([IO.File]::ReadAllText("$editor/wang.toml")) ([IO.File]::ReadAllText("$editor/wang.lock"))
$output=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
if([IO.Path]::Exists($output) -or ![IO.Directory]::Exists((Split-Path -Parent $output))){
    throw 'Choose a new Editor output directory with an existing parent'
}
$work=New-BeRunCache
try{
    $temp=$work.FullName
    $name="BlackEngine-Editor-macos-arm64-wang-$($lock.version)"
    $stage=[IO.Directory]::CreateDirectory("$temp/$name").FullName
    $bin=[IO.Directory]::CreateDirectory("$stage/bin").FullName
    $compiler=[IO.Directory]::CreateDirectory("$stage/compiler").FullName
    Push-Location -LiteralPath $editor
    try{
        $build=Invoke-BeBuildBin -Wang $wang -Entry 'src/main.wang' -Root $editor -LockedEditor -RequireOwnership `
            -OutDir "$temp/native" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    }finally{Pop-Location}
    Assert-WangRelease
    Copy-Item -LiteralPath $build.Exe.FullName -Destination "$bin/BlackEngine-Editor"
    Copy-BeSourceEditorFonts $gui $bin -WithLicenses
    Copy-Item -LiteralPath $wang -Destination "$compiler/wang"
    Copy-Item -LiteralPath $hostLibrary -Destination "$compiler/libwang_host.dylib"
    Copy-Item -LiteralPath "$engine/../wang/LICENSE" -Destination "$compiler/LICENSE"
    Copy-Item -LiteralPath "$PSScriptRoot/run-packaged.ps1" -Destination "$stage/Run-Editor.ps1"
    Copy-Item -LiteralPath "$editor/wang-release.json" -Destination "$stage/wang-release.json"
    $fixture=Join-Path $temp 'demo3d'
    $null=& "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $fixture
    $capture=[IO.Directory]::CreateDirectory("$temp/capture").FullName
    $previous=$env:LOCALAPPDATA
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$temp/profile").FullName
    Push-Location -LiteralPath $fixture
    try{
        $null=Invoke-BeProcess "$bin/BlackEngine-Editor" @('--engine',$engine,'--project',$fixture,'--smoke',$capture) 70 -SlotWaitSeconds 25 -EditorShell
    }finally{Pop-Location;$env:LOCALAPPDATA=$previous}
    . "$engine/scripts/bmp.ps1"
    $frame=Read-BeBmpInfo "$capture/scene.bmp"
    if((Get-BeBmpSampleColors $frame 11) -lt 12 -or !(Convert-BeBmpToPng "$capture/scene.bmp" "$temp/editor-smoke.png")){
        throw 'Editor smoke did not produce a viewable GPU frame'
    }
    [ordered]@{schema='be.editor-build/1';target='macos-arm64';edition='source-workspace'
        wangVersion=$lock.version;wangTag=$lock.tag;wangCommit=$lock.commit;compilerSha256=$pin.compilerSha256
        guiTag=$guiPin.Tag;guiCommit=$guiPin.Commit;editorSha256=(Get-BeSha256File "$bin/BlackEngine-Editor")
        verificationHz=60;clientWidth=$frame.Width;clientHeight=$frame.Height} | ConvertTo-Json -Compress |
        Set-Content -LiteralPath "$stage/editor-build.json" -NoNewline
    $zip="$temp/$name.zip"
    & /usr/bin/ditto -c -k --keepParent $stage $zip
    if($LASTEXITCODE){throw 'Could not archive the Editor while retaining executable permissions'}
    $final=[IO.Directory]::CreateDirectory($output).FullName
    [IO.File]::Move($zip,"$final/$name.zip")
    [IO.File]::Move("$temp/editor-smoke.png","$final/editor-smoke.png")
    Copy-Item -LiteralPath "$stage/editor-build.json" -Destination "$final/editor-build.json"
    [ordered]@{ok=$true;archive="$final/$name.zip";wangVersion=$lock.version;releaseTag=$lock.tag
        sha256=(Get-BeSha256File "$final/$name.zip");proof="$final/editor-smoke.png";receipt="$final/editor-build.json"}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $work}
