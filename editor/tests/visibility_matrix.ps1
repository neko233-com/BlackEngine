#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/visibility-matrix-$([guid]::NewGuid().ToString('N'))").FullName
"Visibility matrix: $out"
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/VisibilityMatrix.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
} finally { Pop-Location }

# Each process owns one hidden WGL context and one contiguous range. Short
# shards bound the native allocation lifetime; only one process runs at once.
$elapsed=[Diagnostics.Stopwatch]::StartNew()
$reports=@()
$shard=2187
foreach ($projection in 'ortho','perspective') {
    $stats=[pscustomobject]@{
        projection=$projection; renderer=''; seconds=0.0; peakBytes=0L
        cases=0; picks=0; hits=0; locked=0; hidden=0; draws=0; shards=0
    }
    $log="$out/$projection.log"
    for ($start=0;$start -lt 59049;$start+=$shard) {
        $si=[Diagnostics.ProcessStartInfo]::new("$out/bin/BlackEngine-Editor.exe")
        $si.WorkingDirectory=$out
        $si.WindowStyle='Hidden'
        $si.CreateNoWindow=$true
        $si.UseShellExecute=$false
        $si.RedirectStandardOutput=$true
        $si.RedirectStandardError=$true
        foreach ($arg in $projection,$start,$shard) { $si.ArgumentList.Add($arg) }
        $p=[Diagnostics.Process]::Start($si)
        try {
            $stdout=$p.StandardOutput.ReadToEndAsync()
            $stderr=$p.StandardError.ReadToEndAsync()
            $watch=[Diagnostics.Stopwatch]::StartNew()
            while (!$p.WaitForExit(200)) {
                if ($watch.Elapsed.TotalSeconds -gt 180) { throw "Timed out: $projection $start" }
                $p.Refresh()
                if (!$p.HasExited) { $stats.peakBytes=[Math]::Max($stats.peakBytes,$p.PeakWorkingSet64) }
            }
            $stats.seconds+=$watch.Elapsed.TotalSeconds
            $text=$stdout.GetAwaiter().GetResult().TrimEnd()
            $errorText=$stderr.GetAwaiter().GetResult().TrimEnd()
            $text | Add-Content -LiteralPath $log
            if ($errorText) { $errorText | Add-Content -LiteralPath $log }
            $lines=$text -split '\r?\n'
            $renderer=@($lines | Where-Object { $_ -cmatch '^wang-gui OpenGL: .+' })
            if ($p.ExitCode -or $renderer.Count -ne 1 -or $renderer[0] -match 'GDI Generic|llvmpipe|SwiftShader|software') {
                throw "WGL probe failed: $projection $start; see $log"
            }
            if ($start -eq 0) { $stats.renderer=$renderer[0].Substring(17) }
            if ($stats.renderer -cne $renderer[0].Substring(17)) { throw "Renderer changed: $log" }
            if ($lines[-1] -cnotmatch "^PASS $projection start=$start cases=$shard picks=(\d+) hits=(\d+) locked=(\d+) hidden=(\d+) draws=(\d+)$") {
                throw "Incomplete native report: $projection $start; see $log"
            }
            if ([int]$Matches[1] -ne 10*$shard -or [int]$Matches[2]+[int]$Matches[3]+[int]$Matches[4] -ne 10*$shard) {
                throw "Incomplete readbacks: $projection $start"
            }
            $stats.cases+=$shard
            $stats.picks+=[int]$Matches[1]; $stats.hits+=[int]$Matches[2]
            $stats.locked+=[int]$Matches[3]; $stats.hidden+=[int]$Matches[4]
            $stats.draws+=[int]$Matches[5]; $stats.shards++
            $lines[-1]
        } finally {
            if (!$p.HasExited) { $p.Kill(); $p.WaitForExit() }
            $p.Dispose()
        }
    }
    if ($stats.cases -ne 59049 -or $stats.picks -ne 590490 -or $stats.hits -ne 196830 -or
        $stats.locked -ne 196830 -or $stats.hidden -ne 196830 -or $stats.draws -ne 1024) {
        throw "Unexpected ternary counts: $projection"
    }
    $reports+=$stats
}
$elapsed.Stop()
$draws=($reports | Measure-Object draws -Sum).Sum
$summary=[ordered]@{
    elapsedSeconds=$elapsed.Elapsed.TotalSeconds
    cases=($reports | Measure-Object cases -Sum).Sum
    scenePickIdReadbacks=($reports | Measure-Object picks -Sum).Sum
    rgbaMaskReadbacks=$draws
    rgbaReferenceReadbacks=2*($reports | Measure-Object shards -Sum).Sum
    pixelsCompared=$draws*170*102
    executableSHA256=(Get-FileHash -LiteralPath "$out/bin/BlackEngine-Editor.exe").Hash
    projections=$reports
}
$summary | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/summary.json"
"PASS 118098 cases, 1180980 ID readbacks, 2048 complete RGBA masks in $($summary.elapsedSeconds) s. $out/summary.json"
