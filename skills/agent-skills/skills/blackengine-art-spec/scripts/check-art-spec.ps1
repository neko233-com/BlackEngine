#requires -Version 7.5
<#
Validate a project's art.spec.json against the BlackEngine art naming/size outline.
Checks: schema, id naming (img_/bg_/icon_ + module + uid), duplicate ids/files, category dir,
allowed size (or approved exception), registered file existence (placeholders may be missing),
and PNG dimensions when the file exists.
#>
param(
    [string]$Project = '.',
    [string]$Spec = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Fail([string]$Message, [int]$Code = 2) {
    [ordered]@{ schema = 'blackengine.art-spec-check/1'; ok = $false; error = $Message } | ConvertTo-Json -Compress -Depth 6
    exit $Code
}

if (![IO.Directory]::Exists($Project)) { Fail "project directory not found: $Project" }
$projectRoot = [IO.Path]::GetFullPath($Project)
if ([string]::IsNullOrWhiteSpace($Spec)) { $Spec = Join-Path $projectRoot 'art.spec.json' }
elseif (![IO.Path]::IsPathRooted($Spec)) { $Spec = Join-Path $projectRoot $Spec }
if (![IO.File]::Exists($Spec)) { Fail "art.spec.json not found: $Spec" }
try {
    $doc = Get-Content -LiteralPath $Spec -Raw | ConvertFrom-Json -AsHashtable -DateKind String
} catch {
    Fail "art.spec.json is not valid JSON: $($_.Exception.Message)"
}
$errors = [Collections.Generic.List[string]]::new()
$warnings = [Collections.Generic.List[string]]::new()

if ([string]$doc['format'] -cne 'blackengine.art-spec/1') { $errors.Add("format must be blackengine.art-spec/1") }
$canvas = $doc['canvas']
if ($canvas -isnot [System.Collections.IDictionary]) { $errors.Add('canvas is required') }
else {
    if ([int64]$canvas['width'] -le 0 -or [int64]$canvas['height'] -le 0) { $errors.Add('canvas width/height must be positive') }
}
$cats = $doc['categories']
if ($cats -isnot [System.Collections.IDictionary] -or $cats.Count -eq 0) { $errors.Add('categories is required') }

function Get-AllowedSizes($cat) {
    $out = @()
    if ($cat -is [System.Collections.IDictionary] -and $null -ne $cat['sizes']) { $out = @($cat['sizes'] | ForEach-Object { [string]$_ }) }
    return $out
}

$exceptions = @()
if ($null -ne $doc['exceptions']) {
    foreach ($e in @($doc['exceptions'])) {
        if ($e -isnot [System.Collections.IDictionary]) { $errors.Add('exception entries must be objects'); continue }
        $eid = [string]$e['id']
        if ([string]::IsNullOrWhiteSpace($eid)) { $errors.Add('exception missing id'); continue }
        if ($e['approved'] -ne $true) { $errors.Add("exception for $eid is not approved=true") }
        if ([string]::IsNullOrWhiteSpace([string]$e['reason'])) { $errors.Add("exception for $eid missing reason") }
        $exceptions += $e
    }
}

$seenIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$seenFiles = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$assets = @($doc['assets'])
if ($null -eq $doc['assets']) { $errors.Add('assets array is required'); $assets = @() }
$checked = 0

function Read-PngSize([string]$Path) {
    $fs = [IO.File]::OpenRead($Path)
    try {
        $head = New-Object byte[] 24
        $read = $fs.Read($head, 0, 24)
        if ($read -lt 24) { return $null }
        $sig = [byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
        for ($i = 0; $i -lt 8; $i++) { if ($head[$i] -ne $sig[$i]) { return $null } }
        $w = ([int64]$head[16] -shl 24) -bor ([int64]$head[17] -shl 16) -bor ([int64]$head[18] -shl 8) -bor [int64]$head[19]
        $h = ([int64]$head[20] -shl 24) -bor ([int64]$head[21] -shl 16) -bor ([int64]$head[22] -shl 8) -bor [int64]$head[23]
        return @{ width = $w; height = $h }
    } finally { $fs.Dispose() }
}

foreach ($a in $assets) {
    $checked++
    if ($a -isnot [System.Collections.IDictionary]) { $errors.Add("asset #$checked is not an object"); continue }
    $id = [string]$a['id']
    $cat = [string]$a['category']
    $file = [string]$a['file']
    $usage = [string]$a['usage']
    $placeholder = ($a['placeholder'] -eq $true)
    if ($id -notmatch '\A([a-z0-9]+)_([a-z0-9]+)_([a-z0-9]+)\z') {
        $errors.Add("invalid asset id '$id' (want prefix_module_uid, lowercase a-z0-9)"); continue
    }
    $prefix = $Matches[1]
    if ($prefix -cne $cat) { $errors.Add("$id : category '$cat' must match id prefix '$prefix'") }
    if (-not $seenIds.Add($id)) { $errors.Add("duplicate asset id: $id") }
    if ($cats -isnot [System.Collections.IDictionary] -or -not $cats.Contains($cat)) {
        $errors.Add("$id : category '$cat' is not declared in categories"); continue
    }
    $cdef = $cats[$cat]
    $dir = ([string]$cdef['dir']).Replace('\', '/').TrimEnd('/')
    $fmt = [string]$cdef['format']
    if ([string]::IsNullOrWhiteSpace($dir)) { $errors.Add("$id : category '$cat' missing dir"); continue }
    if ($dir.Contains('..') -or $dir.StartsWith('/')) { $errors.Add("$id : category dir must be project-relative: $dir"); continue }
    if ($fmt -cne 'png') { $errors.Add("$id : only png is supported by this checker (got '$fmt')") }
    if ([string]::IsNullOrWhiteSpace($usage)) { $errors.Add("$id : usage (使用画面/用途) is required") }
    $width = 0; $height = 0
    try { $width = [int64]$a['width']; $height = [int64]$a['height'] } catch { }
    if ($width -le 0 -or $height -le 0) { $errors.Add("$id : width/height must be positive integers"); continue }
    $normFile = $file.Replace('\', '/')
    if ([string]::IsNullOrWhiteSpace($normFile) -or $normFile.Contains('..') -or [IO.Path]::IsPathRooted($normFile)) {
        $errors.Add("$id : file must be project-relative without '..': $file"); continue
    }
    if (-not $normFile.StartsWith("$dir/", [StringComparison]::Ordinal) -or !$normFile.EndsWith(".png", [StringComparison]::OrdinalIgnoreCase)) {
        $errors.Add("$id : file '$normFile' must be under '$dir/' and end with .png")
    }
    $expectedName = "$id.png"
    if ([IO.Path]::GetFileName($normFile) -cne $expectedName) { $errors.Add("$id : file name must be $expectedName (got $(Split-Path $normFile -Leaf))") }
    if (-not $seenFiles.Add($normFile)) { $errors.Add("duplicate file registration: $normFile") }

    $sizeKey = "$($width)x$($height)"
    $allowed = Get-AllowedSizes $cdef
    $okSize = ($allowed -contains '*') -or ($allowed -contains $sizeKey)
    if (-not $okSize) {
        $foundException = $false
        foreach ($e in $exceptions) {
            if ([string]$e['id'] -ceq $id -and [int64]$e['width'] -eq $width -and [int64]$e['height'] -eq $height) { $foundException = $true; break }
        }
        if ($foundException) { $okSize = $true }
        else { $errors.Add("$id : size $sizeKey is not in category '$cat' allowed sizes [$($allowed -join ', ')] and has no approved exception") }
    }
    if ($placeholder -and ([string]$a['status'] -ceq '[x]')) {
        $warnings.Add("$id : status is [x] but placeholder=true ([x] only notes delivery, not verification)")
    }
    $full = Join-Path $projectRoot $normFile
    if (![IO.File]::Exists($full)) {
        if ($placeholder) { $warnings.Add("$id : placeholder file not delivered yet: $normFile") }
        else { $errors.Add("$id : registered file is missing: $normFile") }
    } else {
        $eff = Read-PngSize $full
        if ($null -eq $eff) { $errors.Add("$id : not a valid PNG signature: $normFile") }
        elseif ($eff.width -ne $width -or $eff.height -ne $height) {
            $errors.Add("$id : PNG is $($eff.width)x$($eff.height) but registered $sizeKey")
        }
    }
}

$report = [ordered]@{
    schema = 'blackengine.art-spec-check/1'; ok = ($errors.Count -eq 0); project = $projectRoot; spec = $Spec
    assetCount = $checked; errors = @($errors); warnings = @($warnings)
}
$report | ConvertTo-Json -Compress -Depth 6
if ($errors.Count -gt 0) { exit 1 }
exit 0
