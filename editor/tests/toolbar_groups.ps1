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
    [void][IO.Directory]::CreateDirectory("$project/Editor/Commands")
    Copy-Item -LiteralPath "$root/examples/Editor/wang.toml" -Destination "$project/Editor"
    Copy-Item -LiteralPath "$root/examples/Editor/Commands/Report.wang" -Destination "$project/Editor/Commands/report.wang"
    # Mix two groups and a button at the actual 128-row limit.
    $rows=@(
        'BEUI1'
        'review|green|Dropdown|Review|审查|top'
        foreach ($n in 0..122) {"check$n|blue|Scene|Audit $n|检查 $n|group:review"}
        'panels|blue|Dropdown|Panels|面板|left'
        'log|neutral|Console|Console|控制台|group:panels'
        'classic|neutral|Find|Find|查找|top'
        'report|gold|Run|Final checklist|最终报告|group:review'
    )
    $catalog="$project/Editor/toolbar.beui"
    [IO.File]::WriteAllText($catalog,($rows -join "`n").Replace('|',"`t")+"`n")
    if ([IO.File]::ReadAllLines($catalog).Length -ne 129) {throw 'Expected 128 static rows'}
    $guarded=@($catalog,"$project/assets/main.scene","$project/game.settings.json","$project/player.settings.json")
    $before=(Get-FileHash -LiteralPath $guarded).Hash -join ':'
    $build=Invoke-BeBuildBin -Wang $Wang -Entry 'tests/ToolbarGroups.wang' -OutDir "$out/bin" -Root $root -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    Invoke-BeProcess $build.Exe.FullName @($project,$Engine,$out) 180 -SlotWaitSeconds 30 -EditorShell | Tee-Object -FilePath "$out/test.log"
    if (!(Select-String -LiteralPath "$out/test.log" -SimpleMatch 'Toolbar groups HWND PASS')) {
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
            $fill=if ($name -eq 'pending') {0x783d34} elseif ($name -eq 'closed') {0x284334} else {0x324f72}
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
