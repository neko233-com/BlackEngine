#requires -Version 7.5
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$stage=[IO.Directory]::CreateDirectory("$root/build/test-icons-$([guid]::NewGuid().ToString('N'))").FullName
$out="$stage/应用 图标"
$svg="$stage/输入.svg"
function Render { & "$PSScriptRoot/icon.ps1" -Svg $svg -OutDir $out }
function Check {
    & node "$PSScriptRoot/icons/check.mjs" $out
    if ($LASTEXITCODE) { throw 'Invalid icon set' }
}
function Reject {
    $before=(Get-FileHash -LiteralPath "$out/icons.json").Hash
    $failed=$false
    try { Render 2>$null } catch { $failed=$true }
    if (!$failed -or (Get-FileHash -LiteralPath "$out/icons.json").Hash -ne $before) { throw 'Unsafe input or output not rejected' }
}
Copy-Item -LiteralPath "$root/assets/branding/app.svg" -Destination $svg
Render
Check
$original=(Get-FileHash -LiteralPath "$out/icons.json").Hash
Render
if ((Get-FileHash -LiteralPath "$out/icons.json").Hash -ne $original) { throw 'Unstable output' }
$prefix='<svg xmlns="http://www.w3.org/2000/svg" width="180" height="180">'
$square='<rect width="180" height="180" fill="#BE3484"/>'
$good="$prefix$square</svg>"
[IO.File]::WriteAllText($svg,$good)
Render
Check
if ((Get-FileHash -LiteralPath "$out/icons.json").Hash -eq $original) { throw 'Missed custom icon' }
foreach ($bad in @(
    "$prefix</svg>",$good.Replace('height="180"','height="90"'),
    ('<!DOCTYPE svg>'+$good),
    $good.Replace('<rect','<rect onclick="run()"'),
    $good.Replace('#BE3484','url(https://example.invalid/a)'),
    $good.Replace('<rect','<image href="file:///test"/><rect'),
    $good.Replace('<rect','<script/><rect'),
    '<bad>',('a'*262145))) {
    [IO.File]::WriteAllText($svg,$bad)
    Reject
}
[IO.File]::WriteAllText($svg,$good)
[IO.File]::WriteAllText("$out/unrelated.txt",'preserve')
Reject
if ([IO.File]::ReadAllText("$out/unrelated.txt") -cne 'preserve') { throw 'Output clobbered' }
Check
"PASS $stage"
