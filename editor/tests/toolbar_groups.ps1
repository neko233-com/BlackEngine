#requires -Version 7.7
# Disposable project, isolated preferences and a dedicated native HWND only.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..")
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/toolbar-groups-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/工具栏 QA"
$oldWang=$env:WANG_EXE
$oldProfile=$env:LOCALAPPDATA
"Evidence: $out"
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE -or (Test-Path -LiteralPath "$project/Editor/toolbar.beui")) { throw 'Expected a clean template' }
    [IO.File]::WriteAllText("$project/.editor-disposable",'toolbar groups')
    Copy-Item -LiteralPath "$root/examples/Editor" -Destination "$project/Editor" -Recurse
    # Hit the actual 128-row limit including parents. A second parent and a
    # legacy button interrupt the first group before its final, executable item.
    $source=@'
import "ToolbarApi.wang" as ui;
fn main(){
    ui.Dropdown("review","green","Review","审查","top");
    var i:int64=0;
    while(i<123){
        ui.Item("review","check"+ToString(i),"blue","Scene","Audit "+ToString(i),"检查 "+ToString(i));
        i+=1;
    }
    ui.Dropdown("panels","blue","Panels","面板","left");
    ui.Item("panels","log","neutral","Console","Console","控制台");
    ui.Button("classic","neutral","Find","Find","查找");
    ui.Item("review","report","gold","Run","Final checklist","最终报告");
}
'@
    [IO.File]::WriteAllText("$project/Editor/Toolbar.wang",$source)
    & "$Engine/tools/editor-tool.ps1" -Project $project -Command Register
    $catalog="$project/Editor/toolbar.beui"
    if ([IO.File]::ReadAllLines($catalog).Length -ne 129) {throw 'Expected 128 registered rows'}
    $guarded=@($catalog,"$project/assets/main.scene","$project/game.settings.json","$project/player.settings.json")
    $before=(Get-FileHash -LiteralPath $guarded).Hash -join ':'
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/ToolbarGroups.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out | Tee-Object -FilePath "$out/test.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/test.log" -SimpleMatch 'Toolbar groups HWND PASS')) {
        throw "Native toolbar groups probe failed: $out/test.log"
    }
    if ($before -cne ((Get-FileHash -LiteralPath $guarded).Hash -join ':') -or (Test-Path -LiteralPath "$project/build")) {
        throw 'Changed project data or built a player'
    }
    Add-Type -AssemblyName System.Drawing
    $frames=foreach ($name in 'open','hover','keyboard','matches','closed','tail','filtered','pending','chinese') {
        $bmp=[Drawing.Bitmap]::new("$out/$name.bmp")
        try {
            $bmp.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
            # A real highlighted command/confirmation with legible glyphs in
            # the selected hit box, not just a changed log or cursor.
            $hit=Select-String -LiteralPath "$out/test.log" -Pattern "^GPU $name (\d+) (\d+) (\d+) (\d+) "
            $m=$hit.Matches[0].Groups
            $x=[int]$m[1].Value
            $y=[int]$m[2].Value
            $width=[int]$m[3].Value
            $height=[int]$m[4].Value
            $ink=0
            $background=0
            $fill=if ($name -eq 'pending') {0x783d34} elseif ($name -eq 'closed') {0x284334} else {0x31516e}
            for ($j=$y;$j -lt $y+$height;$j++) {
                for ($i=$x;$i -lt $x+$width;$i++) {
                    $pixel=$bmp.GetPixel($i,$j)
                    if (($pixel.ToArgb() -band 0xffffff) -eq $fill) { $background++ }
                    if ($pixel.R -gt 160 -and $pixel.G -gt 160 -and $pixel.B -gt 160) { $ink++ }
                }
            }
            if ($background -lt $width*$height*0.5 -or $ink -lt 20) {throw "Missing highlight or glyphs on $name ($background / $ink)"}
            $frame=(Get-FileHash -LiteralPath "$out/$name.png").Hash
            [ordered]@{name=$name;width=$bmp.Width;height=$bmp.Height;rowY=$y;ink=$ink;fill=$background;sha256=$frame}
        } finally { $bmp.Dispose() }
    }
    if (($frames.sha256 | Sort-Object -Unique).Count -ne $frames.Count) { throw 'Repeated framebuffer capture' }
    $frames | ConvertTo-Json | Set-Content -LiteralPath "$out/frames.json"
    "Toolbar groups WGL evidence: $out"
} finally {
    $env:WANG_EXE=$oldWang
    $env:LOCALAPPDATA=$oldProfile
    Pop-Location
}
