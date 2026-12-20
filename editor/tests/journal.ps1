#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/journal-$([guid]::NewGuid().ToString('N'))").FullName
$project=[IO.Directory]::CreateDirectory("$out/测试 Project").FullName
$profile=[IO.Directory]::CreateDirectory("$out/本机 目录").FullName
$logs="$profile/BlackEngine/Editor/logs"
$log="$logs/editor.log"
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Journal.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
} finally { Pop-Location }
function Start-Probe([string]$Event,[string]$Folder=$profile) {
    $si=[Diagnostics.ProcessStartInfo]::new("$out/bin/BlackEngine-Editor.exe")
    $si.Environment['LOCALAPPDATA']=$Folder
    $si.UseShellExecute=$false
    $si.CreateNoWindow=$true
    $si.ArgumentList.Add($project)
    $si.ArgumentList.Add($Event)
    return [Diagnostics.Process]::Start($si)
}
function Test-Probe([string]$Event,[int]$Expected=0,[string]$Folder=$profile) {
    $p=Start-Probe $Event $Folder
    try {
        if (!$p.WaitForExit(10000)) { $p.Kill(); throw 'Hung journal probe' }
        if ($p.ExitCode -ne $Expected) { throw "Unexpected status $($p.ExitCode), expected $Expected" }
    } finally { $p.Dispose() }
}
function Hash([string]$Path) { return (Get-FileHash -LiteralPath $Path).Hash }
Test-Probe open
if ([IO.File]::ReadAllText($log) -cnotmatch '\A\d{4}-\d\d-\d\d \d\d:\d\d:\d\d pid=\d+ event=open\r\n\z') { throw 'Incorrect log format' }
$before=Hash $log
Test-Probe 'user-controlled text' 3
Test-Probe 'warning' 3 $project
$nested=[IO.Directory]::CreateDirectory("$project/cache").FullName
Test-Probe 'info' 3 $nested
if ([IO.Directory]::Exists("$project/BlackEngine") -or [IO.Directory]::Exists("$nested/BlackEngine")) { throw 'Wrote inside game workspace' }
$busy=[IO.File]::Open("$logs/writer.lock",'Open','ReadWrite','None')
try { Test-Probe 'error' 3 }
finally { $busy.Dispose() }
if ($before -cne (Hash $log)) { throw 'Invalid input modified log' }
$target=[IO.Directory]::CreateDirectory("$out/sentinel").FullName
$linked=[IO.Directory]::CreateDirectory("$out/linked").FullName
$null=New-Item -ItemType Junction -Path "$linked/BlackEngine" -Target $target
try {
    Test-Probe open 3 $linked
    if ([IO.Directory]::Exists("$target/Editor")) { throw 'Journal followed a junction' }
} finally { Remove-Item -LiteralPath "$linked/BlackEngine" }
$null=New-Item -ItemType HardLink -Path "$target/log" -Target $log
try { Test-Probe open 3 }
finally { Remove-Item -LiteralPath "$target/log" }
if ($before -cne (Hash $log)) { throw 'Journal followed a hard link' }
$file=[IO.File]::Create($log)
$line=[Text.Encoding]::ASCII.GetBytes('record'.PadRight(126,'.')+[char]13+[char]10)
try { for ($i=0;$i -lt 40960;++$i) { $file.Write($line) } }
finally { $file.Dispose() }
$full=Hash $log
Test-Probe build
if ((Get-Item -LiteralPath "$logs/editor.1.log").Length -ne 5MB -or (Hash "$logs/editor.1.log") -ne $full) { throw 'Size rollover failed' }
Copy-Item -LiteralPath "$logs/editor.1.log" -Destination "$out/full-volume.log"
$history=[Collections.Generic.List[string]]::new()
foreach ($tag in 'play','live','stop','toolbar','import','reload','duo','save','close') {
    $history.Insert(0,(Hash $log))
    [IO.File]::SetLastWriteTime($log,[DateTime]::Today.AddDays(-1))
    Test-Probe $tag
    if ((Hash "$logs/editor.1.log") -ne $history[0]) { throw 'Local date rollover failed' }
}
if (@(Get-ChildItem -LiteralPath $logs -File -Filter '*.log').Count -ne 8) { throw 'Archive count mismatch' }
foreach ($i in 1..7) { if ((Hash "$logs/editor.$i.log") -ne $history[$i-1]) { throw 'Archive order mismatch' } }
$children=@(1..12 | ForEach-Object { Start-Probe info })
$accepted=0
foreach ($p in $children) {
    try {
        if (!$p.WaitForExit(10000)) { $p.Kill(); throw 'Hung concurrent writer' }
        if ($p.ExitCode -eq 0) { ++$accepted }
        elseif ($p.ExitCode -ne 3) { throw "Unexpected exit $($p.ExitCode)" }
    } finally { $p.Dispose() }
}
$lines=[IO.File]::ReadAllLines($log)
if (!$accepted -or $lines.Count -ne 1+$accepted -or @($lines -cnotmatch '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d pid=\d+ event=(close|info)$').Count) {
    throw 'Concurrent writer corruption'
}
"PASS editor journal 5 MiB, 9 dates, 7 archives, $accepted of 12 concurrent records committed; pin, hard link, junction and project guards. $out"
