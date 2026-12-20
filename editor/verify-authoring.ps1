#requires -Version 7.7
param([string]$Engine="$PSScriptRoot/..",[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
. "$PSScriptRoot/tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$fonts=(Get-Item -LiteralPath "$guiRoot/fonts/private").FullName
$old=$env:WANG_EXE
$prev=$env:LOCALAPPDATA
Push-Location $PSScriptRoot
try {
    $env:WANG_EXE=$Wang
    $out=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/authoring-$([guid]::NewGuid().ToString('N'))").FullName
    "Evidence: $out"
    $project="$out/星海 Studio"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) {throw 'Create failed'}
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $scene="$project/assets/main.scene"
    $settings=(Get-FileHash "$project/game.settings.json").Hash
    $app=(Get-FileHash "$project/player.settings.json").Hash
    Copy-Item $scene "$out/original.json"
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Authoring.wang' -OutDir "$out/bin" -Root $PSScriptRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
    [void][IO.Directory]::CreateDirectory("$out/bin/fonts")
    foreach ($face in (Get-Content "$fonts/manifest.json" -Raw | ConvertFrom-Json)) {
        if ($face.file -cnotin 'NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf' -or
            $face.license -cnotin 'OFL-NotoSansSC.txt','OFL-NotoSerifSC.txt') {throw 'Unexpected private font manifest'}
        Copy-Item "$fonts/$($face.file)","$fonts/$($face.license)" "$out/bin/fonts"
        if ((Get-FileHash "$out/bin/fonts/$($face.file)").Hash -cne $face.sha256) {throw 'Font identity mismatch'}
    }
    # Exercise the native open + inspect route with a separate fixture;
    # corrupt paths must fail closed, even if the old scene exists.
    $fixture="$out/scene-compat"
    Copy-Item -LiteralPath $project -Destination $fixture -Recurse
    $meta="$fixture/blackengine.project.json"
    $modern="$fixture/assets/main.scene"
    $legacy="$fixture/assets/game.scene.json"
    $source=[IO.File]::ReadAllText($meta)
    $fields=$source | ConvertFrom-Json -AsHashtable
    if ($fields.scene -cne 'assets/main.scene' -or (Test-Path -LiteralPath $legacy)) {throw 'Unexpected default scene'}
    function Check-Scene([string]$Label,[string]$Target='') {
        $record=& "$out/bin/BlackEngine-Editor.exe" $fixture $Engine $out inspect
        $code=$LASTEXITCODE
        if (!$Target) {
            if ($code -ne 2) {throw "$Label was not rejected, exit=$code"}
        } else {
            if ($code -ne 0) {throw "$Label rejected: $record"}
            $row=$record | ConvertFrom-Json
            if ($row.file -cne $Target -or $row.revision -ne (Get-FileHash -LiteralPath "$fixture/$Target").Hash) {throw "Wrong scene: $Label"}
        }
        "$Label exit=$code scene=$Target" | Tee-Object -FilePath "$out/manifest.log" -Append
    }
    Check-Scene 'default' 'assets/main.scene'
    Copy-Item -LiteralPath $modern -Destination $legacy
    Check-Scene 'explicit wins' 'assets/main.scene'
    [void]$fields.Remove('scene')
    $oldManifest=$fields | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($meta,$oldManifest)
    Check-Scene 'ambiguous legacy'
    [IO.File]::Move($modern,"$fixture/main-copy")
    Check-Scene 'legacy' 'assets/game.scene.json'
    [IO.File]::WriteAllText($meta,$source)
    Check-Scene 'modern missing'
    [void](New-Item -ItemType HardLink -Path $modern -Target $legacy)
    Check-Scene 'linked scene'
    [IO.File]::Delete($modern)
    [IO.File]::Move("$fixture/main-copy",$modern)
    foreach ($invalid in @('null','""','"assets/game.scene.json"','"assets/../assets/main.scene"','"assets/main.scene","scene":"assets/main.scene"')) {
        [IO.File]::WriteAllText($meta,'{"scene":'+$invalid+','+$oldManifest.Substring(1))
        Check-Scene "bad declaration $invalid"
    }
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out | Tee-Object -FilePath "$out/session.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/session.log" -SimpleMatch 'Authoring PASS')) {throw "Native authoring test failed $LASTEXITCODE"}
    if ((Get-FileHash "$project/game.settings.json").Hash -ne $settings -or (Get-FileHash "$project/player.settings.json").Hash -ne $app) {throw 'Non-scene settings changed'}
    $original=Get-Content "$out/original.json" -Raw | ConvertFrom-Json -AsHashtable
    $current=Get-Content $scene -Raw | ConvertFrom-Json -AsHashtable
    if ($original.nodes[0].id -ne 0 -or $original.nodes[0].name -cne 'deck') {throw 'Unexpected demo3d scene'}
    $original.nodes[0].name='Deck 北'
    $original.nodes[0].position=@(0.25,-0.2,0.5)
    $original.nodes[0].scale=@(7.1,0.5,7.2)
    if (($original|ConvertTo-Json -Depth 64 -Compress) -cne ($current|ConvertTo-Json -Depth 64 -Compress)) {throw 'A field changed outside the inspector edits'}
    foreach ($phase in 'initial','project','scene-source','png-selected','png-open','preview-closed','scene-wide','game-wide','restored','picked','perspective','empty','filter','menu','duplicate','inspector','saved') {
        $image=[Drawing.Bitmap]::new("$out/$phase.bmp")
        try { $image.Save("$out/$phase.png",[Drawing.Imaging.ImageFormat]::Png) }
        finally { $image.Dispose() }
    }
    $hits=Get-Content "$out/session.log"
    $proof=[ordered]@{}
    foreach ($check in @(
        @{phase='filter'; hit='TreeSearch'; color=0x86bde4},
        @{phase='menu'; hit='pick\d+'; color=0x323232},
        @{phase='inspector'; hit='edit:scaleZ'; color=0x86bde4}
    )) {
        $rect=$hits | Where-Object {$_ -match "^hit $($check.hit) "} | Select-Object -Last 1
        if (!$rect -or $rect -notmatch '^hit \S+ (\d+) (\d+) (\d+) (\d+)$') {throw "Missing hit $($check.hit)"}
        $x=[int]$Matches[1];$y=[int]$Matches[2];$w=[int]$Matches[3];$h=[int]$Matches[4]
        $image=[Drawing.Bitmap]::new("$out/$($check.phase).png")
        try {
            $accent=0;$text=0
            for($j=$y;$j -lt $y+$h;$j++){
                for($i=$x;$i -lt $x+$w;$i++){
                    $pixel=$image.GetPixel($i,$j)
                    if (($pixel.ToArgb() -band 0xffffff) -eq $check.color){$accent++}
                    elseif ($pixel.R -gt 120 -and $pixel.G -gt 120 -and $pixel.B -gt 120){$text++}
                }
            }
            if($accent -lt $w -or $text -lt 10){throw "Missing active or text pixels at $rect : $accent / $text"}
            $proof[$check.phase]=[ordered]@{bounds=@($x,$y,$w,$h);accent=$accent;text=$text}
        } finally { $image.Dispose() }
    }
    # Verify both panels visibly reflect the hit, not only the selected ID.
    $selected=[Drawing.Bitmap]::new("$out/picked.png")
    $empty=[Drawing.Bitmap]::new("$out/empty.png")
    try {
        foreach ($field in 'picked-row','edit:name') {
            $rect=$hits | Where-Object {$_ -match "^hit $field "} | Select-Object -First 1
            if (!$rect -or $rect -notmatch '^hit \S+ (\d+) (\d+) (\d+) (\d+)$') { throw "Missing pick hit: $field" }
            $x=[int]$Matches[1];$y=[int]$Matches[2];$w=[int]$Matches[3];$h=[int]$Matches[4]
            $afterY=$y
            if ($field -eq 'picked-row') {
                $other=$hits | Where-Object {$_ -match '^hit empty-row '} | Select-Object -First 1
                if (!$other -or $other -notmatch "^hit empty-row $x (\d+) $w $h$") {throw "Missing unselected row for $rect"}
                $afterY=[int]$Matches[1]
            }
            $text=0;$cleared=0;$changed=0
            for($j=$y;$j -lt $y+$h;$j++) {
                for($i=$x;$i -lt $x+$w;$i++) {
                    $before=$selected.GetPixel($i,$j)
                    $after=$empty.GetPixel($i,$afterY+$j-$y)
                    if ($before.ToArgb() -ne $after.ToArgb()) {$changed++}
                    if ($before.R -gt 120 -and $before.G -gt 120 -and $before.B -gt 120) {$text++}
                    if ($after.R -gt 120 -and $after.G -gt 120 -and $after.B -gt 120) {$cleared++}
                }
            }
            if ($text -lt 10 -or $changed -lt $w*$h*0.5) {throw "Missing visible selection: $field"}
            if ($field -eq 'edit:name' -and $cleared -ne 0) {throw 'Inspector did not clear'}
            $proof[$field]=[ordered]@{bounds=@($x,$y,$w,$h);afterY=$afterY;textBefore=$text;textAfter=$cleared;changed=$changed}
        }
    } finally {$selected.Dispose();$empty.Dispose()}
    function Viewport([string]$Name) {
        $line=$hits | Where-Object { $_ -match "^viewport $Name " } | Select-Object -First 1
        if (!$line -or $line -notmatch '^viewport \S+ (\d+) (\d+) (\d+) (\d+)$') { throw "No $Name viewport" }
        return @([int]$Matches[1],[int]$Matches[2],[int]$Matches[3],[int]$Matches[4])
    }
    $regular=Viewport normal
    foreach ($name in 'after-esc','after-double','restored') {
        $expected=$regular
        if ($name -eq 'after-double') {
            # Game retains its own aspect toolbar and 8 px insets after restore.
            $expected=@(($regular[0]+8),134,($regular[2]-16),($regular[3]-48))
        }
        if (((Viewport $name) -join ',') -ne ($expected -join ',')) { throw "Dock failed to restore on $name" }
    }
    $base=[Drawing.Bitmap]::new("$out/restored.png")
    try {
        foreach ($phase in 'scene-wide','game-wide') {
            $wide=Viewport $phase
            $image=[Drawing.Bitmap]::new("$out/$phase.png")
            try {
                if ($wide[2]*$wide[3] -lt 1.8*$regular[2]*$regular[3]) {throw "No large $phase pane"}
                $pixels=0;$changed=0;$inks=[Collections.Generic.HashSet[int]]::new()
                # Sample only parts of the expanded 3D surface that used to
                # belong to the tree, Inspector and Project, not toolbar text.
                for($y=$wide[1]+60;$y -lt ($wide[1]+$wide[3]-36);$y+=4) {
                    for($x=$wide[0]+4;$x -lt ($wide[0]+$wide[2]-4);$x+=4) {
                        if ($x -ge $regular[0] -and $x -lt $regular[0]+$regular[2] -and $y -lt $regular[1]+$regular[3]) { continue }
                        $rgb=$image.GetPixel($x,$y).ToArgb() -band 0xffffff
                        if (($base.GetPixel($x,$y).ToArgb() -band 0xffffff) -ne $rgb) {$changed++}
                        [void]$inks.Add($rgb);$pixels++
                    }
                }
                if ($pixels -lt 5000 -or $changed -lt $pixels*0.6 -or $inks.Count -lt 20) {throw "Insufficient GPU coverage $phase $changed/$pixels colors=$($inks.Count)"}
                $proof[$phase]=[ordered]@{normal=$regular;expanded=$wide;outsideOldPane=$pixels;changed=$changed;colors=$inks.Count}
            } finally {$image.Dispose()}
        }
    } finally {$base.Dispose()}
    $proof|ConvertTo-Json -Depth 4|Set-Content "$out/pixels.json"
    "Saved to temporary project: $scene"
} finally {
    $env:WANG_EXE=$old
    $env:LOCALAPPDATA=$prev
    Pop-Location
}
