#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$DockOnly,[switch]$WaitForForeground,[switch]$SceneOnly,[switch]$AllowForeground)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
if ($SceneOnly -and ($DockOnly -or $WaitForForeground)) {throw "Use -SceneOnly on its own"}
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/layout-ui-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/工作区 QA"
"Layout evidence: $out"
function ProjectSnapshot {
    # Include relative paths as well as content: a stray preference file,
    # renamed asset or a newly created directory must also fail the check.
    Get-ChildItem -LiteralPath $project -Force -Recurse | Sort-Object FullName | ForEach-Object {
        if ($_.LinkType) { throw "Unexpected project link: $($_.FullName)" }
        $name=[IO.Path]::GetRelativePath($project,$_.FullName)
        if ($_.PSIsContainer) { "D $name" }
        else { "F $name $((Get-FileHash -LiteralPath $_.FullName).Hash)" }
    }
}
function CheckFrame([string]$name,[int]$width,[int]$height,[int]$left,[int]$rightWidth,[int]$dock,[string]$log) {
    if ($name -eq 'boundary') {
        if ($width -ne 1110 -or $height -ne 683) {throw 'Missing minimum-pane boundary case'}
    } elseif ($name -in 'reopened','wideperf','quadsplit','quadperf') {
        if ($width -ne 2560 -or $height -ne 1440) {throw "Expected QHD client on $name"}
    } elseif ($width -ne 1920 -or $height -ne 1080) {throw "Expected Full HD client on $name"}
    $bmp=[Drawing.Bitmap]::new("$out/$name.bmp")
    try {
        if ($bmp.Width -ne $width -or $bmp.Height -ne $height) { throw "Wrong GPU size on $name" }
        $bmp.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
        $right=$width-$rightWidth
        $bottom=$height-$dock
        if ($name -in 'natural','tele','classic','returned','hidden','grid') {
            # Compare only the Scene canvas. Toolbar labels, status text and
            # the live Game preview cannot satisfy this pixel test.
            $split=Select-String -LiteralPath $log -Pattern '^Split regions (\d+) '
            $end=[int]$split.Matches[0].Groups[1].Value-40
            $reference=if ($name -eq 'classic') {'tele'} elseif ($name -eq 'natural') {'split'} else {'natural'}
            $base=[Drawing.Bitmap]::new("$out/$reference.bmp")
            try {
                $changed=0
                for ($y=158;$y -lt $bottom-38;$y+=2) {
                    for ($x=64;$x -lt $end;$x+=2) {
                        if ($base.GetPixel($x,$y).ToArgb() -ne $bmp.GetPixel($x,$y).ToArgb()) {$changed++}
                    }
                }
                if ($name -in 'tele','classic','hidden') {
                    if ($changed -lt 150) { throw "No visible Scene change on $name ($changed)" }
                } elseif ($changed -ne 0) { throw "Scene did not restore on $name ($changed)" }
                return [ordered]@{frame=$name;width=$width;height=$height;reference=$reference;changed=$changed}
            } finally { $base.Dispose() }
        }
        if ($name -like '*perf') {
            # Check the real active stroke, plus label pixels on all four
            # tabs. The probe clicked each registered HWND target in turn.
            $record=@(Select-String -LiteralPath $log -Pattern "^Perf tab $name (\d+) (\d+) (\d+) (\d+)$")
            if ($record.Count -ne 1) {throw "Missing tab bounds on $name"}
            $g=$record[0].Matches[0].Groups
            $x=[int]$g[1].Value; $y=[int]$g[2].Value
            $w=[int]$g[3].Value; $h=[int]$g[4].Value
            $active=0
            for ($i=1;$i -lt $w-1;$i++) {
                if (($bmp.GetPixel($x+$i,$y+1).ToArgb() -band 0xffffff) -eq 0x649dce) {$active++}
            }
            if ($active -ne $w-2) {throw "Performance selection obscured on $name"}
            $text=foreach ($index in 0..3) {
                $start=$x-(3-$index)*($w+1)
                $ink=0
                for ($j=$y+4;$j -lt $y+$h-4;$j++) {
                    for ($i=$start+3;$i -lt $start+$w-2;$i++) {
                        if ($bmp.GetPixel($i,$j).G -gt 135) {$ink++}
                    }
                }
                if ($ink -lt 20) {throw "Blank dock tab $index on $name"}
                $ink
            }
            return [ordered]@{frame=$name;width=$width;height=$height;active=$active;tabInk=$text}
        }
        if ($name -in 'split','quadsplit') {
            # Read the new topology's independently reported absolute hit
            # origins; the classic divider geometry below does not apply.
            $match=@(Select-String -LiteralPath $log -Pattern '^Split regions (\d+) (\d+) (\d+) (\d+)$')
            if ($match.Count -ne 1) {throw 'Missing split layout geometry'}
            $g=$match[0].Matches[0].Groups
            $tree=[int]$g[1].Value
            $projectTab=[int]$g[2].Value
            $properties=[int]$g[3].Value
            $gameTab=[int]$g[4].Value
            $regions=[ordered]@{
                scene=@(0,56,$tree,$gameTab)
                game=@(0,$gameTab,$tree,($height-28))
                hierarchy=@($tree,56,$projectTab,($height-28))
                project=@($projectTab,56,($properties-20),($height-28))
                inspector=@($properties,56,$width,($height-28))
            }
            $areas=[ordered]@{}
            foreach ($id in $regions.Keys) {
                $x0,$y0,$x1,$y1=$regions[$id]
                if ($x1-$x0 -lt 100 -or $y1-$y0 -lt 120) {throw "Collapsed split pane: $id"}
                $ink=0
                $colors=[Collections.Generic.HashSet[int]]::new()
                for ($y=$y0+3;$y -lt $y1-4;$y+=3) {
                    for ($x=$x0+3;$x -lt $x1-4;$x+=3) {
                        $pixel=$bmp.GetPixel($x,$y)
                        [void]$colors.Add($pixel.ToArgb())
                        if ($pixel.G -gt 135) {$ink++}
                    }
                }
                if ($ink -lt 8 -or $colors.Count -lt 12) {throw "Blank split pane: $id"}
                $areas[$id]=[ordered]@{bright=$ink;colors=$colors.Count;bounds=$regions[$id]}
            }
            return [ordered]@{frame=$name;width=$width;height=$height;panes=$areas}
        }
        # The menu intentionally obscures some of the divider pixels.
        if ($name -eq 'menu') {
            # All four live thumbnails have different blue viewport areas.
            # Empty slots have none. Check real framebuffer data, not labels.
            $areas=foreach ($row in 0..6) {
                $pixels=0
                foreach ($x in ($width-69)..($width-26)) {
                    foreach ($y in (69+32*$row)..(90+32*$row)) {
                        if (($bmp.GetPixel($x,$y).ToArgb() -band 0xffffff) -eq 0x5084b0) { $pixels++ }
                    }
                }
                $pixels
            }
            if (($areas[0..3] | Measure-Object -Minimum).Minimum -lt 20 -or
                ($areas[0..3] | Sort-Object -Unique).Count -ne 4 -or
                ($areas[4..6] | Measure-Object -Sum).Sum -ne 0) { throw "Invalid layout miniatures: $areas" }
            return
        }
        $hits=[ordered]@{left=0;right=0;dock=0}
        # Require a dark separator with contrasting panel pixels nearby,
        # not just the app background or an uncleared framebuffer.
        for ($i=0;$i -lt 100;++$i) {
            $y=110+[int](($bottom-130)*$i/100)
            $x=16+[int](($right-32)*$i/100)
            if (($bmp.GetPixel($left+2,$y).ToArgb() -band 0xffffff) -eq 0x151515 -and
                ($bmp.GetPixel($left-7,$y).ToArgb() -band 0xffffff) -ne 0x151515) { $hits.left++ }
            if (($bmp.GetPixel($right-2,$y).ToArgb() -band 0xffffff) -eq 0x151515 -and
                ($bmp.GetPixel($right+7,$y).ToArgb() -band 0xffffff) -ne 0x151515) { $hits.right++ }
            if (($bmp.GetPixel($x,$bottom+2).ToArgb() -band 0xffffff) -eq 0x151515 -and
                ($bmp.GetPixel($x,$bottom-7).ToArgb() -band 0xffffff) -ne 0x151515) { $hits.dock++ }
        }
        foreach ($id in $hits.Keys) {
            if ($hits[$id] -lt 80) { throw "Divider $id missing on $name ($($hits[$id])/100)" }
        }
        [ordered]@{frame=$name;width=$width;height=$height;left=$left;right=$rightWidth;dock=$dock;pixels=$hits}
    } finally { $bmp.Dispose() }
}
$previous=$env:LOCALAPPDATA
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/LayoutUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) { throw 'Disposable project creation failed' }
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $before=@(ProjectSnapshot)
    Add-Type -AssemblyName System.Drawing
    $stages=if ($SceneOnly) { 'scene' } elseif ($DockOnly) { 'dock' } else { 'create','locked','boundary','reopen','reset' }
    $frames=foreach ($stage in $stages) {
        $lock=$null
        if ($stage -eq 'locked') {
            $profiles=@(Get-ChildItem -LiteralPath "$out/local" -Recurse -File -Filter '*.bel')
            if ($profiles.Count -ne 1) { throw 'Expected exactly one project layout' }
            $path=$profiles[0].FullName
            $hash=(Get-FileHash -LiteralPath $path).Hash
            $lock=[IO.File]::Open($path,'Open','Read','None')
        }
        try {
            $focusArgs=@()
            if ($WaitForForeground -and $stage -in 'create','locked') { $focusArgs=@('--wait-foreground') }
            & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out $stage @focusArgs | Tee-Object -FilePath "$out/$stage.log" | Out-Host
        } finally { if ($lock) { $lock.Dispose() } }
        if ($stage -in 'locked','boundary' -and (Get-FileHash -LiteralPath $path).Hash -ne $hash) {
            throw "Unexpected preference change during $stage"
        }
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$stage.log" -SimpleMatch "Layout HWND PASS $stage")) {
            throw "Native layout stage failed: $out/$stage.log"
        }
        if (Compare-Object $before @(ProjectSnapshot) -CaseSensitive) { throw "Project changed during $stage" }
        foreach ($roi in Select-String -LiteralPath "$out/$stage.log" -Pattern '^GPU ([a-z]+) (\d+) (\d+) (\d+) (\d+) (\d+)$') {
            $r=$roi.Matches[0].Groups
            $frame=CheckFrame $r[1].Value $r[2].Value $r[3].Value $r[4].Value $r[5].Value $r[6].Value "$out/$stage.log"
            if ($stage -eq 'boundary') {
                if ($frame.frame -ne 'boundary') {throw 'Unexpected negative-case readback'}
                $frame | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/boundary.json"
            } elseif ($frame) { $frame }
        }
    }
    if ($SceneOnly) {
        if (($frames.frame -join ',') -cne 'split,natural,tele,classic,returned,hidden,grid,splitperf') {throw 'Missing Scene evidence'}
        $frames | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/scene.json"
        "Scene WGL PASS: Full HD initial Persp, lens profiles, grid, unchanged project. $out"
        return
    }
    if ($DockOnly) {
        if (($frames.frame -join ',') -cne 'splitperf,classicperf,wideperf,quadperf') {throw 'Missing dock evidence'}
        $frames | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/dock.json"
        "Dock-only PASS: native Full HD and QHD, both layouts. No divider drag evidence. $out"
        return
    }
    if (!(Test-Path -LiteralPath "$out/boundary.json")) {throw 'Missing independent negative-case evidence'}
    if (($frames.frame -join ',') -cne 'split,natural,tele,classic,returned,hidden,grid,splitperf,default,classicperf,custom,review,inspect,locked,reopened,wideperf,quadsplit,quadperf,recalled') { throw 'Missing GPU evidence' }
    if ((Get-FileHash "$out/menu.bmp").Hash -eq (Get-FileHash "$out/custom.bmp").Hash) { throw 'No menu drawn' }
    $frames | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/pixels.json"
    "Layout WGL PASS: Full HD and QHD, 2 by 3 and Classic, dock tabs, lenses, grid, commit, cancellation, presets, slots, locked preference, reset and project bytes. Separate minimum-pane boundary session. $out"
} finally { $env:LOCALAPPDATA=$previous; Pop-Location }
