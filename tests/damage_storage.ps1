#requires -Version 7.5
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$Wang) { $Wang="$PSScriptRoot/../../wang/target/release/wang.exe" }
$Wang=(Get-Item -LiteralPath $Wang).FullName
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
$out=[IO.Directory]::CreateDirectory("$root/build/damage-storage-$([guid]::NewGuid().ToString('N'))").FullName
"Evidence: $out"
$base='{"format":"blackengine.damage-prefab/1","node":1,"script":"BMFontComp233","enabled":true,"digits":[32,33,34,35,36,37,38,39,40,41],"color":"FFD45C","duration":45,"size":5}'
$animated=$base.Replace('}',',"tween":"punch","power":100}')
$marker='// BlackEngine:damage-tween/1'
$meta='{"format":"blackengine.project/1","scene":"assets/main.scene"}'
$scene='{"format":"be.scene/1","nodes":[{"id":1}]}'
Push-Location -LiteralPath $root
try {
    & $Wang build-bin tests/damage_storage.wang --backend native --no-plugins -o "$out/bin"
    if ($LASTEXITCODE) { throw 'Damage storage native probe build failed' }
} finally { Pop-Location }

function New-Game($Label,[switch]$NoAssets) {
    $project=[IO.Directory]::CreateDirectory("$out/$backend/测试 Project $Label").FullName
    [IO.File]::WriteAllText("$project/blackengine.project.json",$meta)
    if (!$NoAssets) {
        $null=[IO.Directory]::CreateDirectory("$project/assets")
        [IO.File]::WriteAllText("$project/assets/main.scene",$scene)
    }
    $project
}
function Read-Hex($Path) {
    [Convert]::ToHexString([IO.File]::ReadAllBytes($Path))
}
function Check-Bytes($Path,$Expected) {
    if ((Read-Hex $Path) -cne [Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes($Expected))) {
        throw "Unexpected bytes in $Path"
    }
}
function Probe($Game,$Mode,$Conflict='') {
    $si=[Diagnostics.ProcessStartInfo]::new()
    $si.WorkingDirectory=$root
    $si.UseShellExecute=$false
    $si.CreateNoWindow=$true
    if ($backend -eq 'native') { $si.FileName="$out/bin/BlackEngine-Editor.exe" }
    else {
        $si.FileName=$Wang
        foreach ($arg in 'run','tests/damage_storage.wang','--') { $si.ArgumentList.Add($arg) }
    }
    foreach ($arg in $Game,$Mode) { $si.ArgumentList.Add($arg) }
    $child=[Diagnostics.Process]::Start($si)
    $path="$Game/assets/damage.prefab"
    try {
        if ($Mode -eq 'wait') {
            $watch=[Diagnostics.Stopwatch]::StartNew()
            while (![IO.Directory]::Exists("$Game/ready")) {
                if ($child.HasExited -or $watch.ElapsedMilliseconds -gt 8000) { throw "No read barrier in $Game" }
                Start-Sleep -Milliseconds 10
            }
            switch ($Conflict) {
                'delete' { Rename-Item -LiteralPath $path -NewName 'removed.prefab' }
                'link' { New-Item -ItemType HardLink -Path "$Game/alias" -Target $path | Out-Null }
                'whitespace' { [IO.File]::AppendAllText($path,' ') }
                'scene' { [IO.File]::WriteAllText("$Game/blackengine.project.json",$meta.Replace('main.scene','other.scene')) }
                default { throw "Unknown conflict $Conflict" }
            }
            if ($Conflict -ne 'delete') { $expected=Read-Hex $path }
            [IO.File]::WriteAllText("$Game/continue.txt",'release')
        }
        if (!$child.WaitForExit(15000)) { throw "Hung $backend/$Mode in $Game" }
        if ($child.ExitCode) { throw "Failed $backend/$Mode in $Game ($($child.ExitCode))" }
        if ($Mode -eq 'incompatible') { Check-Bytes $path $animated }
        if ($Mode -eq 'wait') {
            if ($Conflict -eq 'delete') {
                if ([IO.File]::Exists($path)) { throw "Recreated removed prefab in $Game" }
                Check-Bytes "$Game/assets/removed.prefab" $base
            } elseif ((Read-Hex $path) -cne $expected) { throw "Overwrote conflicting $path" }
        }
        if ([IO.Directory]::GetFiles("$Game/assets",'*.tmp').Length) { throw "Abandoned temp files in $Game" }
        Check-Bytes "$Game/assets/main.scene" $scene
        $script:checks++
    } finally {
        if (!$child.HasExited) { $child.Kill() }
        $child.Dispose()
    }
}
foreach ($backend in 'interpreter','native') {
    $checks=0
    $game=New-Game 'round trip'
    $path="$game/assets/damage.prefab"
    Probe $game invalid
    if ([IO.File]::Exists($path)) { throw 'Created missing prefab' }
    foreach ($bad in '',$base.PadRight(4001),($base+[char]0),$base.Replace('41]','256]'),$base.Replace('BMFontComp233','../evil')) {
        [IO.File]::WriteAllText($path,$bad)
        Probe $game invalid
        Check-Bytes $path $bad
    }
    [IO.File]::WriteAllText($path,$base.PadRight(4000))
    Probe $game clean
    Check-Bytes $path $base.PadRight(4000)
    $lock=[IO.File]::Open($path,'Open','Read','Read')
    try { Probe $game blocked } finally { $lock.Dispose() }
    Check-Bytes $path $base.PadRight(4000)
    Probe $game save
    Check-Bytes $path $base.Replace('41]','255]')
    $motionGame=New-Game 'motion'
    $src=[IO.Directory]::CreateDirectory("$motionGame/src").FullName
    $prefab="$motionGame/assets/damage.prefab"
    $component="$src/BMFontComp233.wang"
    $motion="$src/damage_motion.wang"
    [IO.File]::WriteAllText($prefab,$animated)
    [IO.File]::WriteAllText($component,$marker)
    Probe $motionGame incompatible   # Missing sampler.
    [IO.File]::WriteAllText($motion,'// sampler')
    Probe $motionGame clean          # Marker at EOF.
    foreach ($bad in '// old component', "prefix $marker", "$marker extra", "$marker.1", $marker.ToLowerInvariant(), ("$marker`n"+[char]0), "$marker`n".PadRight(2097153)) {
        [IO.File]::WriteAllText($component,$bad)
        Probe $motionGame incompatible
    }
    [IO.File]::WriteAllBytes($component,([Text.Encoding]::UTF8.GetBytes("$marker`n")+[byte]255))
    Probe $motionGame incompatible
    # A whole marker can straddle two UTF-8 snapshot chunks.
    $body='// 组件'.PadRight(3980)+"`r`n$marker`r`n// no code execution"
    [IO.File]::WriteAllText($component,$body)
    [IO.File]::WriteAllText("$src/OldFont.wang",'// no opt-in')
    foreach ($file in $component,$motion) {
        $alias="$motionGame/alias"
        New-Item -ItemType HardLink -Path $alias -Target $file | Out-Null
        try { Probe $motionGame incompatible } finally { Remove-Item -LiteralPath $alias }
    }
    Probe $motionGame motion
    Check-Bytes $prefab $animated.Replace('punch','arc').Replace('100','125')
    Check-Bytes $component $body
    Check-Bytes $motion '// sampler'
    # Split a UTF-8 character across the first 4000-byte read boundary.
    $unicode='{"name":"'.PadRight(3999)+'测例",'+$meta.Substring(1)
    [IO.File]::WriteAllText("$game/blackengine.project.json",$unicode)
    Probe $game clean
    [IO.File]::WriteAllText("$game/blackengine.project.json",$meta+[char]0)
    Probe $game invalid
    [IO.File]::WriteAllText("$game/blackengine.project.json",$meta)
    $wrong=New-Game 'case'
    [IO.File]::WriteAllText("$wrong/assets/Damage.prefab",$base)
    Probe $wrong invalid
    Check-Bytes "$wrong/assets/Damage.prefab" $base
    $junction=New-Game 'junction' -NoAssets
    New-Item -ItemType Junction -Path "$junction/assets" -Target "$game/assets" | Out-Null
    Probe $junction invalid
    $hard=New-Game 'hardlink'
    New-Item -ItemType HardLink -Path "$hard/assets/damage.prefab" -Target $path | Out-Null
    Probe $hard invalid
    Check-Bytes $path $base.Replace('41]','255]')
    foreach ($kind in 'delete','link','whitespace','scene') {
        $game=New-Game $kind
        [IO.File]::WriteAllText("$game/assets/damage.prefab",$base)
        Probe $game wait $kind
    }
    "PASS $backend probes=$checks" | Tee-Object "$out/$backend.log"
}
