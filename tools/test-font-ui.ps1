#requires -Version 7.5
# Offline integration: real TTF -> cooked BEF1 -> interpreter/native layout,
# coverage and UV checks -> native BlackEngine software framebuffer PNG.
[CmdletBinding()]
param([string]$Wang)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows) {throw 'The current font cooker and pixel QA require Windows'}
. "$PSScriptRoot/wang.ps1"
if (!$Wang) {$Wang=Get-Wang}
$Wang=(Get-Item -LiteralPath $Wang).FullName
$root=Split-Path $PSScriptRoot
$out=[IO.Directory]::CreateDirectory("$root/build/font-ui-"+[guid]::NewGuid().ToString("N")).FullName
"Evidence: $out"
$demo="$root/tests/FontUiDemo.wang"
$source=[IO.File]::ReadAllText($demo)
$metadata=[Collections.Generic.List[object]]::new()
function Cook([string]$Name,[string]$Prefix,[string]$Family,[int]$Size) {
    $pattern='(?m)^const '+$Prefix+'_[a-z]+: string = "([^"\\]+)";\r?$'
    $texts=[regex]::Matches($source,$pattern) | ForEach-Object { $_.Groups[1].Value }
    if (!$texts) {throw "No literal corpus for $Prefix"}
    $corpus="$out/$Name.txt"
    [IO.File]::WriteAllText($corpus,($texts -join [char]10))
    $dir=Join-Path $out $Name
    $json=& pwsh -STA -NoProfile -File "$PSScriptRoot/cook-font.ps1" -Corpus $corpus -OutDir $dir -Family $Family -Size $Size
    if ($LASTEXITCODE) {throw "Cooking $Name failed"}
    $info=Get-Content -LiteralPath "$dir/font.json" -Raw | ConvertFrom-Json
    $license="OFL-Noto$($Family)SC.txt"
    if ($info.format -cne 'BEF1' -or $info.family -cne "Noto $Family SC" -or $info.size -ne $Size -or
        $info.sha256 -cne ($json|ConvertFrom-Json).sha256 -or $info.sha256 -cne (Get-FileHash -LiteralPath "$dir/font.befont").Hash -or
        $info.sourceSha256 -cne (Get-FileHash -LiteralPath "$root/assets/fonts/Noto$($Family)SC-Regular.ttf").Hash -or
        $info.license -cne $license -or $info.licenseSha256 -cne (Get-FileHash -LiteralPath "$dir/$license").Hash -or
        $info.licenseSha256 -cne (Get-FileHash -LiteralPath "$root/assets/fonts/$license").Hash) {throw "Metadata or OFL mismatch: $Name"}
    $metadata.Add($info)
}
Cook sans22 probe Sans 22
Cook serif22 probe Serif 22
Cook serif68 serif Serif 68
Cook body22 sans Sans 22
Cook small16 small Sans 16

$run=New-BeRunCache
$bin=Join-Path $run.FullName "bin"
Push-Location -LiteralPath $out
try {
    $reference=@(Invoke-BeProcess $Wang @('run',$demo) 300)
    $reference | Set-Content -LiteralPath "$out/interpreter.log"
    if ($reference.Count -ne 2) {throw 'Interpreter probe failed'}
    Invoke-BeBuildBin -Wang $Wang -Entry $demo -OutDir $bin -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 600

    [IO.File]::WriteAllText("$out/render.full",'1')
    $native=@(Invoke-BeProcess "$bin/blackengine.exe" @() 120)
    $native | Tee-Object -FilePath "$out/native.log"
    if (($reference -join [char]10) -cne ($native -join [char]10)) {throw 'Mixed glyph probe differs between native and interpreter'}
} finally {Pop-Location; Close-BeRunCache $run}
$shot=Join-Path $out 'moonlit-crossing.png'
$bitmap=[Drawing.Bitmap]::new($shot)
try {
    if ($bitmap.Width -ne 1080 -or $bitmap.Height -ne 640) {throw 'Missing framebuffer'}
    # Three independent ink zones on dark backgrounds. The landscape alone
    # has no bright pixels here. Check title, Chinese and Latin separately.
    $evidence=[ordered]@{}
    foreach ($row in @(@('serif',64,198,352,297,900),@('chinese',68,367,395,402,160),@('english',70,405,460,434,120))){
        $ink=0
        for ($y=$row[2];$y -lt $row[4];$y++){
            for ($x=$row[1];$x -lt $row[3];$x++){
                $c=$bitmap.GetPixel($x,$y)
                if ($c.R -gt 100 -and $c.G -gt 110 -and $c.B -gt 115) {$ink++}
            }
        }
        if ($ink -lt $row[5]) {throw "No text pixels in $($row[0])"}
        $evidence[$row[0]]=$ink
    }
} finally {$bitmap.Dispose()}
[ordered]@{
    format='be.font-ui/1'; image=$shot; sha256=(Get-FileHash -LiteralPath $shot).Hash
    ink=$evidence; samples=$reference; assets=$metadata
} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$out/result.json"
"Native BEF1 mixed UI PASS: $shot"
