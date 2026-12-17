#requires -Version 7.5
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../../BlackEngine")
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$Wang) { $Wang="$PSScriptRoot/../../wang/target/release/wang.exe" }
$Wang=(Get-Item -LiteralPath $Wang).FullName
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
$out=[IO.Directory]::CreateDirectory("$root/build/pad-storage-$([guid]::NewGuid().ToString('N'))").FullName
"Evidence: $out"
$loader=(Get-Item -LiteralPath "$Engine/tools/gamepad-map.ps1").FullName
$base='{"format":"be.gamepad/1"}'
$written='{"format":"be.gamepad/1","south":0,"east":64,"rt":18}'
$name='gamepad.settings.json'
Push-Location -LiteralPath $root
try {
    & $Wang build-bin tests/pad_storage.wang --backend native --no-plugins -o "$out/bin"
    if ($LASTEXITCODE) { throw 'Native gamepad storage probe build failed' }
} finally { Pop-Location }

function New-Game($Label) {
    [IO.Directory]::CreateDirectory("$out/$backend/测试 Project $Label").FullName
}
function Start-Probe($Game,$Mode) {
    $si=[Diagnostics.ProcessStartInfo]::new()
    $si.WorkingDirectory=$root
    $si.UseShellExecute=$false
    $si.CreateNoWindow=$true
    $si.RedirectStandardOutput=$true
    if ($backend -eq 'native') { $si.FileName="$out/bin/BlackEngine-Editor.exe" }
    else {
        $si.FileName=$Wang
        foreach ($arg in 'run','tests/pad_storage.wang','--') { $si.ArgumentList.Add($arg) }
    }
    foreach ($arg in $Game,$Mode) { $si.ArgumentList.Add($arg) }
    [Diagnostics.Process]::Start($si)
}
function Wait-Probe($Child,$Game,$Mode) {
    try {
        if (!$Child.WaitForExit(15000)) { $Child.Kill();throw "Hung $backend/$Mode in $Game" }
        $line=$Child.StandardOutput.ReadToEnd().Trim()
        if ($Child.ExitCode) { throw "Failed $backend/$Mode in $Game ($($Child.ExitCode)): $line" }
        if ([IO.Directory]::GetFiles($Game,'*.tmp').Length) { throw "Abandoned settings candidate in $Game" }
        $script:checks++
        if ($Mode -eq 'view') { $line }
    } finally { $Child.Dispose() }
}
function Probe($Game,$Mode) { Wait-Probe (Start-Probe $Game $Mode) $Game $Mode }
function Check-Bytes($File,[byte[]]$Expected) {
    if ([Convert]::ToHexString([IO.File]::ReadAllBytes($File)) -cne [Convert]::ToHexString($Expected)) {
        throw "Unexpected settings bytes at $File"
    }
}
function Check-Compatibility($Game,$Body) {
    if ((Probe $Game view) -cne $Body) { throw "Incorrect decoded values in $Game" }
    $v=& $loader -Project $Game
    $expected=& $loader -Map $null
    $fields=$Body | ConvertFrom-Json -AsHashtable
    $keys='left right up down south east west north lb rb lt rt ls rs aimLeft aimRight aimUp aimDown'.Split(' ')
    foreach ($i in 0..17) {
        if ($fields.Contains($keys[$i])) { $expected[$i]=$fields[$keys[$i]] }
    }
    if (($expected -join ',') -cne ($v -join ',')) { throw "Engine/Editor gamepad mismatch in $Game" }
}
function Conflict($Kind) {
    $game=New-Game "冲突 $Kind"
    $file=Join-Path $game $name
    if ($Kind -ne 'create') { [IO.File]::WriteAllText($file,$base) }
    $child=Start-Probe $game wait
    try {
        $watch=[Diagnostics.Stopwatch]::StartNew()
        while (![IO.Directory]::Exists("$game/ready")) {
            if ($child.HasExited -or $watch.ElapsedMilliseconds -gt 5000) { throw "No read barrier in $game" }
            Start-Sleep -Milliseconds 10
        }
        switch ($Kind) {
            'create' { [IO.File]::WriteAllText($file,$base) }
            'delete' { Rename-Item -LiteralPath $file -NewName 'removed.json' }
            'bom' { [IO.File]::WriteAllText($file,$base,[Text.UTF8Encoding]::new($true)) }
            'whitespace' { [IO.File]::AppendAllText($file,' ') }
            'content' { [IO.File]::WriteAllText($file,'{"format":"be.gamepad/1","east":0}') }
            'link' { New-Item -ItemType HardLink -Path "$game/second.json" -Target $file | Out-Null }
        }
        if ($Kind -ne 'delete') { $expected=[IO.File]::ReadAllBytes($file) }
    } finally { [IO.File]::WriteAllText("$game/continue.txt",'release') }
    Wait-Probe $child $game wait
    if ($Kind -eq 'delete') {
        if ([IO.File]::Exists($file)) { throw 'Deleted settings were recreated' }
    } else { Check-Bytes $file $expected }
}
foreach ($backend in 'interpreter','native') {
    $checks=0
    $game=New-Game '未保存'
    $file=Join-Path $game $name
    Probe $game missing
    if ([IO.Directory]::GetFileSystemEntries($game).Length) { throw 'Read created files' }
    Probe $game write
    Check-Bytes $file ([Text.Encoding]::ASCII.GetBytes($written))
    Check-Compatibility $game $written
    Probe ($game.Replace('\','/')+'/') write
    Check-Bytes $file ([Text.Encoding]::ASCII.GetBytes($written))
    Probe $game keyboard
    $keyboard="$game/keyboard.settings.json"
    Check-Bytes $keyboard ([Text.Encoding]::ASCII.GetBytes('{"format":"be.keyboard/1","KeyA":0,"KeyJ":1,"KeyK":18}'))
    Check-Bytes $file ([Text.Encoding]::ASCII.GetBytes($written))
    $keyBase='{"format":"be.keyboard/1"}'
    foreach ($bad in '{"format":"be.keyboard/1","KeyR":1}',$base,($keyBase.PadRight(4097))) {
        $bytes=[Text.Encoding]::ASCII.GetBytes($bad)
        [IO.File]::WriteAllBytes($keyboard,$bytes)
        Probe $game keyboard-invalid
        Check-Bytes $keyboard $bytes
    }
    $linked=New-Game '键盘硬链接'
    [IO.File]::WriteAllText($keyboard,$keyBase)
    New-Item -ItemType HardLink -Path "$linked/keyboard.settings.json" -Target $keyboard | Out-Null
    Probe $linked keyboard-invalid
    [IO.File]::WriteAllText($file,'{"\u0066ormat":"be.gamepad\/1","aim\u0055p":127,"left":0}',[Text.UTF8Encoding]::new($true))
    Check-Compatibility $game '{"format":"be.gamepad/1","left":0,"aimUp":127}'
    [IO.File]::WriteAllText($file,$base.PadRight(4093),[Text.UTF8Encoding]::new($true))
    Check-Compatibility $game $base
    $lock=[IO.File]::Open($file,'Open','Read','Read')
    try { Probe $game blocked } finally { $lock.Dispose() }
    Check-Compatibility $game $base
    $invalid=New-Game '格式'
    $badPath=Join-Path $invalid $name
    foreach ($bad in '',($base.PadRight(4097)),($base+[char]0),'{"format":"be.gamepad/1","east":-0}',
        '{"format":"be.gamepad/1","east":1,"\u0065ast":2}','{"format":"be.gamepad/1","east":128}',
        '{"format":"be.gamepad/1","East":64}','{"format":"be.gamepad/1","reset":0}') {
        $bytes=[Text.Encoding]::UTF8.GetBytes($bad)
        [IO.File]::WriteAllBytes($badPath,$bytes)
        Probe $invalid invalid
        Check-Bytes $badPath $bytes
    }
    foreach ($bytes in ([byte[]](0xff,0xfe,0x7b,0)),([byte[]](0xef,0xbb,0xbf,0xc0,0xaf))) {
        [IO.File]::WriteAllBytes($badPath,$bytes)
        Probe $invalid invalid
        Check-Bytes $badPath $bytes
    }
    $wrong=New-Game '大小写'
    [IO.File]::WriteAllText("$wrong/Gamepad.settings.json",$base)
    Probe $wrong invalid
    $folder=New-Game '目录'
    $null=[IO.Directory]::CreateDirectory("$folder/$name")
    Probe $folder invalid
    $hard=New-Game '硬链接'
    New-Item -ItemType HardLink -Path "$hard/$name" -Target $file | Out-Null
    Probe $hard invalid
    $parent=New-Game '转接点'
    New-Item -ItemType Junction -Path "$parent/sub" -Target $wrong | Out-Null
    Probe "$parent/sub" invalid
    $soft=New-Game '软链接'
    $symlink=$true
    try { New-Item -ItemType SymbolicLink -Path "$soft/$name" -Target "$wrong/Gamepad.settings.json" | Out-Null }
    catch { $symlink=$false;Write-Warning "Symlink creation unsupported: $($_.Exception.Message)" }
    if ($symlink) { Probe $soft invalid }
    foreach ($kind in 'create','delete','bom','whitespace','content','link') { Conflict $kind }
    "PASS $backend probes=$checks symlink=$symlink" | Tee-Object "$out/$backend.log"
}
