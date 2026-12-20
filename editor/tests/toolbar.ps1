#requires -Version 7.7
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
$engine=(Get-Item "$root/..").FullName
$out=[IO.Directory]::CreateDirectory("$root/build/toolbar-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/Game"
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$w=Resolve-EditorCompiler
"Evidence: $out"
$old=$env:WANG_EXE
$oldProfile=$env:LOCALAPPDATA
Push-Location $root
try {
    $env:WANG_EXE=$w
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    [IO.File]::WriteAllText("$project/.editor-disposable","test")
    Copy-Item -LiteralPath "$root/examples/Editor" -Destination "$project/Editor" -Recurse
    $source=@"
import "ToolbarApi.wang" as ui;
fn main(){
    ui.Place("report","gold","Run","Review","报告","left");
    ui.Place("other","green","Run","Count","计数","right");
    ui.Place("extra","neutral","Run","Check","检查","menu");
    ui.Place("invisible","blue","Run","Hidden","隐藏","hidden");
    ui.Button("classic","blue","Find","Search","查找");
}
"@
    $file="$project/Editor/Toolbar.wang"
    $catalog="$project/Editor/toolbar.beui"
    foreach ($id in 'other','extra','invisible') {Copy-Item "$project/Editor/Commands/Report.wang" "$project/Editor/Commands/$id.wang"}
    Set-Content -LiteralPath $file -Value $source
    & "$engine/tools/editor-tool.ps1" -Project $project -Command Register
    $hash=(Get-FileHash $catalog).Hash
    Set-Content -LiteralPath $file -Value $source.Replace('"left"','"invalid"')
    $refused=$false
    try { & "$engine/tools/editor-tool.ps1" -Project $project -Command Register }
    catch { if ($_.Exception.Message -notmatch 'Invalid toolbar command'){ throw }; $refused=$true }
    if (!$refused -or $hash -cne (Get-FileHash $catalog).Hash){throw 'Failed registration changed toolbar'}
    Set-Content -LiteralPath $file -Value $source
    Invoke-BeBuildBin -Wang $w -Entry 'tests/Toolbar.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    [void][IO.Directory]::CreateDirectory("$out/bin/fonts")
    Copy-Item "$guiRoot/fonts/private/*.ttf" "$out/bin/fonts"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    & "$out/bin/BlackEngine-Editor.exe" $project $engine $out | Tee-Object "$out/test.log"
    if ($LASTEXITCODE){throw 'Native tool test failed'}
    Add-Type -AssemblyName System.Drawing
    $bmp=[Drawing.Bitmap]::new("$out/layout.bmp")
    try { $bmp.Save("$out/layout.png",[Drawing.Imaging.ImageFormat]::Png) } finally { $bmp.Dispose() }
} finally {
    Pop-Location
    $env:WANG_EXE=$old
    $env:LOCALAPPDATA=$oldProfile
}
