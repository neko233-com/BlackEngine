#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..")
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/pierce-ui-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/重叠场景 QA"
$previous=$env:LOCALAPPDATA
"Pierce evidence: $out"
function Fingerprint {
    $entries=foreach ($file in Get-ChildItem -LiteralPath $project -Recurse -Force -File | Sort-Object FullName) {
        if ($file.LinkType) { throw 'Unexpected linked project file' }
        $file.FullName+':'+(Get-FileHash -LiteralPath $file.FullName).Hash
    }
    $entries -join '|'
}
function ReadRow([Drawing.Bitmap]$Bitmap,[int]$X,[int]$Y,[int]$W,[int]$H) {
    # Report real glyph pixels in the actual hit rectangles. A blank popup or
    # dangling rows from a previous filter cannot pass on widget IDs alone.
    $ink=0;$red=0;$blue=0
    $mask=[byte[]]::new($W*$H)
    for ($iy=0;$iy -lt $H;++$iy) {
        for ($ix=0;$ix -lt $W;++$ix) {
            $p=$Bitmap.GetPixel($X+$ix,$Y+$iy)
            if ($p.R -eq 255 -and $p.G -eq 33 -and $p.B -eq 7) { ++$red }
            if ($p.R -eq 5 -and $p.G -eq 40 -and $p.B -eq 255) { ++$blue }
            if ($p.R -gt 150 -and $p.G -gt 150 -and $p.B -gt 150) {
                ++$ink
                $mask[$iy*$W+$ix]=1
            }
        }
    }
    if ($ink -lt 40) { throw "No legible row at $X,$Y" }
    [ordered]@{x=$X;y=$Y;width=$W;height=$H;ink=$ink;red=$red;blue=$blue;maskSha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($mask))}
}
Push-Location -LiteralPath $root
try {
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/PierceUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) { throw 'Disposable project creation failed' }
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $scene="$project/assets/main.scene"
    if ((Get-Item -LiteralPath "$project/assets").LinkType -or (Get-Item -LiteralPath $scene).LinkType) {
        throw 'Expected an ordinary disposable scene'
    }
    # Order is intentionally opposite to depth. Red covers the blue cube
    # at the camera center. The green object's ID exercises 64-bit identity.
    $fixture=@'
{
  "format":"be.scene/1",
  "camera":{"eye":[3.6,3.6,6.2],"target":[0,0.55,0],"fov":41},
  "sun":{"direction":[-0.35,-1,-0.65],"intensity":0.85,"ambient":0.32},
  "nodes":[
    {"id":0,"name":"Back 后景","mesh":"cube","rgb":"0528FF","position":[0,0,0],"scale":[1.08,1.08,1.08]},
    {"id":1,"name":"Front 前景","mesh":"cube","rgb":"FF2107","position":[0.9,0.92,1.535],"scale":[1.32,1.32,1.32]},
    {"id":9223372036854775807,"name":"Hill","mesh":"cube","rgb":"09F320","position":[-2.3,0,0],"scale":[1,1,1]}
  ]
}
'@
    [IO.File]::WriteAllText($scene,$fixture)
    $before=Fingerprint
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out | Tee-Object -FilePath "$out/main.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/main.log" -SimpleMatch 'Pierce HWND PASS')) {
        throw "Native pierce test failed: $out/main.log"
    }
    if ((Fingerprint) -cne $before -or [IO.Path]::Exists("$project/build")) {
        throw 'The test modified the project or launched a player build'
    }
    Add-Type -AssemblyName System.Drawing
    $pixels=[ordered]@{}
    $frames=[ordered]@{}
    $center=Select-String -LiteralPath "$out/main.log" -Pattern '^SCENE (\d+) (\d+)$'
    if (!$center) { throw 'No Scene projection center' }
    $x=[int]$center.Matches[0].Groups[1].Value
    $y=[int]$center.Matches[0].Groups[2].Value
    $probes=[ordered]@{}
    foreach ($name in 'menu','search','front','back','added','hidden','blocked') {
        $bmp=[Drawing.Bitmap]::new("$out/$name.bmp")
        try {
            $bmp.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
            $frames[$name]=(Get-FileHash -LiteralPath "$out/$name.png").Hash
            # Stay clear of the popup border. Ignoring a node for picking
            # cannot remove its actual red geometry over the blue object.
            $red=0;$blue=0
            for ($a=$x-20;$a -le $x-8;++$a) {
                for ($b=$y-6;$b -le $y+6;++$b) {
                    $c=$bmp.GetPixel($a,$b)
                    if ($c.R -gt $c.B+24 -and $c.R -gt $c.G+24) { ++$red }
                    if ($c.B -gt $c.R+24 -and $c.B -gt $c.G+24) { ++$blue }
                }
            }
            $probes[$name]=[ordered]@{red=$red;blue=$blue}
            foreach ($row in Select-String -LiteralPath "$out/main.log" -Pattern "^ROI $name (pick\d+) (\d+) (\d+) (\d+) (\d+)$") {
                $p=$row.Matches[0].Groups
                $pixels["$name-"+$p[1].Value]=ReadRow $bmp $p[2].Value $p[3].Value $p[4].Value $p[5].Value
            }
        } finally { $bmp.Dispose() }
    }
    [ordered]@{frames=$frames;rows=$pixels;geometry=$probes}|ConvertTo-Json -Depth 4 |Set-Content -LiteralPath "$out/pixels.json"
    if ($probes.hidden.blue -lt 155 -or $probes.blocked.red -lt 155 -or $probes.back.red -lt 155) {
        throw "Incorrect depth or selection-mask rendering: $out/pixels.json"
    }
    if ($pixels.Count -ne 5 -or $pixels['menu-pick0'].maskSha256 -eq $pixels['menu-pick1'].maskSha256 -or
        $pixels['menu-pick0'].red -lt 100 -or $pixels['menu-pick1'].blue -lt 100 -or
        $pixels['search-pick1'].blue -lt 100 -or $pixels['hidden-pick0'].blue -lt 100 -or $pixels['blocked-pick0'].blue -lt 100 -or
        $pixels['menu-pick0'].y -ge $pixels['menu-pick1'].y -or
        $pixels['search-pick1'].y -ne $pixels['menu-pick0'].y -or
        $pixels['search-pick1'].maskSha256 -ne $pixels['hidden-pick0'].maskSha256 -or
        $pixels['hidden-pick0'].maskSha256 -ne $pixels['blocked-pick0'].maskSha256 -or
        $frames.front -eq $frames.back -or $frames.menu -eq $frames.search -or $frames.hidden -eq $frames.blocked) {
        throw "Unchanged depth choices or inconsistent filtering: $out/pixels.json"
    }
    "Pierce WGL PASS: seven captures; Ctrl+right-click, row and keyboard selection, add, Esc, repeat cycling and masks. $out"
} finally { $env:LOCALAPPDATA=$previous; Pop-Location }
