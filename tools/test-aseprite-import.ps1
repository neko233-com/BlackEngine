#requires -Version 7.5
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$be = "$PSScriptRoot/be.ps1"
$rejections = 0
function Write-Utf8([string]$Path, [string]$Text) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Assert-True([bool]$Condition, [string]$Message) { if (!$Condition) { throw $Message } }
function Invoke-Be([string[]]$Arguments) {
    $raw = @(& $be @Arguments)
    if ($raw.Count -ne 1) { throw "Expected one JSON line, got $($raw.Count): $($raw -join ' | ')" }
    return ($raw[0] | ConvertFrom-Json -DateKind String)
}
function Assert-Fails([scriptblock]$Case, [string]$Pattern) {
    try { $null = & $Case } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw "Wrong rejection: $($_.Exception.Message)" }
        $script:rejections++
        return
    }
    throw "Accepted invalid aseprite import: $Pattern"
}
$hex = 'ef000000e0a50100020002000800000000006400000000000000000000000000ff00010100000000010001000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000006f000000faf1030032000000030000001b0000000420010000000000000000000000ff00000003006964781e0000000520000000000000ff000000000000000000020002000001000126000000192002000000000000000100000000000000000000000000ff0000ff000000ff0080'
$run = New-BeRunCache
try {
    $p = $run.FullName
    Write-Utf8 "$p/blackengine.project.json" '{"format":"blackengine.project/1","name":"aseprite-test"}'
    $source = "$p/assets/art/hero.aseprite"
    [void][IO.Directory]::CreateDirectory("$p/assets/art")
    [IO.File]::WriteAllBytes($source, [Convert]::FromHexString($hex))

    $first = Invoke-Be @('asset', 'aseprite', $p, 'assets/art/hero.aseprite')
    $png = "$p/assets/art/hero.png"
    Assert-True ($first.format -ceq 'blackengine.aseprite/1' -and $first.action -ceq 'import' -and $first.asset -ceq 'assets/art/hero.aseprite' -and
        $first.output -ceq 'assets/art/hero.png' -and $first.width -eq 2 -and $first.height -eq 2 -and $first.frames -eq 1 -and $first.layers -eq 1) "Wrong import result: $($first | ConvertTo-Json -Compress)"
    Assert-True (Test-Path -LiteralPath $png -PathType Leaf) 'PNG output missing'
    $bytes = [IO.File]::ReadAllBytes($png)
    Assert-True ($bytes.Length -eq $first.bytes -and ($bytes[0..7] -join ',') -ceq '137,80,78,71,13,10,26,10') 'Invalid PNG signature or size'
    Assert-True (([int]$bytes[16] -shl 24) -bor ([int]$bytes[17] -shl 16) -bor ([int]$bytes[18] -shl 8) -bor [int]$bytes[19] -eq 2 -and
        ([int]$bytes[20] -shl 24) -bor ([int]$bytes[21] -shl 16) -bor ([int]$bytes[22] -shl 8) -bor [int]$bytes[23] -eq 2) 'Wrong PNG dimensions'
    Assert-True ($first.sha256 -ceq (Get-FileHash -LiteralPath $png -Algorithm SHA256).Hash.ToLowerInvariant()) 'Digest mismatch'
    Assert-True ($first.guid -cmatch '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z') 'Missing PNG GUID'
    Assert-True (Test-Path -LiteralPath "$source.meta" -PathType Leaf) 'Source aseprite sidecar missing'
    Assert-True (Test-Path -LiteralPath "$png.meta" -PathType Leaf) 'PNG sidecar missing'
    $verify = Invoke-Be @('asset', 'verify', $p)
    Assert-True ($verify.assets -eq 2 -and $verify.guids -eq 2) "Verify counts wrong: $($verify | ConvertTo-Json -Compress)"

    $second = Invoke-Be @('asset', 'aseprite', $p, 'assets/art/hero.aseprite', '0')
    Assert-True ($second.sha256 -ceq $first.sha256 -and $second.guid -ceq $first.guid) 'Reimport changed output or identity'

    Assert-Fails { Invoke-Be @('asset', 'aseprite', $p, 'assets/art/hero.aseprite', '9') } 'Unsupported aseprite frame|failed|exit'
    Assert-Fails { Invoke-Be @('asset', 'aseprite', $p, 'assets/art/hero.png') } 'Expected a .aseprite asset'
    Assert-Fails { Invoke-Be @('asset', 'aseprite', $p, 'assets/../hero.aseprite') } 'Invalid asset path'
    Assert-Fails { Invoke-Be @('asset', 'aseprite', $p, 'assets/art/hero~.aseprite') } 'Invalid asset path|not found'
    Assert-True ((Get-FileHash -LiteralPath $png -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $first.sha256) 'Failed import modified PNG'
    [ordered]@{ format = 'blackengine.aseprite-test/1'; ok = $true; bytes = $first.bytes; sha256 = $first.sha256; guid = $first.guid; rejections = $rejections } | ConvertTo-Json -Compress
} finally {
    Close-BeRunCache $run
}