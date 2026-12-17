#requires -Version 7.5
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$reader="$PSScriptRoot/read-particle-settings.ps1"
$base=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/particle-settings-$([guid]::NewGuid().ToString('N'))").FullName
$project=[IO.Directory]::CreateDirectory("$base/中文 project").FullName
$file="$project/assets/particles.json"
$accepted=0
$rejections=[ordered]@{}
$sample=[ordered]@{format='blackengine.particles/1';enabled=$true;canvas=$false;seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'}
$json=$sample | ConvertTo-Json -Compress
function Accept($expected,[switch]$Sprites,[int]$Pad=0) {
    $text=($expected | ConvertTo-Json -Compress).PadRight($Pad)
    [IO.File]::WriteAllText($file,$text)
    $actual=& $reader -Project $project -Sprites:$Sprites
    if ($actual -isnot [Collections.IDictionary] -or $actual.PSBase.Count -ne 10) { throw 'Invalid settings result' }
    foreach ($key in $expected.Keys) {
        if ($key -eq 'format') { continue }
        $want=$expected[$key]
        if ($key -eq 'rgb') { $want=[Convert]::ToInt32($want,16) }
        $got=$actual[$key]
        if ($null -eq $got -or $got.GetType() -ne $want.GetType() -or $want -cne $got) {
            throw "Setting '$key' must be $($want.GetType().Name) $want, got '$got'"
        }
    }
    if ([IO.File]::ReadAllText($file) -cne $text) { throw 'Reader rewrote valid asset' }
    $script:accepted++
}
function Reject([string]$Name,$InputData,[switch]$Sprites) {
    if ($InputData -is [byte[]]) { $bytes=$InputData } else { $bytes=[Text.Encoding]::UTF8.GetBytes($InputData) }
    [IO.File]::WriteAllBytes($file,$bytes)
    try { $null=& $reader -Project $project -Sprites:$Sprites }
    catch {
        if ([Convert]::ToHexString([IO.File]::ReadAllBytes($file)) -cne [Convert]::ToHexString([byte[]]$bytes)) {
            throw "Reader rewrote invalid asset: $Name"
        }
        $rejections.Add($Name,$_.Exception.Message)
        return
    }
    throw "Invalid particle setting accepted: $Name"
}
function Variant([string]$Field,$Value) {
    $copy=$sample + @{}
    $copy[$Field]=$Value
    return $copy | ConvertTo-Json -Compress
}
$null=[IO.Directory]::CreateDirectory("$project/assets")
if ($null -ne (& $reader -Project $project)) { throw 'Absent asset must return null' }
if ($null -ne (& $reader -Project $project -Sprites)) { throw 'Absent sprite asset must return null' }
Accept $sample
Accept $sample -Pad 4096
$min=$sample + @{}
$max=$sample + @{}
$min['canvas']=$true
$min['rgb']='000000'
$max['rgb']='ffffff'
$bounds=@{seed=1,2147483646;count=1,4096;life=1,3600;interval=1,3600;x=-1000000,1000000;y=-1000000,1000000;z=-1000000,1000000}
foreach ($key in $bounds.Keys) {
    $lo,$hi=$bounds[$key]
    $min[$key]=$lo
    $max[$key]=$hi
    Reject "$key below" (Variant $key ($lo-1))
    Reject "$key above" (Variant $key ($hi+1))
    Reject "$key fractional" (Variant $key 1.25)
    Reject "$key string" (Variant $key '1')
    Reject "$key boolean" (Variant $key $true)
}
Accept $min -Sprites
Accept $max
$disabled=$sample + @{}
$disabled.enabled=$false
$disabled.canvas=$true
$disabled.rgb='00aB8E'
Accept $disabled -Sprites
Accept $disabled
$disabled['count']=4097
Reject 'invalid even when disabled' ($disabled | ConvertTo-Json -Compress)
Reject 'sprites require canvas' $json -Sprites
foreach ($key in $sample.Keys) {
    $copy=$sample + @{}
    $copy.Remove($key)
    Reject "missing $key" ($copy | ConvertTo-Json -Compress)
    Reject "null $key" (Variant $key $null)
    $pair='"'+$key+'":'+($sample[$key] | ConvertTo-Json -Compress)
    Reject "duplicate $key" ('{'+$pair+','+$json.Substring(1))
}
foreach ($key in 'enabled','canvas') {
    Reject "$key numeric" (Variant $key 1)
    Reject "$key string" (Variant $key 'true')
}
foreach ($badRgb in '12345','1234567','#12bc45','abC00g','ABCDEF ','ABCDEF\n',123456) {
    Reject "rgb [$badRgb]" (Variant 'rgb' $badRgb)
}
Reject 'rgb trailing newline' (Variant 'rgb' ('ABCDEF'+[char]10))
Reject 'escaped duplicate' ('{"\u0073eed":234,'+$json.Substring(1))
Reject 'unknown field' (Variant 'extra' $true)
Reject 'case sensitive field' ($json.Replace('"seed"','"Seed"'))
Reject 'wrong format' (Variant 'format' 'blackengine.particles/2')
Reject 'case sensitive format' (Variant 'format' 'BlackEngine.particles/1')
Reject 'format embedded NUL' (Variant 'format' ('blackengine'+[char]0+'.particles/1'))
Reject 'format invisible suffix' (Variant 'format' ($sample.format+[char]0x200B))
Reject 'overflow' ($json.Replace('"seed":233','"seed":4294967297'))
Reject 'exponent' ($json.Replace('"seed":233','"seed":1e1'))
Reject 'array' ('['+$json+']')
Reject 'primitive' 'true'
Reject 'null document' 'null'
Reject 'invalid syntax' $json.Substring(1)
Reject 'two documents' ($json+$json)
Reject 'whitespace only' '  '
Reject 'zero bytes' ''
Reject 'oversize' $json.PadRight(4097)
Reject 'utf8 bom' ([byte[]]([Text.Encoding]::UTF8.GetPreamble()+[Text.Encoding]::UTF8.GetBytes($json)))
Reject 'utf16 bom' ([byte[]]([Text.Encoding]::Unicode.GetPreamble()+[Text.Encoding]::Unicode.GetBytes($json)))
Reject 'bad utf8' ([byte[]]([Text.Encoding]::UTF8.GetBytes($json)+0xff))
Accept $sample
[ordered]@{missing=2;accepted=$accepted;rejected=$rejections.Count;errors=$rejections} |
    ConvertTo-Json | Set-Content -LiteralPath "$base/summary.json" -Encoding utf8NoBOM
Write-Host "PASS particles: 2 missing, $accepted valid, $($rejections.Count) rejected. $base/summary.json"
