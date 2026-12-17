#requires -Version 7.5
$ErrorActionPreference='Stop'
$base=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/font-proof-"+[guid]::NewGuid().ToString('N')).FullName
$tool="$PSScriptRoot/cook-font.ps1"
$utf=[Text.UTF8Encoding]::new($false,$true)
function Require([bool]$ok,[string]$reason) { if (!$ok) { throw $reason } }
function Check-Atlas($Name,$Meta) {
    $dir="$base/$Name"
    $path="$dir/font.befont"
    $digest=(Get-FileHash $path).Hash
    Require ($digest -ceq $Meta.sha256 -and $digest -ceq (Get-Content "$dir/font.json" -Raw|ConvertFrom-Json).sha256) 'Manifest digest'
    Require ($Meta.licenseSha256 -ceq (Get-FileHash "$dir/$($Meta.license)").Hash) 'License not preserved'
    Require ((Get-ChildItem $dir -File).Count -eq 3 -and !(Test-Path "$dir/*.ttf")) 'Unexpected source font or files'
    $text=$utf.GetString([IO.File]::ReadAllBytes($path))
    $lines=$text.Split([char]10)
    $header=$lines[0].Split([char]9)
    $count=$Meta.glyphs; $width=$Meta.width; $height=$Meta.height
    Require ($header.Count -eq 7 -and $header[0] -ceq 'BEF1' -and $header[1] -eq $Meta.size -and
        $header[2] -eq $width -and $header[3] -eq $height -and $header[4] -eq $Meta.lineHeight -and
        $header[5] -eq $Meta.baseline -and $header[6] -eq $count -and $lines.Count -eq 1+$count+$height) 'Header'
    $pixels=[byte[]]::new($width*$height)
    $used=[bool[]]::new($pixels.Length)
    for ($i=0;$i -lt $height;$i++) {
        $row=$lines[1+$count+$i]
        Require ($row.Length -eq 2*$width -and $row -cmatch '^[0-9a-f]+$') 'Hex row'
        [Convert]::FromHexString($row).CopyTo($pixels,$i*$width)
    }
    $last=0; $partial=0
    foreach ($i in 1..$count) {
        $fields=$lines[$i].Split([char]9)
        $code=[char]::ConvertToUtf32($fields[0],0)
        Require ($fields.Count -eq 8 -and $code -gt $last -and $fields[0] -ceq [char]::ConvertFromUtf32($code)) 'Bad order or duplicate'
        $last=$code
        $x,$y,$w,$h,$dx,$dy,$advance=[int[]]$fields[1..7]
        if ($code -eq 32) {
            Require ($x -eq 0 -and $y -eq 0 -and $w -eq 0 -and $h -eq 0 -and $dx -eq 0 -and $dy -eq 0 -and $advance -gt 0) 'Space'
            continue
        }
        Require ($w -gt 0 -and $h -gt 0 -and $advance -gt 0 -and $x -ge 1 -and $y -ge 1 -and
            $x+$w -lt $width -and $y+$h -lt $height -and [Math]::Abs($dx) -le 256 -and [Math]::Abs($dy) -le 256) 'Glyph geometry'
        $ink=0
        for ($v=$y;$v -lt $y+$h;$v++) {
            for ($p=$v*$width+$x;$p -lt $v*$width+$x+$w;$p++) {
                if ($used[$p]) { throw 'Overlap' }
                $used[$p]=$true
                if ($pixels[$p]) { $ink++; if ($pixels[$p] -lt 255) { $partial++ } }
            }
        }
        Require ($ink -gt 0) "Missing pixels for $code"
    }
    Require ($partial -gt 0) 'No antialiasing'
    for ($i=0;$i -lt $pixels.Length;$i++) { if (!$used[$i] -and $pixels[$i]) { throw 'Ink outside glyph rectangle' } }
    "$Name glyphs=$count bytes=$($Meta.bytes) fractional=$partial SHA256=$digest"
}
function Reject([string]$Name,[string]$Pattern) {
    $thrown=$false
    try { & $tool -Corpus "$base/$Name.txt" -OutDir "$base/$Name" }
    catch { if ($_.Exception.Message -notmatch $Pattern) {throw}; $thrown=$true }
    Require ($thrown -and !(Test-Path "$base/$Name")) "Bad input not rejected: $Name"
}
[IO.File]::WriteAllText("$base/a.txt",("Hello 世界中文!"+[char]9+"Hello"+[char]13+[char]10),[Text.UTF8Encoding]::new($true))
[IO.File]::WriteAllText("$base/b.txt","文中!界世 oleH",$utf)
$a=& $tool -Corpus "$base/a.txt" -Ascii -OutDir "$base/sans" | ConvertFrom-Json
$b=& $tool -Corpus "$base/b.txt","$base/a.txt" -Ascii -OutDir "$base/reordered" | ConvertFrom-Json
Require ($a.sha256 -ceq $b.sha256 -and $a.glyphs -eq 99) 'Nondeterministic output'
Check-Atlas sans $a
foreach ($size in 14,22,64) {
    $m=& $tool -Corpus "$base/b.txt" -Family Serif -Size $size -OutDir "$base/serif$size" | ConvertFrom-Json
    Require ($m.glyphs -eq 11 -and $m.family -ceq 'Noto Serif SC') 'Wrong Serif metadata'
    Check-Atlas "serif$size" $m
}
$rejected=$false
try { & $tool -Corpus "$base/b.txt" -OutDir "$base/sans" }
catch { if ($_.Exception.Message -notmatch 'already exists') {throw}; $rejected=$true }
Require ($rejected -and (Get-FileHash "$base/sans/font.befont").Hash -ceq $a.sha256) 'Existing files changed'
[IO.File]::WriteAllBytes("$base/invalid.txt",[byte[]](192,175))
[IO.File]::WriteAllText("$base/missing.txt",[char]::ConvertFromUtf32(0x1F9E0),$utf)
[IO.File]::WriteAllText("$base/control.txt",("Hi"+[char]0),$utf)
Reject invalid 'GetString'
Reject missing 'Missing glyph'
Reject control 'Forbidden control'
Require (!(Get-ChildItem $base -Filter '.befont-*' -Force)) 'Staging not cleaned'
"BEF1 verified at $base"
