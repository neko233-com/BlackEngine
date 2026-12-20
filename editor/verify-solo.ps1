#requires -Version 7.7
param([string]$Engine="$PSScriptRoot/..",[string]$Wang=$env:WANG_EXE,[switch]$Aspects,[switch]$Split,[switch]$Damage)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
if ($Damage) {$Split=$true}
if ($Aspects -and $Split) { throw 'Run -Split and -Aspects in separate sessions' }
function ProjectContent([string]$Path) {
    # Editor Play builds a new native executable. Only exclude generated
    # output, never the project settings, device catalog, assets or scripts.
    $files=Get-ChildItem -Force -LiteralPath $Path | Where-Object {
        $_.Name -notin 'build','.wang-tmp','target','dist'
    } | ForEach-Object {
        if ($_.LinkType) {throw 'Unexpected link in disposable project'}
        if ($_.PSIsContainer) {Get-ChildItem -LiteralPath $_.FullName -Recurse -Force -File}
        else {$_}
    }
    ($files | Sort-Object FullName | ForEach-Object {
        if ($_.LinkType) {throw 'Unexpected linked file in disposable project'}
        $_.FullName+':'+(Get-FileHash -LiteralPath $_.FullName).Hash
    }) -join [Environment]::NewLine
}
. "$PSScriptRoot/tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$old=$env:WANG_EXE
$prev=$env:LOCALAPPDATA
Push-Location $PSScriptRoot
try {
    $env:WANG_EXE=$Wang
    $out=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/solo-$([guid]::NewGuid().ToString('N'))").FullName
    "Evidence: $out"
    $project="$out/星海 Solo"
    $id='demo3d'
    if ($Damage) {
        & "$Engine/tools/new-damage-game.ps1" -Project $project
    } else {
        & "$Engine/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project
    }
    if ($LASTEXITCODE) {throw 'Create failed'}
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $app=(Get-Content "$project/player.settings.json" -Raw|ConvertFrom-Json).applicationId
    $options=@()
    if ($Split) {
        $options=@('--split')
        if ($Damage) { $options=@('--damage') }
        $before=ProjectContent $project
    }
    if ($Aspects) {
        $catalog=Get-Content -LiteralPath "$project/assets/devices.json" -Raw | ConvertFrom-Json
        $phone=@($catalog.devices | Where-Object name -CEQ 'iPhone 18 Pro')
        if ($phone.Count -ne 1 -or $phone[0].width -le 0 -or $phone[0].height -le $phone[0].width) {
            throw 'Missing portrait iPhone 18 Pro in project device catalog'
        }
        $options=@('--aspects',$phone[0].width,$phone[0].height)
        $before=ProjectContent $project
    }
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Solo.wang' -OutDir "$out/bin" -Root $PSScriptRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profiles").FullName
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out @options | Tee-Object -FilePath "$out/session.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/session.log" -SimpleMatch 'Solo Game PASS')) {throw 'Native solo test failed'}
    $root="$env:LOCALAPPDATA/BlackEngine/EditorPlayers/$app"
    if (Test-Path "$root/p2") {throw 'Solo created another account'}
    $profile=Get-Content "$root/p1/player.json" -Raw|ConvertFrom-Json
    if ($profile.playerId -cne 'p1' -or $profile.applicationId -cne $app -or $profile.pid -ne 0 -or $profile.revision -ne 1 -or !(Test-Path "$root/p1/state.bin")) {throw 'Invalid final P1 profile'}
    $session=Get-Content -LiteralPath "$out/session.log"
    $size=@($session -match '^Solo editor ')
    if ($size.Count -ne 1 -or $size[0] -notmatch '^Solo editor (\d+) (\d+)$') { throw 'Missing native Editor client dimensions' }
    $editorWidth=[int]$Matches[1]; $editorHeight=[int]$Matches[2]
    if ($editorWidth -lt 1920 -or $editorHeight -lt 1080) { throw "Undersized Editor client: $($size[0])" }
    $clients=@($session | ForEach-Object {if ($_ -match '^Client (\d+) .*\/playing\.bmp$') {$Matches[1]}})
    if ($clients.Count -ne 1 -or !(Select-String "$root/p1/BlackEngine/Games/$app/logs/player.log" -Pattern "pid=$($clients[0]) event=wgl value=0 renderer=.+")) {throw 'Missing native WGL journal'}
    $view=@($session | Where-Object { $_.StartsWith('Viewport ') } | Sort-Object -Unique)
    if ($view.Count -ne 1 -or $view[0] -notmatch '^Viewport (\d+) (\d+)$') {throw 'Invalid full pane'}
    $x0=[int]$Matches[1]; $y0=[int]$Matches[2]
    $parent=[Drawing.Bitmap]::new("$out/editor.bmp")
    $child=[Drawing.Bitmap]::new("$out/paused.bmp")
    $childWidth=$child.Width; $childHeight=$child.Height
    try {
        if ($parent.Width -ne $editorWidth -or $parent.Height -ne $editorHeight -or
            $x0+$childWidth -gt $editorWidth -or $y0+$childHeight -gt $editorHeight) {
            throw 'Paused Editor or native Game bounds do not match the measured client'
        }
        if ($Split -and ($x0 -ne 8 -or $y0+$childHeight -ne $editorHeight-38)) { throw 'Incorrect split Game position' }
        $same=0; $samples=0; $colors=[Collections.Generic.HashSet[int]]::new()
        for ($y=0;$y -lt $child.Height;$y+=4) {
            for ($x=0;$x -lt $child.Width;$x+=4) {
                $pixel=$child.GetPixel($x,$y).ToArgb() -band 0xffffff
                if (($parent.GetPixel($x0+$x,$y0+$y).ToArgb() -band 0xffffff) -eq $pixel) {$same++}
                [void]$colors.Add($pixel)
                $samples++
            }
        }
        if ($same -lt $samples*0.99 -or $colors.Count -lt 24) {throw 'Missing embedded player'}
        "Paused viewport $same/$samples samples match, $($colors.Count) colors"
    } finally {$parent.Dispose();$child.Dispose()}
    $hashes=[ordered]@{}
    $captures=@('startup','playing','returned','paused','paused-hold','step','step-hold','resume','editor')
    if ($Split) {
        if ((ProjectContent $project) -cne $before) { throw 'Split preview changed the project' }
        if ("Solo Split PASS $($clients[0])" -notin $session) { throw 'Split views did not keep the original player' }
        $stats=@($session -match '^Split stats ')
        if ($stats.Count -ne 1 -or $stats[0] -notmatch '^Split stats (\d+) (\d+) (\d+) (\d+) ([1-9]\d*) ([1-9]\d*)$') {
            throw 'Missing live FPS / Present samples'
        }
        $sx=[int]$Matches[1]; $sy=[int]$Matches[2]; $sw=[int]$Matches[3]; $sh=[int]$Matches[4]
        $captures+='scene-editor','scene-workspace','stats','stats-editor','stats-workspace','stopped'
        # These are actual parent HWND captures, not composites assembled from
        # the two layers. Check both the upper Scene and embedded client.
        foreach ($label in 'scene','stats') {
            $parent=[Drawing.Bitmap]::new("$out/$label-editor.bmp")
            $name=if ($label -eq 'scene') {'returned'} else {'stats'}
            $child=[Drawing.Bitmap]::new("$out/$name.bmp")
            try {
                $parent.Save("$out/$label-editor.png",[Drawing.Imaging.ImageFormat]::Png)
                $left=$x0; $top=$y0
                if ($label -eq 'stats') {
                    $left=$sx; $top=$sy
                    if ($child.Width -ne $sw -or $child.Height -ne $sh -or $sw -ge $childWidth -or $sh -ge $childHeight) {
                        throw '16:9 / 75% Stats did not resize the native child'
                    }
                }
                $palette=[Collections.Generic.HashSet[int]]::new()
                for ($y=175;$y -lt $y0-122;$y+=4) {
                    for ($x=88;$x -lt $childWidth-80;$x+=4) {
                        [void]$palette.Add($parent.GetPixel($x,$y).ToArgb() -band 0xffffff)
                    }
                }
                if ($palette.Count -lt 16) { throw "Scene missing in $label-editor.bmp" }
                $same=0; $total=0
                $colors=[Collections.Generic.HashSet[int]]::new()
                for ($y=1;$y -lt $child.Height;$y+=4) {
                    for ($x=1;$x -lt $child.Width;$x+=4) {
                        $pixel=$child.GetPixel($x,$y).ToArgb() -band 0xffffff
                        [void]$colors.Add($pixel)
                        if (($parent.GetPixel($left+$x,$top+$y).ToArgb() -band 0xffffff) -eq $pixel) {$same++}
                        $total++
                    }
                }
                # The unpaused client may advance between PrintWindow calls.
                if ($same -lt $total/2 -or $colors.Count -lt 24) { throw "Game missing in $label-editor.bmp" }
                "Split $label Scene colors=$($palette.Count) Game colors=$($colors.Count) parent match=$same/$total"
            } finally { $parent.Dispose(); $child.Dispose() }
        }
    }
    if ($Aspects) {
        if ((ProjectContent $project) -cne $before) {throw 'Playing with aspect ratios changed project content'}
        if (!(Select-String -LiteralPath "$out/session.log" -Pattern "^Solo Aspects PASS $($clients[0])$")) {
            throw 'Aspect test did not finish on the original player PID'
        }
        $fitted='phone','rotated','maximized','restored','unrotated'
        $fits=@($session -match '^Fit ')
        if ($fits.Count -ne $fitted.Count) { throw 'Missing fitted Game bounds' }
        $captures+='phone-menu','free'
        foreach ($label in $fitted) { $captures+=$label,"$label-editor" }
    }
    foreach ($name in $captures) {
        $bitmap=[Drawing.Bitmap]::new("$out/$name.bmp")
        try {
            # Parent HWND and workspace readbacks are full physical frames.
            # Phone, scaled and maximized Game captures are independent HWNDs.
            if ($name -like '*-editor' -or $name -in 'startup','editor','scene-workspace','stats-workspace','stopped','phone-menu') {
                if ($bitmap.Width -ne $editorWidth -or $bitmap.Height -ne $editorHeight) {
                    throw "$name is not a full Editor readback: $($bitmap.Width)x$($bitmap.Height), expected ${editorWidth}x$editorHeight"
                }
            } elseif ($name -in 'playing','returned','paused','paused-hold','step','step-hold','resume','free') {
                if ($bitmap.Width -ne $childWidth -or $bitmap.Height -ne $childHeight) {
                    throw "$name has different native Free Aspect bounds"
                }
            }
            if ($Aspects -and ($name -eq 'free' -or $name -in $fitted)) {
                $full=$null
                if ($name -ne 'free') {
                    $fit=$fits[[array]::IndexOf($fitted,$name)]
                    if ($fit -notmatch '^Fit \d+:\d+ wide=\w+ (\d+) (\d+) (\d+) (\d+)$') { throw "Invalid bounds: $fit" }
                    $left=[int]$Matches[1]; $top=[int]$Matches[2]
                    if ($bitmap.Width -ne [int]$Matches[3] -or $bitmap.Height -ne [int]$Matches[4] -or
                        $left+$bitmap.Width -gt $editorWidth -or $top+$bitmap.Height -gt $editorHeight) {
                        throw "Invalid fitted client readback: $name"
                    }
                    $full=[Drawing.Bitmap]::new("$out/$name-editor.bmp")
                }
                $colors=[Collections.Generic.HashSet[int]]::new()
                $same=0; $samples=0
                try {
                    for ($y=1;$y -lt $bitmap.Height;$y+=3) {
                        for ($x=1;$x -lt $bitmap.Width;$x+=3) {
                            $rgb=$bitmap.GetPixel($x,$y).ToArgb() -band 0xffffff
                            [void]$colors.Add($rgb)
                            if ($full -and ($full.GetPixel($left+$x,$top+$y).ToArgb() -band 0xffffff) -eq $rgb) { $same++ }
                            $samples++
                        }
                    }
                    if ($full -and $same -lt $samples*0.99) { throw "Fitted Game missing in $name-editor.bmp ($same/$samples)" }
                } finally { if ($full) { $full.Dispose() } }
                if ($colors.Count -lt 12) {throw "Missing paused player pixels: $name"}
                "$name paused viewport: $($bitmap.Width)x$($bitmap.Height), $($colors.Count) colors"
            }
            $bitmap.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
            $hashes[$name]=(Get-FileHash "$out/$name.png").Hash
        } finally {$bitmap.Dispose()}
    }
    # Inspect the Game region, not the chrome. Startup must not be a black
    # rectangle and both live samples must show the actual rendered scene.
    foreach ($name in 'startup','playing','returned') {
        $sample=[Drawing.Bitmap]::new("$out/$name.bmp")
        try {
            $palette=[Collections.Generic.HashSet[int]]::new()
            $cx=$sample.Width/2; $cy=$sample.Height/2
            if ($name -eq 'startup') {
                $cx=$x0+$childWidth/2; $cy=$y0+$childHeight/2
            }
            for ($y=[int]$cy-80;$y -lt $cy+80;$y+=2) {
                for ($x=[int]$cx-156;$x -lt $cx+156;$x+=2) {
                    [void]$palette.Add($sample.GetPixel($x,$y).ToArgb() -band 0xffffff)
                }
            }
            if ($palette.Count -lt 6) {throw "Blank $name viewport"}
            "$name viewport: $($palette.Count) colors"
        } finally { $sample.Dispose() }
    }
    if ($hashes.playing -eq $hashes.returned) {throw 'Player did not advance after returning from Scene'}
    $hashes|ConvertTo-Json|Tee-Object -FilePath "$out/pixels.json"
    if ($hashes.paused -ne $hashes['paused-hold'] -or $hashes.step -ne $hashes['step-hold']) {throw 'Paused GPU frame advanced'}
    if ($Aspects) {
        # Compare only after returning to the exact same client dimensions.
        if ($hashes.phone -ne $hashes.unrotated -or $hashes.rotated -ne $hashes.restored -or $hashes.paused -ne $hashes.free) {
            throw 'Paused pixels changed after restoring phone, rotated or Free Aspect geometry'
        }
        if ($hashes.phone -eq $hashes.rotated -or $hashes.rotated -eq $hashes.maximized) {
            throw 'Rotation or maximization did not change the rendered frame'
        }
    }
    if ($hashes.step -eq $hashes.paused -or $hashes.resume -eq $hashes.step -or $hashes.playing -eq $hashes.paused) {throw 'Gameplay failed to advance'}
    if ((Get-Process Game -ErrorAction Ignore|Where-Object Path -eq "$project\build\player\Game.exe")) {throw 'Orphan player'}
} finally {
    $env:WANG_EXE=$old
    $env:LOCALAPPDATA=$prev
    Pop-Location
}
