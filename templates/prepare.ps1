#requires -Version 7.5
# Pinned Demo2D's tag() writes lowercase chunk names. Its raster already
# contains interleaved bytes, not packed RGB words. Correct the new COPY only.
param([Parameter(Mandatory)][string]$Stage,[Parameter(Mandatory)][string]$Id)
$ErrorActionPreference = 'Stop'
if ([IO.Path]::GetFileName($Stage) -cnotmatch '^\.be-create-[a-f0-9]{32}$') { throw 'Expected a new template staging directory' }
if ($Id -ne 'demo2d') { return }
$file = Join-Path $Stage 'src/anime.wang'
$text = [IO.File]::ReadAllText($file).Replace("`r`n","`n")
$hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
if ($hash -ne '298BD8F2AD4148B566F38E3B8DCD65B7739117D504AC45ECEF0F904C62E36749') {
    throw 'Review the Demo2D PNG encoder before updating the template revision'
}
$text = $text.Replace('alpha.IndexOf(ch) + 97','alpha.IndexOf(ch) + 65')
$text = $text.Replace('chan_r(f.rgb.Get(base as int32)) % 256','f.rgb.Get(base as int32)')
foreach ($item in 'g1','b2') {
    $channel = $item[0]
    $offset = $item[1]
    $value = "f.rgb.Get((base + $offset) as int32)"
    $text = $text.Replace("chan_$channel($value) % 256",$value)
}
[IO.File]::WriteAllText($file,$text)
