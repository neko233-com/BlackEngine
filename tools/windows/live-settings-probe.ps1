# Exercise the real settings watcher with a private project copy. The
# already compiled PreviewOnly EXE must match installed WGL probe frames.
function Test-LiveEdits($Game,[string]$Exe) {
    $copy=[IO.Directory]::CreateDirectory("$run/live-edit").FullName
    foreach ($item in 'assets','player.settings.json','game.settings.json','blackengine.project.json') {
        Copy-Item -LiteralPath "$($Game.Project)/$item" -Destination $copy -Recurse
    }
    $reference=@{}
    foreach ($row in (Get-Content "$($Game.Proof)/frames.json" -Raw | ConvertFrom-Json)) {
        $reference[$row.tag]=$row.sha256
    }
    $settings=Get-Content "$copy/game.settings.json" -Raw | ConvertFrom-Json
    $sid=[guid]::NewGuid().ToString('N')
    $local="$root/build/graph-preview/$sid"
    $file="$local/BlackEngine/Player/active.bepack"
    function Wait-Pack([int]$Version,[int]$Speed) {
        $timer=[Diagnostics.Stopwatch]::StartNew()
        while ($timer.ElapsedMilliseconds -lt 45000) {
            if ([IO.File]::Exists($file)) {
                $data=[IO.File]::ReadAllBytes($file)
                if ([BitConverter]::ToInt32($data,4) -eq $Version) {
                    if ($data[23] -ne $Speed) { throw 'Unexpected Live speed' }
                    return
                }
            }
            if ($watcher.HasExited) { break }
            Start-Sleep -Milliseconds 100
        }
        throw "Live did not commit version $Version"
    }
    function Edit-Settings([int]$Speed,[int]$Palette,[int]$Version) {
        $settings.speed=$Speed
        $settings.palette=$Palette
        $settings | ConvertTo-Json | Set-Content -LiteralPath "$copy/edited.tmp"
        [IO.File]::Move("$copy/edited.tmp","$copy/game.settings.json",$true)
        Wait-Pack $Version $Speed
    }
    function Live-Frame([string]$Tag,[byte[]]$Command) {
        if ($Command) {
            $pipe=$client.StandardInput.BaseStream
            $pipe.Write($Command,0,$Command.Length)
            $pipe.Flush()
        }
        $read=$client.StandardOutput.BaseStream.ReadExactlyAsync($pixels,0,$pixels.Length,[Threading.CancellationToken]::None)
        if (!$read.AsTask().Wait(30000)) { throw 'Live WGL frame timed out' }
        $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pixels))
        if ($hash -cne $reference["tune-$Tag"]) { throw "Live frame disagrees with the installed probe: $Tag" }
        $results.Add([ordered]@{tag="edit-$Tag";pid=$client.Id;sha256=$hash})
    }
    $cmd=[Diagnostics.ProcessStartInfo]::new("$PSHOME/pwsh.exe")
    $cmd.UseShellExecute=$false
    $cmd.CreateNoWindow=$true
    $cmd.RedirectStandardOutput=$cmd.RedirectStandardError=$true
    foreach ($arg in '-NoProfile','-File',"$root/tools/live-graph.ps1",'-Project',$copy,'-Session',$sid,'-MaxCommits','3','-CookCache',"$run/cook") {
        $cmd.ArgumentList.Add($arg)
    }
    $watcher=[Diagnostics.Process]::Start($cmd)
    $log=$watcher.StandardOutput.ReadToEndAsync()
    $err=$watcher.StandardError.ReadToEndAsync()
    $client=$null
    try {
        Wait-Pack 1 1
        $start=[Diagnostics.ProcessStartInfo]::new($Exe,'--verify')
        $start.Environment['LOCALAPPDATA']=$local
        $start.UseShellExecute=$false
        $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
        $client=[Diagnostics.Process]::Start($start)
        $trace=$client.StandardError.ReadToEndAsync()
        $pixels=[byte[]]::new(960*540*4)
        $tick=[byte[]](@(84)+[BitConverter]::GetBytes([long]16666667))
        Live-Frame open
        Live-Frame focus @(65)
        Live-Frame right @(75,68,1)
        Live-Frame one $tick
        Edit-Settings 3 0 2
        Live-Frame boost $tick
        Live-Frame day $tick
        Edit-Settings 2 1 3
        Live-Frame night @(43)
        Live-Frame two $tick
        $client.StandardInput.Close()
        if (!$client.WaitForExit(5000) -or $client.ExitCode -or !$watcher.WaitForExit(5000) -or $watcher.ExitCode) {
            throw 'Live watcher or player did not exit cleanly'
        }
        if ($trace.GetAwaiter().GetResult() -notmatch 'BE4 reused speed=3' -or
            $log.GetAwaiter().GetResult() -notmatch 'BE4 active version=2 fetched=0') {
            throw 'Speed-only Live change fetched or uploaded resources'
        }
    } finally {
        foreach ($proc in $client,$watcher) {
            if (!$proc) { continue }
            if (!$proc.HasExited) { $proc.Kill($true);$proc.WaitForExit() }
            $proc.Dispose()
        }
        $log.GetAwaiter().GetResult(),$err.GetAwaiter().GetResult() | Set-Content "$run/watcher.log"
        if ($client) { $trace.GetAwaiter().GetResult() | Set-Content "$run/live-edit.log" }
    }
}
