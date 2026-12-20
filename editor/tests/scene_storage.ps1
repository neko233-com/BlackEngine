#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/scene-storage-$([guid]::NewGuid().ToString('N'))").FullName
$project=[IO.Directory]::CreateDirectory("$out/测试 Project").FullName
$second=[IO.Directory]::CreateDirectory("$out/其他 Project").FullName
$local=[IO.Directory]::CreateDirectory("$out/本机 存储").FullName
$cache="$local/BlackEngine/Editor/visibility"
$scene='assets/main.scene'
$legacy='assets/game.scene.json'
$mark="BEV1`n0:2`n1:1"
$digest=[Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($project.ToLowerInvariant()+"`n"+$scene))
$file="$cache/$([Convert]::ToHexStringLower($digest)).bev"
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/SceneStorage.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
} finally { Pop-Location }

function Start-Probe($Mode,$Body,$Path,$Game,$Folder) {
    $si=[Diagnostics.ProcessStartInfo]::new("$out/bin/BlackEngine-Editor.exe")
    $si.Environment['LOCALAPPDATA']=$Folder
    $si.UseShellExecute=$false
    $si.CreateNoWindow=$true
    foreach ($arg in $Game,$Path,$Mode,$Body) { $si.ArgumentList.Add($arg) }
    [Diagnostics.Process]::Start($si)
}
function Wait-Probe($Child,$Expected) {
    try {
        if (!$Child.WaitForExit(10000)) { $Child.Kill(); throw 'Hung storage probe' }
        if ($Child.ExitCode -ne $Expected) { throw "Unexpected status $($Child.ExitCode), expected $Expected" }
    } finally { $Child.Dispose() }
}
function Probe($Mode,$Body,$Expected=0,$Path=$scene,$Game=$project,$Folder=$local) {
    Wait-Probe (Start-Probe $Mode $Body $Path $Game $Folder) $Expected
}
function Check-File($Expected) {
    $bytes=[IO.File]::ReadAllBytes($file)
    if ([Text.Encoding]::ASCII.GetString($bytes) -cne $Expected) { throw 'Incorrect disk bytes' }
    if ([IO.Directory]::GetFiles($cache,'*.tmp').Count) { throw 'Abandoned storage candidate' }
}
Probe load ''
Probe save $mark 3 -Path '../assets/main.scene'
Probe save $mark 3 -Path 'assets/main.scene:stream'
if (Test-Path -LiteralPath "$local/BlackEngine") { throw 'Read or invalid scene created cache' }
Probe save $mark
Check-File $mark
Probe load $mark -Game $project.Replace('\','/')
Probe load '' -Game $second
Probe load '' -Path $legacy
Probe save 'BEV1' -Game $second
Probe save "BEV1`n7:1" -Path $legacy
Probe load 'BEV1' -Game $second
Probe load "BEV1`n7:1" -Path $legacy
Probe load $mark
if ([IO.Directory]::GetFiles($cache,'*.bev').Count -ne 3) { throw 'Incorrect preference scope' }
Probe save maximum
Probe load maximum
Check-File ("BEV1`n"+'1'*99995)
foreach ($invalid in '', 'BEV', 'BEV2', 'BEV10', "BEV1`r`n1:1", "BEV1`n1:a", "BEV1`n一:1", 'oversize') {
    Probe save $invalid 3
}
Check-File ("BEV1`n"+'1'*99995)
foreach ($bad in 'BEV', 'BEV2', "BEV1`n1:2`0", "BEV1`n一:1", ("BEV1`n"+'1'*99996)) {
    [IO.File]::WriteAllText($file,$bad)
    Probe load ''
}
Probe save $mark
Check-File $mark

# A sharing violation must leave all existing bytes and no .tmp behind.
$busy=[IO.File]::Open($file,'Open','Read','Read')
try { Probe save 'BEV1' 3 }
finally { $busy.Dispose() }
Check-File $mark
$watch=[IO.FileSystemWatcher]::new($cache)
$eventKey='scene-swap-'+[guid]::NewGuid().ToString('N')
try {
    Register-ObjectEvent -InputObject $watch -EventName Renamed -SourceIdentifier $eventKey
    $watch.EnableRaisingEvents=$true
    Probe save 'BEV1'
    $swap=(Wait-Event -SourceIdentifier $eventKey -Timeout 3).SourceEventArgs
    if ($swap.Name -cne [IO.Path]::GetFileName($file) -or $swap.OldName -cnotmatch '\A[a-f0-9]{32}\.tmp\z') {
        throw 'Did not observe a same-directory .tmp to .bev atomic rename'
    }
} finally {
    $watch.Dispose()
    Unregister-Event -SourceIdentifier $eventKey
    Remove-Event -SourceIdentifier $eventKey -ErrorAction SilentlyContinue
}
Check-File 'BEV1'
$link="$out/linked.bev"
$null=New-Item -ItemType HardLink -Path $link -Target $file
try { Probe save $mark 3; Probe load '' }
finally { Remove-Item -LiteralPath $link }
Check-File 'BEV1'
$nested=[IO.Directory]::CreateDirectory("$project/cache").FullName
Probe save $mark 3 -Folder $nested
Probe save $mark 3 -Folder $project
$redirect=[IO.Directory]::CreateDirectory("$out/redirect/BlackEngine/Editor").FullName
$null=New-Item -ItemType Junction -Path "$redirect/visibility" -Target $cache
try {
    Probe save $mark 3 -Folder "$out/redirect"
    Probe load '' -Folder "$out/redirect"
} finally { Remove-Item -LiteralPath "$redirect/visibility" }
Check-File 'BEV1'
if (@(Get-ChildItem -LiteralPath $project -Recurse -Force).Count -ne 1) { throw 'Touched project' }
$children=@(1..12 | ForEach-Object { Start-Probe save "BEV1`n$($_):2" $scene $project $local })
foreach ($p in $children) { Wait-Probe $p 0 }
$last=[IO.File]::ReadAllText($file)
if ($last -cnotmatch '\ABEV1\n([1-9]|1[0-2]):2\z') { throw 'Partial concurrent save' }
Probe load $last
Check-File $last
"PASS Scene visibility: 3 cache keys, exact 100000 B, invalid/corrupt data, project/junction/hardlink guards, atomic replacement and 12 concurrent writers. $out"
