#requires -Version 7.5
# Exercise actual native WGL builds. No installation or user log directory.
param([Parameter(Mandatory)][string]$Project,[Parameter(Mandatory)][string]$Other)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
$dir=[IO.Directory]::CreateDirectory("$root/build/windows/logs/$([guid]::NewGuid().ToString('N'))").FullName
$profiles=[IO.Directory]::CreateDirectory("$dir/本地").FullName
$app=& "$PSScriptRoot/check-profiles.ps1" -Project $Project -GraphicsBackend wgl
$second=& "$PSScriptRoot/check-profiles.ps1" -Project $Other -GraphicsBackend wgl
if ($app -ceq $second) { throw 'Use two distinct applications' }
$results=[Collections.Generic.List[object]]::new()
function Launch([string]$Game,[string]$Id='') {
    $path=(Get-Item -LiteralPath "$Game/build/player/Game.exe").FullName
    $start=[Diagnostics.ProcessStartInfo]::new($path)
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardInput=$true
    $start.RedirectStandardOutput=$true
    $start.RedirectStandardError=$true
    $start.Environment['LOCALAPPDATA']=$dir
    $start.ArgumentList.Add('--verify')
    if ($Id) {
        foreach ($arg in '--player-id',$Id,'--profile-root',$profiles) { $start.ArgumentList.Add($arg) }
    }
    $p=[Diagnostics.Process]::Start($start)
    try {
        $stderr=$p.StandardError.ReadToEndAsync()
        $p.StandardInput.Close()
        $frame=[IO.MemoryStream]::new()
        $copy=$p.StandardOutput.BaseStream.CopyToAsync($frame)
        if (!$p.WaitForExit(20000)) { $p.Kill(); throw 'Timed out' }
        $copy.GetAwaiter().GetResult() | Out-Null
        if ($p.ExitCode -or $frame.Length -ne 960*540*4 -or $stderr.Result -notmatch 'WGL renderer') {
            throw "Missing GPU probe: $($stderr.Result)"
        }
        $results.Add([ordered]@{pid=$p.Id;exe=(Get-FileHash -LiteralPath $path).Hash;slot=$Id;
            frame=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($frame.ToArray()))})
        $frame.Dispose()
    } finally { $p.Dispose() }
}
function Check([string]$Log) {
    $text=[IO.File]::ReadAllText($Log)
    foreach ($event in 'start','wgl','close') {
        if (!$text.Contains("event=$event ")) { throw "Missing $event in $Log" }
    }
    if (!$text.Contains('renderer=') -or $text.Contains($dir) -or $text.Contains('--player-id')) { throw 'Unexpected diagnostics' }
    return (Get-FileHash -LiteralPath $Log).Hash
}
$base="$dir/BlackEngine/Games/$app/logs"
$log="$base/player.log"
$otherLog="$dir/BlackEngine/Games/$second/logs/player.log"
Launch $Project
$initial=Check $log
Launch $Other
$otherHash=Check $otherLog
if ($initial -ne (Check $log)) { throw 'Another app wrote our journal' }
Launch $Project 'p1'
$one="$profiles/$app/p1/BlackEngine/Games/$app/logs/player.log"
$two="$profiles/$app/p2/BlackEngine/Games/$app/logs/player.log"
$oneHash=Check $one
Launch $Project 'p2'
$null=Check $two
if ($oneHash -ne (Check $one) -or $initial -ne (Check $log)) { throw 'Player account log crossover' }
# Seed exactly 5 MiB of real non-sparse records, not a mocked size.
$line=[Text.Encoding]::ASCII.GetBytes(('WGL test record'.PadRight(126,'.'))+[char]13+[char]10)
$file=[IO.File]::Create($log)
try { for ($i=0;$i -lt 40960;++$i) { $file.Write($line) } }
finally { $file.Dispose() }
$full=(Get-FileHash -LiteralPath $log).Hash
Launch $Project
$first="$base/player.1.log"
if ((Get-Item -LiteralPath $first).Length -ne 5MB -or (Get-FileHash -LiteralPath $first).Hash -ne $full) { throw '5 MiB rotation failed' }
Copy-Item -LiteralPath $first -Destination "$dir/full-volume.log"
$recent=[Collections.Generic.List[string]]::new()
for ($i=0;$i -lt 9;++$i) {
    $recent.Insert(0,(Check $log))
    [IO.File]::SetLastWriteTime($log,[DateTime]::Today.AddDays(-1))
    Launch $Project
    if ((Check $first) -ne $recent[0]) { throw 'Date rotation failed' }
}
if (@(Get-ChildItem -LiteralPath $base -File -Filter '*.log').Count -ne 8) { throw 'Unexpected archive count' }
foreach ($n in 1..7) {
    if ((Check "$base/player.$n.log") -ne $recent[$n-1]) { throw 'Unexpected archive order' }
}
$last=Check $log
$busy=[IO.File]::Open("$base/writer.lock",'Open','ReadWrite','None')
try { Launch $Project } finally { $busy.Dispose() }
if ($last -ne (Check $log) -or $otherHash -ne (Check $otherLog)) { throw 'Lock or application isolation failure' }
$results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$dir/results.json"
"PASS Windows journal $app $second; 5 MiB, 9 day changes, 7 archives, lock and profile isolation; proof=$dir"
