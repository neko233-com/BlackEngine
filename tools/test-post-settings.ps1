#requires -Version 7.5
# Offline asset contract only: no template, shader compiler or GPU required.
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$reader="$PSScriptRoot/read-post-settings.ps1"
$base=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/post-settings-$([guid]::NewGuid().ToString('N'))").FullName
$project=[IO.Directory]::CreateDirectory("$base/中文 project").FullName
$assets=[IO.Directory]::CreateDirectory("$project/assets").FullName
$file="$assets/post.json"
$accepted=0
$rejections=[ordered]@{}
$sample=[ordered]@{
    format='be.post/1';enabled=$true;brightness=-12;contrast=290;saturation=180
    vignette_strength=32;vignette_radius=140;bloom_threshold=190;bloom_strength=48;tonemap=$true
}
$json=$sample | ConvertTo-Json -Compress
function Accept($Expected,[int]$Pad=0) {
    $text=($Expected | ConvertTo-Json -Compress).PadRight($Pad)
    [IO.File]::WriteAllText($file,$text)
    $actual=& $reader -Project $project
    if ($actual -isnot [Collections.IDictionary] -or $actual.PSBase.Count -ne $Expected.PSBase.Count) {
        throw 'Invalid post settings result'
    }
    foreach ($key in $Expected.Keys) {
        $want=$Expected[$key]
        $got=$actual[$key]
        if ($key -cnotin $actual.Keys -or $null -eq $got -or $got.GetType() -ne $want.GetType() -or $want -cne $got) {
            throw "Setting '$key' must be $($want.GetType().Name) $want, got '$got'"
        }
    }
    if ([IO.File]::ReadAllText($file) -cne $text) { throw 'Reader rewrote valid post asset' }
    $script:accepted++
}
function Reject-Project([string]$Name,[string]$Path) {
    try { $null=& $reader -Project $Path }
    catch {
        $rejections.Add($Name,$_.Exception.Message)
        return
    }
    throw "Invalid post setting accepted: $Name"
}
function Reject([string]$Name,$InputData) {
    if ($InputData -is [byte[]]) { $bytes=$InputData } else { $bytes=[Text.Encoding]::UTF8.GetBytes($InputData) }
    [IO.File]::WriteAllBytes($file,$bytes)
    Reject-Project $Name $project
    if ([Convert]::ToHexString([IO.File]::ReadAllBytes($file)) -cne [Convert]::ToHexString($bytes)) {
        throw "Reader rewrote invalid post asset: $Name"
    }
}
function Variant([string]$Field,$Value) {
    $copy=$sample + @{}
    $copy[$Field]=$Value
    return $copy | ConvertTo-Json -Compress
}

if ($null -ne (& $reader -Project $project) -or [IO.Path]::Exists($file)) { throw 'Absent post asset must return null' }
Accept $sample
Accept $sample -Pad 4096
$bounds=[ordered]@{
    brightness=-128,128;contrast=0,512;saturation=0,256;vignette_strength=0,256
    vignette_radius=0,256;bloom_threshold=0,255;bloom_strength=0,256
}
$min=$sample + @{}
$max=$sample + @{}
$min.tonemap=$false
foreach ($key in $bounds.Keys) {
    $lo,$hi=$bounds[$key]
    $min[$key]=$lo
    $max[$key]=$hi
    Reject "$key below" (Variant $key ($lo-1))
    Reject "$key above" (Variant $key ($hi+1))
    Reject "$key fractional" (Variant $key 1.25)
    Reject "$key string" (Variant $key '1')
    Reject "$key boolean" (Variant $key $true)
    $pair='"'+$key+'":'+$sample[$key]
    foreach ($literal in '1e0','1.0') {
        Reject "$key $literal" ($json.Replace($pair,('"'+$key+'":'+$literal)))
    }
}
Accept $min
Accept $max
$disabled=$sample + @{}
$disabled.enabled=$false
Accept $disabled
$disabled.bloom_threshold=256
Reject 'invalid even when disabled' ($disabled | ConvertTo-Json -Compress)
foreach ($key in $sample.Keys) {
    $copy=$sample + @{}
    $copy.Remove($key)
    Reject "missing $key" ($copy | ConvertTo-Json -Compress)
    Reject "null $key" (Variant $key $null)
    $pair='"'+$key+'":'+($sample[$key] | ConvertTo-Json -Compress)
    Reject "duplicate $key" ('{'+$pair+','+$json.Substring(1))
    Reject "case $key" ($json.Replace($key,$key.ToUpperInvariant()))
}
foreach ($key in 'enabled','tonemap') {
    Reject "$key numeric" (Variant $key 1)
    Reject "$key string" (Variant $key 'true')
}
Reject 'unknown field' (Variant 'extra' 1)
Reject 'wrong format' (Variant 'format' 'be.post/2')
Reject 'case sensitive format' (Variant 'format' 'BE.post/1')
Reject 'escaped format' ($json.Replace('be.post/1','be.post\/1'))
Reject 'escaped key' ($json.Replace('"enabled"','"\u0065nabled"'))
Reject 'non-ASCII format' (Variant 'format' 'be.post/１')
Reject 'invisible suffix' (Variant 'format' ($sample.format+[char]0x200B))
Reject 'overflow' ($json.Replace('"brightness":-12','"brightness":4294967297'))
Reject 'array' ('['+$json+']')
Reject 'primitive' 'true'
Reject 'null document' 'null'
Reject 'invalid syntax' $json.Substring(1)
Reject 'trailing comma' ($json.TrimEnd('}')+',}')
Reject 'comment' ('/*post*/'+$json)
Reject 'two documents' ($json+$json)
Reject 'whitespace only' '  '
Reject 'zero bytes' ''
Reject 'oversize' $json.PadRight(4097)
Reject 'utf8 bom' ([byte[]]([Text.Encoding]::UTF8.GetPreamble()+[Text.Encoding]::UTF8.GetBytes($json)))
Reject 'utf16 bom' ([byte[]]([Text.Encoding]::Unicode.GetPreamble()+[Text.Encoding]::Unicode.GetBytes($json)))
Reject 'bad utf8' ([byte[]]([Text.Encoding]::UTF8.GetBytes($json)+0xff))

# Valid content must not make an invalid asset path acceptable.
Accept $sample
$null=[IO.Directory]::CreateDirectory("$base/folder/assets/post.json")
Reject-Project 'directory as file' "$base/folder"
$null=[IO.Directory]::CreateDirectory("$base/redirected")
$linkType=if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
$null=New-Item -ItemType $linkType -Path "$base/redirected/assets" -Target $assets
try { Reject-Project 'linked asset directory' "$base/redirected" }
finally { [IO.Directory]::Delete("$base/redirected/assets",$false) }
$null=[IO.Directory]::CreateDirectory("$base/linked/assets")
$null=New-Item -ItemType HardLink -Path "$base/linked/assets/post.json" -Target $file
Reject-Project 'hardlinked file' "$base/linked"
[ordered]@{missing=1;accepted=$accepted;rejected=$rejections.Count;errors=$rejections} |
    ConvertTo-Json | Set-Content -LiteralPath "$base/summary.json" -Encoding utf8NoBOM
Write-Host "PASS post: 1 missing, $accepted valid, $($rejections.Count) rejected. $base/summary.json"
