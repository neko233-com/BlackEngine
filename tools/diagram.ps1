#requires -Version 7.7
[CmdletBinding()]
param(
    [ValidateSet('Inspect','New','Svg')][string]$Action='Inspect',
    [Parameter(Mandatory)][string]$File,
    [string]$Out
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$File=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($File)
if (!$File.EndsWith('.diagram.json',[StringComparison]::Ordinal)) {
    throw 'Expected a .diagram.json document'
}
if ($Action -eq 'Svg') {
    if (!$Out -or !$Out.EndsWith('.svg',[StringComparison]::Ordinal)) {throw 'Svg requires -Out <file.svg>'}
    $Out=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
} elseif ($Out) { throw 'Out only applies to Svg' }

if ($Action -eq 'New') {
    if (Test-Path -LiteralPath $File) {throw 'The diagram already exists'}
} else {
    $inputFile=Get-Item -LiteralPath $File -Force
    if ($inputFile.PSIsContainer -or $inputFile.LinkType -or ($inputFile.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        $inputFile.Length -lt 1 -or $inputFile.Length -gt 128KB) {throw 'Expected a regular diagram document of at most 128 KiB'}
}

$run=New-BeRunCache
try {
    $compile=@{Wang=(Get-Wang);Root=$root;Entry=(Join-Path $root 'src/tools/DiagramCli.wang')
        OutDir=(Join-Path $run.FullName 'bin');TimeoutSeconds=90;ExtraArgs=@('--backend','native','--no-plugins')}
    $tool=Invoke-BeBuildBin @compile
    if ($Action -ne 'New') {Copy-Item -LiteralPath $File -Destination (Join-Path $run.FullName 'input.diagram.json')}
    Push-Location -LiteralPath $run.FullName
    try { $result=Invoke-BeProcess $tool.Exe.FullName @($Action.ToLowerInvariant()) 30 }
    finally { Pop-Location }
    if ($Action -eq 'Inspect') {return $result}

    $destination=if ($Action -eq 'Svg') {$Out} else {$File}
    $existing=Get-Item -LiteralPath $destination -Force -ErrorAction SilentlyContinue
    if ($existing -and ($existing.PSIsContainer -or $existing.LinkType -or
        ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint))) {throw 'Unsafe diagram output'}
    $temporary="$destination.$([Guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::WriteAllText($temporary,([string]$result)+"`n",[Text.UTF8Encoding]::new($false))
        [IO.File]::Move($temporary,$destination,($Action -eq 'Svg'))
    } finally { if ([IO.File]::Exists($temporary)) {[IO.File]::Delete($temporary)} }
    [ordered]@{ok=$true;file=$destination;sha256=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()} |
        ConvertTo-Json -Compress
} finally {Close-BeRunCache $run}
