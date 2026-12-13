#requires -Version 7.5
param([Parameter(Mandatory)][string]$Project)
$ErrorActionPreference='Stop'
$settings=Get-Item -LiteralPath "$Project/game.settings.json" -Force
if ($settings.LinkType -or $settings.PSIsContainer -or $settings.Length -gt 16384) { throw 'Oversize game.settings.json' }
$doc=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($settings.FullName,[Text.UTF8Encoding]::new($false,$true)))
try {
    $fields=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($p in $doc.RootElement.EnumerateObject()) {
        if (!$fields.Add($p.Name) -or $p.Name -cnotin 'title','speed','palette','format','width','height') { throw "Unexpected or duplicate setting: $($p.Name)" }
    }
    $title=$doc.RootElement.GetProperty('title').GetString()
    $speed=$doc.RootElement.GetProperty('speed').GetInt32()
    $palette=$doc.RootElement.GetProperty('palette').GetInt32()
    $width=if ($fields.Contains('width')) { $doc.RootElement.GetProperty('width').GetInt32() } else { 1920 }
    $height=if ($fields.Contains('height')) { $doc.RootElement.GetProperty('height').GetInt32() } else { 1080 }
    if ($width -lt 240 -or $height -lt 240 -or $width -gt 8192 -or $height -gt 8192) { throw 'Expected width and height in 240..8192' }
    if ($doc.RootElement.GetProperty('format').GetString() -cne 'be.game/1' -or
        [string]::IsNullOrWhiteSpace($title) -or $title.Length -gt 80 -or $title -match '\p{Cc}' -or
        $speed -notin 1..4 -or $palette -notin 0,1) { throw 'Invalid game.settings.json (title 1..80, speed 1..4, palette 0 or 1)' }
} finally { $doc.Dispose() }
[ordered]@{title=$title;speed=$speed;palette=$palette;width=$width;height=$height}
