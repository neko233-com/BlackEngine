#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE,[switch]$RunCases)
$ErrorActionPreference='Stop'
if(!$RunCases){
    . "$PSScriptRoot/../tools/resolve-compiler.ps1"
    $Wang=Resolve-EditorCompiler $Wang
    $run=New-BeRunCache
    Push-Location -LiteralPath "$PSScriptRoot/.."
    try {
        $out=$run.FullName
        Invoke-BeBuildBin -Wang $Wang -Entry 'tests/LayoutStorage.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
        Copy-Item -LiteralPath $PSCommandPath -Destination "$out/layout_storage.ps1"
        $pwsh=Join-Path $PSHOME $(if($IsWindows){'pwsh.exe'}else{'pwsh'})
        Invoke-BeProcess $pwsh @('-NoProfile','-NonInteractive','-File',"$out/layout_storage.ps1",'-RunCases') 180
    } finally {Pop-Location;Close-BeRunCache $run}
    return
}
# The whole race must share a bounded job. Child probes use separate profiles
# and their own ten-second deadline inside this invocation.
$out=$PSScriptRoot
if((Split-Path -Leaf $out) -cnotmatch '^run-[a-f0-9]{32}$' -or ![IO.File]::Exists("$out/.be-owner")){
    throw 'Layout cases require an isolated BlackEngine run directory'
}
$project=[IO.Directory]::CreateDirectory("$out/甲/测试 Project").FullName
$second=[IO.Directory]::CreateDirectory("$out/乙/测试 Project").FullName
$local=[IO.Directory]::CreateDirectory("$out/本机 存储").FullName
$profileB=[IO.Directory]::CreateDirectory("$out/另一位用户").FullName
$cache="$local/BlackEngine/Editor/layouts"
$digest=[Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($project.ToLowerInvariant()))
$file="$cache/$([Convert]::ToHexStringLower($digest)).bel"
$first="BEL1`n100:100:0:0:0`n0`n0`n0"
$other="BEL1`n200:200:0:0:0`n0`n0`n0"
$split="BEL2`n1440:900:0:0:0:1`n100:100:0:0:0:0`n0`n0"
$exe=Join-Path "$out/bin" $(if($IsWindows){'BlackEngine-Editor.exe'}else{'BlackEngine-Editor'})
function Start-Probe($Mode,$Body,$Game,$Folder,$Snapshot='') {
    $si=[Diagnostics.ProcessStartInfo]::new($exe)
    $si.Environment['LOCALAPPDATA']=$Folder
    $si.UseShellExecute=$false
    $si.KillOnParentExit=$true
    $si.CreateNoWindow=$true
    foreach ($arg in $Game,$Mode,$Body) { $si.ArgumentList.Add($arg) }
    if ($Mode -eq 'replace') { $si.ArgumentList.Add($Snapshot) }
    [Diagnostics.Process]::Start($si)
}
function Wait-Probe($Child,$Expected) {
    try {
        if (!$Child.WaitForExit(10000)) { $Child.Kill(); throw 'Hung layout storage probe' }
        if ($Child.ExitCode -ne $Expected) { throw "Unexpected status $($Child.ExitCode), expected $Expected" }
    } finally { $Child.Dispose() }
}
function Probe($Mode,$Body,$Expected=0,$Game=$project,$Folder=$local) {
    Wait-Probe (Start-Probe $Mode $Body $Game $Folder) $Expected
}
function Replace-Probe($Before,$After,$Expected=0) {
    Wait-Probe (Start-Probe replace $After $project $local $Before) $Expected
}
function Check-File($Expected) {
    if ([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($file)) -cne $Expected) { throw 'Incorrect layout bytes' }
    if ([IO.Directory]::GetFiles($cache,'*.tmp').Count) { throw 'Abandoned layout candidate' }
}

$limit="BEL1`n"+'1'*507
$limit6="BEL6`n"+'1'*635
$invalid=@('','BEL','BEV1','BEL2','BEL10',"BEL1`r`n1:1","BEL1`n1:a","BEL1`n一:1",($limit+'1'),
    "BEL5`nX","BEL5`nY",("BEL5`n"+'1'*508),"BEL6`n","BEL6`nx","BEL6`nZ","BEL6`n_",
    "BEL6`ng","BEL7`nX",($limit6+'1'),"BEL7`n","BEL7`n_","BEL7`nA-9",
    "BEL8`n1",("BEL7`n"+'1'*1020))
Probe load ''
foreach ($bad in $invalid) { Probe save $bad 3 }
if (Test-Path -LiteralPath "$local/BlackEngine") { throw 'Read or invalid save created a preference directory' }
Replace-Probe $other $first 5
Replace-Probe '' $first
Replace-Probe '' $other 5
Replace-Probe $other $other 5
Check-File $first
Replace-Probe $first $split
Check-File $split
Probe load $split
Replace-Probe $first $other 5
Check-File $split
$tree='5X8650000X2750000X3450000Y0150000'
$row="65535:65535:22222:22222:33333:1:9000:0:$tree"
$trees="BEL6"+("`n$row"*4)+"`n1"
foreach($title in '场景布局保存窗口比例之一','场景布局保存窗口比例之二','场景布局保存窗口比例之三'){
    $trees+=':1'+[Convert]::ToHexStringLower([Text.Encoding]::UTF8.GetBytes($title))
}
if($trees.Length -ne 520){throw 'Expected a BEL6 fixture beyond the legacy limit'}
Replace-Probe $split $trees
Probe load $trees
Check-File $trees
Replace-Probe $split $first 5
Check-File $trees
Probe groups $trees
$groups=[IO.File]::ReadAllText($file)
if ($groups.Length -le 640 -or $groups.Length -gt 1024 -or !$groups.StartsWith("BEL7`n")) {
    throw 'Expected a canonical BEL7 fixture larger than the BEL6 budget'
}
$groupRows=$groups.Split("`n")
if ($groupRows.Count -ne 6) { throw 'Unexpected BEL7 row count' }
foreach ($line in $groupRows[1..4]) {
    if ($line -cnotmatch '\A65535:65535:22222:22222:33333:1:9000:0:[a-zA-Z0-9-]{34,151}\z') {
        throw 'Unexpected BEL7 group token'
    }
}
Probe load $groups
Check-File $groups
Replace-Probe $trees $first 5
$plain7=$trees.Replace('BEL6','BEL7')
$broken7=$groups.Replace($groupRows[4],$groupRows[4]+'_')
$wide7=$groups.Replace($groupRows[1],"65535:65535:22222:22222:33333:1:9000:0:"+('a'*152))
$badRow=$groups.Replace('65535:65535','65535:6553A')
$badTitle=$groups.Replace("`n1:1","`n1:1-")
foreach ($bad in $plain7,$broken7,$wide7,$badRow,$badTitle) {
    Probe save $bad 3
    Replace-Probe $groups $bad 5
    Check-File $groups
}
Replace-Probe $groups $limit6
Probe load $limit6
Replace-Probe $limit6 $first
Check-File $first
Probe load $first -Game $project.Replace('\','/').ToUpperInvariant()
Probe load $first -Game "$project\"
Probe load '' -Game $second
Probe load '' -Folder $profileB
Probe save $other -Game $second
Probe save $limit -Folder $profileB
Probe load $other -Game $second
Probe load $limit -Folder $profileB
Probe load $first
if ([IO.Directory]::GetFiles($cache,'*.bel').Count -ne 2) { throw 'Incorrect layout preference scope' }
Probe save $limit
Probe load $limit
foreach ($bad in $invalid) { Probe save $bad 3 }
Check-File $limit
foreach ($bad in ($invalid + @("BEL1`n1:2`0",$badRow,$plain7,$badTitle))) {
    [IO.File]::WriteAllText($file,$bad)
    Probe load ''
    Replace-Probe $limit $first 5
    Replace-Probe '' $first
    Check-File $first
}
if($IsWindows){
    # Allow rename but not reads. A failed snapshot is not a missing layout,
    # even if the bytes would have been invalid had they been readable.
    foreach ($prior in $first,'',($limit+'1')) {
        [IO.File]::WriteAllText($file,$prior)
        $unreadable=[IO.File]::Open($file,'Open','Write','Delete')
        try { Replace-Probe '' $other 5 }
        finally { $unreadable.Dispose() }
        Check-File $prior
    }
    Replace-Probe '' $first
    Check-File $first

    # Deny delete/rename while a reader holds the original. A retry after closing must succeed.
    $busy=[IO.File]::Open($file,'Open','Read','Read')
    try {
        Probe save $other 3
        Replace-Probe $first $other 5
        Replace-Probe $first $first
    }
    finally { $busy.Dispose() }
}
Check-File $first
$watch=[IO.FileSystemWatcher]::new($cache)
$eventKey='layout-swap-'+[guid]::NewGuid().ToString('N')
try {
    Register-ObjectEvent -InputObject $watch -EventName Renamed -SourceIdentifier $eventKey
    $watch.EnableRaisingEvents=$true
    Probe save $other
    $swap=(Wait-Event -SourceIdentifier $eventKey -Timeout 3).SourceEventArgs
    if ($swap.Name -cne [IO.Path]::GetFileName($file) -or ($IsWindows -and $swap.OldName -cnotmatch '\A[a-f0-9]{32}\.tmp\z')) {
        throw 'Did not observe same-directory atomic replacement'
    }
} finally {
    $watch.Dispose()
    Unregister-Event -SourceIdentifier $eventKey
    Remove-Event -SourceIdentifier $eventKey -ErrorAction SilentlyContinue
}
Check-File $other
$link="$out/linked.bel"
$null=New-Item -ItemType HardLink -Path $link -Target $file
try { Probe save $first 3; Probe load ''; Replace-Probe '' $first 5 }
finally { Remove-Item -LiteralPath $link }
$nested=[IO.Directory]::CreateDirectory("$project/cache").FullName
Probe save $first 3 -Folder $nested
Probe save $first 3 -Folder $project
$redirect=[IO.Directory]::CreateDirectory("$out/redirect/BlackEngine/Editor").FullName
if($IsWindows){$null=New-Item -ItemType Junction -Path "$redirect/layouts" -Target $cache}
else{$null=New-Item -ItemType SymbolicLink -Path "$redirect/layouts" -Target $cache}
try {
    Probe save $first 3 -Folder "$out/redirect"
    Probe load '' -Folder "$out/redirect"
} finally { Remove-Item -LiteralPath "$redirect/layouts" }
Check-File $other
if (@(Get-ChildItem -LiteralPath $project -Recurse -Force).Count -ne 1) { throw 'Touched project' }
$children=@(1..12 | ForEach-Object { Start-Probe save "BEL1`n$($_):2" $project $local })
foreach ($p in $children) { Wait-Probe $p 0 }
$last=[IO.File]::ReadAllText($file)
if ($last -cnotmatch '\ABEL1\n([1-9]|1[0-2]):2\z') { throw 'Partial concurrent save' }
Probe load $last
Check-File $last

# Start twelve editors from a common disk snapshot. Queue them on the same
# named mutex (Windows) or advisory flock (POSIX), then verify exactly one
# return code and that winner's bytes.
$key=[IO.Path]::GetFullPath($file).ToLowerInvariant()
$hash=[Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($key))
$gate=$null
if($IsWindows){
    $gate=[Threading.Mutex]::new($true,"Local\BlackEngineEdit$([Convert]::ToHexStringLower($hash))")
}
try {
    $race=@(1..12 | ForEach-Object {
        $payload="BEL1`n100:100:$($_):0:0`n0`n0`n0"
        $child=Start-Probe replace $payload $project $local $last
        @{p=$child;body=$payload}
    })
} finally {
    if($gate){$gate.ReleaseMutex();$gate.Dispose()}
}
$winners=@(foreach ($r in $race) {
    $p=$r.p
    try {
        if (!$p.WaitForExit(10000)) { $p.Kill(); throw 'Hung compare-and-swap probe' }
        if ($p.ExitCode -eq 0) { $r.body }
        elseif ($p.ExitCode -ne 5) { throw "Unexpected race exit $($p.ExitCode)" }
    } finally { $p.Dispose() }
})
if ($winners.Count -ne 1) { throw "$($winners.Count) editors won a single snapshot" }
Replace-Probe $last $first 5
Probe load $winners[0]
Check-File $winners[0]
"PASS Layout storage: user/project isolation, 512 B legacy / 640 B BEL6 / 1024 B canonical BEL7, read failure vs corrupt, junction/hardlink and project guards, atomic replacement, 12 writers, 1 of 12 conditional saves."
