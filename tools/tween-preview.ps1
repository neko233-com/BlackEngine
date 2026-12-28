#requires -Version 7.7
[CmdletBinding()]
param([Parameter(Position=0,ValueFromRemainingArguments=$true)][string[]]$Tokens)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'The native GDI preview tool requires Windows x64.'
}
if (!$Tokens.Count -or $Tokens[0] -eq 'help') {
    'be tween open | sample | smoke | shot NEW.png [from=N to=N duration=MS delay=MS loops=N yoyo=0|1 hz=N ease=NAME lang=zh-CN|zh-TW|en] [ticks=N | seek=N | reset] ...'
    return
}
$mode=$Tokens[0]
if ($mode -cnotin 'open','sample','shot','smoke') { throw 'Expected open, sample, shot or smoke' }
$at=1
if ($mode -eq 'shot') {
    if ($Tokens.Count -lt 2) { throw 'Expected a new PNG path' }
    $file=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Tokens[1])
    if ([IO.Path]::GetExtension($file) -ine '.png' -or [IO.Path]::Exists($file) -or
        ![IO.Directory]::Exists([IO.Path]::GetDirectoryName($file))) {throw 'Expected a new .png in an existing directory'}
    $at++
}
$locale=(Get-UICulture).Name
$lang=if ($locale -match '^zh-(TW|HK|MO|Hant)') {'zh-TW'} elseif ($locale -match '^zh') {'zh-CN'} else {'en'}
$opts=@{from=0; to=100; duration=1000; delay=0; hz=60; loops=1; yoyo=0; lang=$lang; ease='out_cubic'}
$commands=[Collections.Generic.List[string]]::new()
for (; $at -lt $Tokens.Count; $at++) {
    $arg=$Tokens[$at]
    if ($arg -cmatch '^(reset|(ticks|seek)=[0-9]{1,9})$') { $commands.Add($arg);continue }
    if ($commands.Count -or $arg -cnotmatch '^([a-z]+)=(.+)$') { throw "Expected configuration before playback commands: $arg" }
    $name=$Matches[1]
    $value=$Matches[2]
    if (!$opts.ContainsKey($name)) {throw "Unknown option: $name"}
    if ($name -eq 'lang') {
        if ($value -cnotin 'zh-CN','zh-TW','en') {throw 'Expected zh-CN, zh-TW or en'}
    } elseif ($name -eq 'ease') {
        if ($value -cnotmatch '^[a-z_]{1,32}$') {throw 'Expected easing name'}
    } else {
        if ($value -cnotmatch '^-?[0-9]{1,7}$') {throw 'Expected integer configuration values'}
        $value=[int]$value
    }
    $opts[$name]=$value
}
if ($commands.Count -gt 256 -or [math]::Abs($opts.from) -gt 1000000 -or [math]::Abs($opts.to) -gt 1000000 -or
    $opts.duration -lt 0 -or $opts.duration -gt 600000 -or $opts.delay -lt 0 -or $opts.delay -gt 600000 -or
    $opts.hz -lt 1 -or $opts.hz -gt 1000 -or $opts.loops -lt -1 -or $opts.loops -gt 1000 -or $opts.loops -eq 0 -or
    $opts.yoyo -notin 0,1) {throw 'Invalid tween preview range; see docs/tween-preview.md'}
$wang=Get-Wang
$lease=New-BeRunCache
try {
    Push-Location -LiteralPath $root
    try {
        if ($mode -eq 'smoke') {
            # Entry checking only visits reachable code. Check the libraries too,
            # including resize, editable line measurement and error paths.
            foreach ($unit in 'src/platform/ImeWin32.wang','src/platform/WindowWin32.wang',
                'src/ui/Gdi.wang','src/tools/TweenPreviewCli.wang') {
                $null=Invoke-BeProcess $wang @('check',$unit,'--ownership') 60
            }
        }
        $out=Join-Path $lease.FullName 'out'
        $null=Invoke-BeProcess $wang @('build-bin','src/tools/TweenPreviewCli.wang','--backend','native','--no-plugins','-o',$out) 120
    } finally { Pop-Location }
    $timeout=if ($mode -eq 'open') {28800} else {45}
    $argv=@($mode,$opts.lang,$opts.ease,$opts.from,$opts.to,$opts.duration,$opts.delay,$opts.loops,$opts.yoyo,$opts.hz)+$commands.ToArray()
    Push-Location -LiteralPath $lease.FullName
    try {
        $report=Invoke-BeProcess "$out/blackengine.exe" $argv $timeout
        if ($mode -eq 'shot') { [IO.File]::Copy("$($lease.FullName)/tween.png",$file,$false) }
        $report
    } finally { Pop-Location }
} finally { Close-BeRunCache $lease }
