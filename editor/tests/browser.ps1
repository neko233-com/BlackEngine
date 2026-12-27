#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE,[switch]$AllowForeground)
$ErrorActionPreference='Stop'
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$null=Get-BeGuiRoot $root
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/browser-$([guid]::NewGuid().ToString('N'))").FullName
$proj=[IO.Directory]::CreateDirectory("$out/测试 项目").FullName
foreach ($name in 'assets/中文素材','assets/Data/inner','assets/Partial','src','Editor','private') { [void][IO.Directory]::CreateDirectory("$proj/$name") }
$src=Get-Item -LiteralPath "$root/../assets/sprites.png"
Copy-Item -LiteralPath $src.FullName -Destination "$proj/assets/中文素材/Sprite.png"
Copy-Item -LiteralPath $src.FullName -Destination "$proj/private/outside.png"
Copy-Item -LiteralPath "$root/../assets/branding/default/app.ico" -Destination "$proj/assets/中文素材/App.ico"
[IO.File]::WriteAllText("$proj/assets/中文素材/Flag.svg",'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 40"><rect width="80" height="40" fill="#12dbac"/><path d="M0 0L20 20L0 40Z" fill="#284eaa"/></svg>')
Copy-Item -LiteralPath $src.FullName -Destination "$out/sample.png"
$null=New-Item -ItemType HardLink -Path "$proj/assets/hardlink.png" -Target "$out/sample.png"
$null=New-Item -ItemType HardLink -Path "$proj/assets/Partial/hardlink.png" -Target "$out/sample.png"
$null=New-Item -ItemType Junction -Path "$proj/assets/linked-folder" -Target "$proj/private"
$sparse=@{'large.bin'=3GB; 'limit.WAV'=32MB; 'oversize.wav'=(32MB+1)}
try {
    [IO.File]::WriteAllText("$out/.browser-fixture",'Disposable browser input')
    [IO.File]::WriteAllText("$out/next.txt",'updated')
    [IO.File]::WriteAllText("$out/next.svg",'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 80"><rect width="40" height="80" fill="#284eaa"/></svg>')
    [IO.File]::WriteAllText("$proj/assets/Data/inner/note.txt",('x'*1536))
    [IO.File]::WriteAllText("$proj/assets/Partial/note.txt",'skipped')
    foreach ($name in $sparse.Keys) {
        $huge="$proj/assets/$name"
        [IO.File]::Create($huge).Dispose()
        & fsutil sparse setflag $huge
        if ($LASTEXITCODE) { throw 'Expected NTFS sparse support' }
        $large=[IO.File]::OpenWrite($huge)
        try { $large.SetLength($sparse[$name]) } finally { $large.Dispose() }
    }
    [IO.File]::WriteAllText("$proj/private.json",'ignored')
    [IO.File]::WriteAllText("$proj/assets/fake.png",'not an image')
    foreach ($ext in 'canvas','glb','obj','clip') {
        [IO.File]::WriteAllText("$proj/assets/Fixture.$ext",'metadata only')
    }
    foreach ($name in '01-Level.scene','02-Hero.prefab','03-Config.json','04-Ship.fbx','05-Metal.mat','07-Idle.anim','08-Glow.shader') {
        [IO.File]::WriteAllText("$proj/assets/Art-$name",'fixture')
    }
    # One silent PCM16 sample at 48 kHz.
    $wave=[Convert]::FromHexString('524946462600000057415645666D7420100000000100010080BB0000007701000200100064617461020000000000')
    [IO.File]::WriteAllBytes("$proj/assets/Art-06-Intro.wav",$wave)
    [IO.File]::WriteAllBytes("$proj/assets/声音.WaV",$wave)
    [IO.File]::WriteAllBytes("$proj/private/outside.wav",$wave)
    [IO.File]::WriteAllBytes("$proj/private/locked.wav",$wave)
    $null=New-Item -ItemType HardLink -Path "$proj/assets/blocked.wav" -Target "$proj/private/locked.wav"
    [IO.File]::WriteAllText("$proj/game.settings.json",'{"title":"Test"}')
    [IO.File]::WriteAllText("$proj/gamepad.settings.json",'{"format":"be.gamepad/1","east":64}')
    [IO.File]::WriteAllText("$proj/gamepad.settings.json.bak",'not a project manifest')
    [IO.File]::WriteAllText("$proj/src/code.wang",('// 只读示例','fn main() {','    Panic("never execute");','}','', '// More lines below', '','','','// end' -join [char]10))
    $null=New-Item -ItemType HardLink -Path "$proj/src/shared.json" -Target "$proj/private.json"
    [IO.File]::WriteAllText("$proj/src/huge.json",('a'*65537))
    [IO.File]::WriteAllBytes("$proj/src/malformed.json",[byte[]]@(192,255))
    [IO.File]::WriteAllText("$proj/src/long.json",('a'*3999)+'你好吗')
    [IO.File]::WriteAllText("$proj/src/palette.texture.json",'{"format":"be.texture/1"}')
    $file=[IO.File]::Create("$proj/assets/huge.png")
    try { $file.SetLength(16777217) } finally { $file.Dispose() }
    for ($i=0;$i -lt 1100;++$i) { [IO.File]::WriteAllText(("$proj/assets/frame-{0:0000}.json" -f $i),'{}') }
    for ($i=0;$i -lt 4100;++$i) { [IO.File]::WriteAllText(("$proj/Editor/demo-{0:0000}.wang" -f $i),'') }
    Push-Location -LiteralPath $root
    try {
        $build=Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Browser.wang' -OutDir "$out/bin" -Root $root -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    } finally { Pop-Location }
    Invoke-BeProcess $build.Exe.FullName @($proj,$out) 120 -SlotWaitSeconds 30 | Tee-Object "$out/session.log"
    Add-Type -AssemblyName System.Drawing
    foreach ($image in 'full-size','assets','selection','breadcrumbs','png-selected','png','code-selected','selection-dismissed','code','list-images','grid-images','large-images','grid-files','types-list','types-grid','compact-files','compact-tree') {
        $bmp=[Drawing.Bitmap]::new("$out/$image.bmp")
        try { $bmp.Save("$out/$image.png",[Drawing.Imaging.ImageFormat]::Png) }
        finally { $bmp.Dispose() }
    }
    # A distinct source color, not just an image-shaped placeholder. The SVG
    # has a 2:1 ratio and must fit rather than stretch to a square.
    $lastHeight=0
    foreach ($view in 'list-images','grid-images','large-images') {
        $bmp=[Drawing.Bitmap]::new("$out/$view.png")
        try {
            $left=$bmp.Width;$top=$bmp.Height;$right=0;$bottom=0
            for ($y=32;$y -lt $bmp.Height;$y++) {
                for ($x=200;$x -lt $bmp.Width;$x++) {
                    if (($bmp.GetPixel($x,$y).ToArgb() -band 0xffffff) -ne 0x12dbac) { continue }
                    $left=[Math]::Min($left,$x);$right=[Math]::Max($right,$x)
                    $top=[Math]::Min($top,$y);$bottom=[Math]::Max($bottom,$y)
                }
            }
            $w=$right-$left+1;$h=$bottom-$top+1
            if ($h -lt 8 -or $h -le $lastHeight -or [Math]::Abs($w-2*$h) -gt 4) { throw "$view wrong thumbnail extent: $w x $h" }
            $lastHeight=$h
            "$view SVG: $w x $h"
        } finally { $bmp.Dispose() }
    }
    # Compare silhouettes, ignoring both tint and the selected row background.
    $types=[Drawing.Bitmap]::new("$out/types-list.png")
    try {
        $shapes=[Collections.Generic.HashSet[string]]::new()
        $x0=[Math]::Min(221,[Math]::Floor(($types.Width-4)/5))+12
        $wavePixels=0
        foreach ($row in 0,1,2,3,5) {
            $y0=34+20*$row
            $bg=$types.GetPixel($x0,$y0).ToArgb()
            $mask=[Text.StringBuilder]::new()
            for ($y=$y0;$y -lt $y0+16;$y++) {
                for ($x=$x0;$x -lt $x0+16;$x++) {
                    $pixel=$types.GetPixel($x,$y).ToArgb()
                    [void]$mask.Append([int]($pixel -ne $bg))
                    if ($row -eq 5 -and ($pixel -band 0xffffff) -eq 0xb3f1ce) { $wavePixels++ }
                }
            }
            if (!$mask.ToString().Contains('1') -or !$shapes.Add($mask.ToString())) {
                throw "Missing or duplicate icon at row $row (scene, prefab, JSON, FBX, WAV)"
            }
        }
        if ($wavePixels -lt 8) { throw "Missing WAV waveform in Project list: $wavePixels pixels" }
        'PASS distinct scene, prefab, JSON, FBX and WAV silhouettes'
    } finally { $types.Dispose() }
    # Compare the same row with and without selection. No desktop capture.
    $a=[Drawing.Bitmap]::new("$out/assets.png")
    $b=[Drawing.Bitmap]::new("$out/selection.png")
    try {
        $selected=0;$sizeText=0;$folder=0
        for ($y=32;$y -lt 52;$y++) {
            for ($x=0;$x -lt $b.Width;$x++) {
                $rgb=$b.GetPixel($x,$y).ToArgb() -band 0xffffff
                if ($rgb -eq 0x0b62bf -and ($a.GetPixel($x,$y).ToArgb() -band 0xffffff) -ne $rgb) { $selected++ }
                if ($x -gt $b.Width-130 -and $rgb -eq 0xabb9cc) { $sizeText++ }
                if ($x -gt 215 -and $rgb -eq 0xeab45e) { $folder++ }
            }
        }
        if ($selected -lt 10000 -or $sizeText -lt 5 -or $folder -lt 60) { throw "Unexpected Project rendering: $selected, $sizeText, $folder" }
        [ordered]@{assetSelection=$selected;sizeText=$sizeText;folderPixels=$folder}|ConvertTo-Json|Tee-Object "$out/pixels.json"
    } finally { $a.Dispose();$b.Dispose() }
    "Evidence $out"
} finally {
    Remove-Item -LiteralPath "$proj/assets/linked-folder"
    foreach ($name in $sparse.Keys) { [IO.File]::Delete("$proj/assets/$name") }
}
