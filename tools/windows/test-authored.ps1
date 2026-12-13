#requires -Version 7.5
# Native packaging regression. Uses the public scene path; neither installs
# the two MSIs nor writes over dist/windows.
$ErrorActionPreference='Stop'
$root=(Get-Item "$PSScriptRoot/../..").FullName
$native="$root/build/windows/native"
foreach ($variant in 'still','actor') {
    $dir=[IO.Directory]::CreateDirectory("$root/build/windows/authored/$variant").FullName
    $sample=[ordered]@{
        format='be.scene/1'
        camera=@{eye=@(3.6,3.6,6.2);target=@(0,0,0);fov=41}
        sun=@{direction=@(0,-1,0);intensity=0;ambient=1}
        nodes=@(@{
            id=4;name='pad';mesh='plane';rgb='35CA90';position=@(0,0,0);scale=@(4,1,4)
            spin=$false;tint=$false;layer=0
        })
    }
    # Match the reference filename and even the behavior key, not its data.
    if ($variant -eq 'actor') { $sample.behavior=@{key=27;initial=77;states=@(@{id=77})} }
    $scene="$dir/player.scene.json"
    $sample | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $scene
    & "$root/tools/player.ps1" windows -Scene $scene -OutDir "$dir/package"
    $result=Get-Content -Raw -LiteralPath "$native/authored.json" | ConvertFrom-Json
    if ($result.changedAfter120 -or !$result.visiblePixels -or $result.expectedTriangles -ne 2 -or
        $result.behaviorKey -ne (27*[int]($variant -eq 'actor'))) { throw "Incorrect $variant metadata" }
    $image=[Drawing.Bitmap]::new("$native/base.png")
    try {
        $colors=[Collections.Generic.HashSet[int]]::new()
        for ($y=0;$y -lt $image.Height;++$y) {
            for ($x=0;$x -lt $image.Width;++$x) { $null=$colors.Add($image.GetPixel($x,$y).ToArgb()) }
        }
        if ($colors.Count -ne 2) { throw "Expected two colors in $variant fixture" }
    } finally { $image.Dispose() }
    foreach ($name in 'base.png','pe.txt','authored-control.png','renderer.txt','authored.json','frames.json') {
        Copy-Item -LiteralPath "$native/$name" -Destination $dir -Force
    }
    "Authored $variant visible=$($result.visiblePixels) colors=$($colors.Count) readbacks=$($result.readbacks) evidence=$dir"
}
