#requires -Version 7.5
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
if (!$Wang) { $Wang="$root/../wang/target/release/wang.exe" }
$Wang=(Get-Item -LiteralPath $Wang).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/texdecode-$([guid]::NewGuid().ToString('N'))").FullName
$icons="$root/../BlackEngine/assets/branding"
Copy-Item -LiteralPath "$icons/app.svg" -Destination "$out/app.svg"
Copy-Item -LiteralPath "$icons/default/app.ico" -Destination "$out/app.ico"
Copy-Item -LiteralPath "$icons/default/icon-256.png" -Destination "$out/app.png"
Copy-Item -LiteralPath "$root/../BlackEngine/assets/player.texture.json" -Destination "$out/player.texture.json"
[IO.File]::WriteAllText("$out/flat.texture.json",'{"format":"be.texture/1","palette":{"x":"b45a1E80"},"rows":["xxxx","xxxx"]}')
[IO.File]::WriteAllText("$out/missing.texture.json",'{"format":"be.texture/1","palette":{"x":"b45a1E80"},"rows":["xxxx","xxx-"]}')
[IO.File]::WriteAllText("$out/ragged.texture.json",'{"format":"be.texture/1","palette":{"x":"b45a1E80"},"rows":["xxxx","xxx"]}')
[IO.File]::WriteAllText("$out/duplicate.texture.json",'{"format":"be.texture/1","palette":{"x":"b45a1E80","x":"11111111"},"rows":["x"]}')
[IO.File]::WriteAllText("$out/array.texture.json",'{"format":"be.layers/1","layers":[{"id":1,"source":"other.png"}]}')
[byte[]]$first=@(180,90,30,128)*8
[byte[]]$second=@(90,180,0,255)*8
[byte[]]$btx1=@(66,84,88,49,4,0,0,0,2,0,0,0)+$first
[byte[]]$btx2=@(66,84,88,50,4,0,2,0,2,0,0,0)+$first+$second
[IO.File]::WriteAllBytes("$out/flat.betex",$btx1)
[IO.File]::WriteAllBytes("$out/array.betex",$btx2)
[IO.File]::WriteAllBytes("$out/truncated.betex",$btx2[0..43])
[IO.File]::WriteAllBytes("$out/trailing.betex",($btx1+0))
[IO.File]::WriteAllBytes("$out/range.betex",([byte[]]@(66,84,88,49,255,255,255,127,255,255,255,127,0,0,0,0)))
# Read back the exact GL texture, not a screenshot or file extension.
Add-Type -AssemblyName System.Drawing
$img=[Drawing.Bitmap]::new(80,40)
$g=[Drawing.Graphics]::FromImage($img)
try {
    $g.Clear([Drawing.Color]::FromArgb(128,180,90,30))
    $img.Save("$out/通道.PNG",[Drawing.Imaging.ImageFormat]::Png)
    $g.Clear([Drawing.Color]::FromArgb(255,180,90,30))
    $img.Save("$out/file.JPEG",[Drawing.Imaging.ImageFormat]::Jpeg)
    $img.Save("$out/file.bmp",[Drawing.Imaging.ImageFormat]::Bmp)
    $img.Save("$out/file.gif",[Drawing.Imaging.ImageFormat]::Gif)
} finally { $g.Dispose();$img.Dispose() }
Copy-Item "$out/file.JPEG" "$out/file.jpg"
[IO.File]::WriteAllText("$out/flat.svg",'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 40"><path d="M0 0H80V40H0Z" fill="#b45a1e" fill-opacity=".5"/></svg>')
$art=@"
<?xml version="1.0" encoding = 'UTF-8'?>
<!-- 中文注释：透明插图 -->
<svg xmlns="http://www.w3.org/2000/svg"
     data-name="width='2'" width   =  "64px" height= '32'>
  <title>清晨 🌅</title>
  <path id="朝阳" d="M0 0H64V32H0Z" fill="#f80"/>
</svg>
"@
[IO.File]::WriteAllText("$out/图标.svg",$art,[Text.UTF8Encoding]::new($true))
[IO.File]::WriteAllText("$out/视图.svg",'<svg xmlns="http://www.w3.org/2000/svg" viewBox = "0    0  48    24"><title>空白</title><rect width="48" height="24"/></svg>')
[IO.File]::WriteAllBytes("$out/invalid.svg",[byte[]]@(60,115,118,103,32,255,47,62))
[IO.File]::WriteAllText("$out/中文引用.svg",'<svg width = "20" height="40"><title>本地测试</title><image href="other.svg"/></svg>')
[IO.File]::WriteAllText("$out/bad.svg",'<svg width="20" height="40"><script>alert(1)</script></svg>')
[IO.File]::WriteAllText("$out/link.svg",'<svg width="20" height="40"><rect width="5" height="10" fill="url(https://example.invalid)"/></svg>')
[IO.File]::WriteAllText("$out/dtd.svg",'<!DOCTYPE svg><svg width="20" height="40"/>')
[IO.File]::WriteAllText("$out/wrong.png",'not a PNG')
[IO.File]::WriteAllBytes("$out/bad.ico",[byte[]]@(0,0,1,0,3,0,1,0,0,0,0,0))
Copy-Item -LiteralPath "$out/app.png" -Destination "$out/only-source.png"
$null=New-Item -ItemType HardLink -Path "$out/linked.png" -Target "$out/only-source.png"
[IO.File]::WriteAllText("$out/huge.svg",'<svg width="8193" height="2"/>')
[IO.File]::WriteAllText("$out/event.svg",'<svg width="32" height="32" onload="bad()"/>')
[IO.File]::WriteAllText("$out/large.svg",(' '*262145))
[IO.File]::WriteAllBytes("$out/short.jpg",[byte[]]@(255,216,255,192,0,255,0,0))
# Legacy 32-bit DIB icon, opaque red, opaque AND mask.
$io=[IO.BinaryWriter]::new([IO.File]::Create("$out/dib.ico"))
try {
    $io.Write([byte[]]@(0,0,1,0,1,0,16,16,0,0,1,0,32,0))
    foreach ($n in 1128,22,40,16,32,2097153,0,1024,0,0,0,0) { $io.Write([int]$n) }
    for ($p=0;$p -lt 256;$p++) { $io.Write([int]-65536) }
    $io.Write([byte[]]::new(64))
} finally { $io.Dispose() }
Push-Location -LiteralPath $root
try {
    & $Wang build-bin tests/texdecode.wang --backend native --no-plugins -o "$out/bin"
    if ($LASTEXITCODE) { throw 'Native probe build failed' }
} finally { Pop-Location }
& "$out/bin/BlackEngine-Editor.exe" $out | Tee-Object "$out/session.log"
if ($LASTEXITCODE) { throw "Texture probe failed $LASTEXITCODE in $out" }
"Evidence: $out"
