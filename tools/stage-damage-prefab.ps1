#requires -Version 7.5
# Produce one Wang source string. Only the stage owner writes the result.
# The project creator can request the initial seed before a binding exists.
using namespace System.Text.Json
param([Parameter(Mandatory)][string]$Project,
      [Parameter(Mandatory)][string]$SourceDirectory,
      [switch]$RequireBinding)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest

function Plain-File([string]$Path,[int]$Limit) {
    $file=Get-Item -Force -LiteralPath $Path
    if ($file.Name -cne [IO.Path]::GetFileName($Path) -or $file.PSIsContainer -or
        $file.LinkType -or $file.Length -lt 1 -or $file.Length -gt $Limit) {
        throw "Expected a plain case-matching file up to $Limit bytes: $Path"
    }
    for ($p=$file.FullName; $p; $p=[IO.Path]::GetDirectoryName($p)) {
        if ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint) {
            throw "Linked damage prefab path: $p"
        }
    }
    $file
}
function Read-Data([string]$Path,[int]$Limit) {
    $file=Plain-File $Path $Limit
    $inputFile=$file.OpenRead()
    try {
        $bytes=[byte[]]::new($file.Length)
        $inputFile.ReadExactly($bytes,0,$bytes.Length)
        if ($inputFile.ReadByte() -ne -1) {throw "Changed during read: $Path"}
        [Text.UTF8Encoding]::new($false,$true).GetString($bytes)
    } finally { $inputFile.Dispose() }
}
function Read-Object([string]$Text,[string[]]$Required,[string[]]$Optional) {
    $options=[JsonDocumentOptions]::new()
    $options.MaxDepth=4
    $document=[JsonDocument]::Parse($Text,$options)
    try {
        $fields=[Collections.Generic.Dictionary[string,JsonElement]]::new([StringComparer]::Ordinal)
        foreach ($item in $document.RootElement.EnumerateObject()) {
            if (($Required -and $item.Name -cnotin $Required -and $item.Name -cnotin $Optional) -or
                !$fields.TryAdd($item.Name,$item.Value.Clone())) {
                throw "Unexpected or duplicate field: $($item.Name)"
            }
        }
        foreach ($key in $Required) {
            if (!$fields.ContainsKey($key)) {throw "Incomplete damage prefab: missing $key"}
        }
        $fields
    } finally { $document.Dispose() }
}
function Integer([JsonElement]$Field,[int]$Min,[int]$Max) {
    if ($Field.ValueKind -ne 'Number' -or $Field.GetRawText() -cnotmatch '\A(?:0|[1-9][0-9]{0,9})\z') {
        throw 'Expected unsigned decimal integer in damage prefab'
    }
    $n=$Field.GetInt32()
    if ($n -lt $Min -or $n -gt $Max) {throw "Damage prefab number out of range: $n"}
    $n
}

$Project=(Get-Item -LiteralPath $Project -Force).FullName
$SourceDirectory=(Get-Item -LiteralPath $SourceDirectory -Force).FullName
$meta=Read-Object (Read-Data "$Project/blackengine.project.json" 65536)
if ($meta['format'].GetString() -cne 'blackengine.project/1' -or $meta['template'].GetString() -cne 'demo2d' -or
    $meta['scene'].GetString() -cne 'assets/main.scene' -or $meta['gameplay'].GetString() -cne 'src/gameplay.wang') {
    throw 'Damage prefab requires a demo2d gameplay project with assets/main.scene'
}
if ($RequireBinding) {
    $null=Plain-File "$Project/src/damage_binding.wang" 2MB
    $null=Plain-File "$SourceDirectory/damage_binding.wang" 2MB
}
$text=Read-Data "$Project/assets/damage.prefab" 4000
if ($text -cmatch '[^\x09\x0A\x0D\x20-\x7E]|\\') {throw 'Expected plain ASCII damage prefab without escapes'}
$prefab=Read-Object $text @('format','node','script','enabled','digits','color','duration','size') @('tween','power')
if ($prefab['format'].GetString() -cne 'blackengine.damage-prefab/1') {throw 'Invalid damage prefab format'}
$hasTween=$prefab.ContainsKey('tween')
if ($hasTween -ne $prefab.ContainsKey('power')) {throw 'Damage tween and power must be specified together'}
if ($hasTween) {
    $presets=[string[]]@('rise','punch','arc','bounce','wave','shake','burst')
    $kind=[Array]::IndexOf($presets,$prefab['tween'].GetString())
    if ($kind -lt 0) {throw "Expected damage tween: $($presets -join ', ')"}
    $power=Integer $prefab['power'] 25 200
}
$name=$prefab['script'].GetString()
if ($name -cnotmatch '\A[A-Za-z][A-Za-z0-9_]{0,47}\z' -or
    ($hasTween -and $name -ieq 'damage_motion') -or
    $name -match '\A(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9]|main|gameplay|damage_binding)\z') {
    throw 'Expected a local Wang component basename'
}
# Check both the authored files and the actual compiler inputs, even when disabled.
$projectSource=[IO.Path]::Join($Project,'src')
foreach ($dir in ($projectSource,$SourceDirectory | Select-Object -Unique)) {
    if ($hasTween) {
        $script=Read-Data "$dir/$name.wang" 2MB
        if ($script.Contains([char]0) -or $script -cnotmatch '(?m)^// BlackEngine:damage-tween/1\r?$') {
            throw "Expected a standalone // BlackEngine:damage-tween/1 line in $name.wang"
        }
        $null=Plain-File "$dir/damage_motion.wang" 2MB
    } else {
        $null=Plain-File "$dir/$name.wang" 2MB
    }
}
$color=$prefab['color'].GetString()
if ($color -cnotmatch '\A[0-9A-F]{6}\z') {throw 'Expected an uppercase RRGGBB color'}
$rgb=[Convert]::ToInt32($color,16)
$nodeId=Integer $prefab['node'] 0 ([int]::MaxValue)
$size=Integer $prefab['size'] 1 24
$duration=Integer $prefab['duration'] 1 180
$digits=$prefab['digits']
if ($digits.GetArrayLength() -ne 10) {throw 'Expected exactly ten sprite indices'}
$tiles=foreach ($digit in $digits.EnumerateArray()) {
    $tile=Integer $digit 0 255
    "    tiles.Push($tile);"
}
$sceneFile=Plain-File "$Project/assets/main.scene" 8MB
$scene=& "$PSScriptRoot/read-scene.ps1" -Scene $sceneFile.FullName
$owner=$scene.nodes.Where({ $_.id -eq $nodeId },'First')
if ($owner.Count -ne 1) {throw "Unknown damage prefab owner: $nodeId"}
$enabled=($prefab['enabled'].GetBoolean() -and $owner[0].activeInHierarchy).ToString().ToLowerInvariant()
# The only interpolated string from the asset is a bounded ASCII identifier.
# Player snapshots retain the pool, so configuration is part of reload shape.
$create="component.create($nodeId, $enabled, tiles, $rgb, $duration, $size)"
$factory=if ($hasTween) {
    @"
    const pool = $create;
    component.configure(pool, $kind, $power);
    return new Binding { pool: pool };
"@
} else {
    # Keep the original source bytes for unmodified projects.
    "    return new Binding { pool: $create };"
}
$render=@"
pub fn emit(c: Binding, b: List<float64>, ox: float64, oy: float64, w: float64, h: float64) {
    if ($enabled) { component.emit(c.pool, b, ox, oy, w, h); }
}
"@
$impl=Read-Data "$SourceDirectory/$name.wang" 2MB
if ($impl -cmatch '(?m)^// BlackEngine:damage-batch/2\r?$') {
    # The frame-v2 adapter consumes the component's glyph scratch and appends
    # directly to its own sprite buffer. Older projects keep the emit contract.
    $render=@"
pub fn Measure(c: Binding, index: int64, used: int32, ox: float64, oy: float64, w: float64, h: float64) -> int32 {
    if ($enabled) { return c.pool.Measure(index, used, ox, oy, w, h); }
    return 0;
}
"@
}
$source=@"
import "$name.wang" as component;
@Version("1")
pub class Binding { pool: component.Pool; }
pub fn create() -> Binding {
    const tiles: List<int64> = List.New();
$($tiles -join [char]10)
$factory
}
pub fn hit(c: Binding, x: float64, y: float64, value: int64) {
    if ($enabled) { component.hit(c.pool, x, y, value); }
}
pub fn tick(c: Binding) {
    if ($enabled) { component.tick(c.pool); }
}
$render
"@
if ([IO.File]::Exists("$SourceDirectory/BattleNumberHelper.wang")) {
    $dispatch=if ($hasTween -and $impl -cmatch '(?m)^// BlackEngine:battle-number/1\r?$') {
        'return component.present(c.pool, x, y, value, style, segment, uid, critical, positive);'
    } else {
        # Legacy project components have no signed or style interface.
        'if (value <= 0 || positive || style == 13) { return false; } component.hit(c.pool, x, y, value); return true;'
    }
    $source+=[char]10+@"
pub fn present(c: Binding, x: float64, y: float64, value: int64, style: int64, segment: int64, uid: int64, critical: bool, positive: bool) -> bool {
    if ($enabled) { $dispatch }
    return false;
}
"@
}
$source.Replace([string][char]13,'')+[char]10
