#requires -Version 7.5
# Exercise the installed binary in an isolated LOCALAPPDATA. No global input.
param([string]$Player = "$env:LOCALAPPDATA/BlackEngine Player/BlackEnginePlayer.exe",[switch]$Layers,[switch]$Behavior,[switch]$Models)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if (!$IsWindows) { throw 'This same-process WGL probe requires Windows' }
if ($Models) { $Behavior = $true }
if ($Layers -and $Behavior) { throw 'Select only one scenario' }
Add-Type -AssemblyName System.Drawing
$id = [guid]::NewGuid()
$root = Split-Path $PSScriptRoot
$profile = "$root/build/graph-preview/$($id.ToString('N'))"
$sources = [IO.Directory]::CreateDirectory("$root/build/graph-edits/$($id.ToString('N'))").FullName
Copy-Item "$root/assets/player.*.json" -Destination $sources
$graph = "$sources/player.graph.json"
if ($Layers -or $Behavior) {
    Copy-Item "$root/assets/layers.*.json","$root/assets/*.layers.json","$root/assets/stone.texture.json","$root/assets/jade.texture.json" -Destination $sources
    $graph = "$sources/layers.graph.json"
    if ($Models) {
        Copy-Item "$root/assets/models*.json" -Destination $sources
        Copy-Item -LiteralPath "$root/assets/models" -Destination $sources -Recurse
        $graph = "$sources/models.graph.json"
    } elseif ($Behavior) {
        Copy-Item "$root/assets/behavior*.json" -Destination $sources
        $graph = "$sources/behavior.graph.json"
    }
}
$active = "$profile/BlackEngine/Player/active.bepack"
$listener = $proc = $null
$log = [Collections.Generic.List[string]]::new()
function Wait-EventText([string]$Pattern) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    do {
        foreach ($entry in @(Receive-Job $listener)) { $log.Add([string]$entry) }
        if ($log -match $Pattern) { return }
        if ($listener.State -in 'Failed','Stopped','Completed') { throw "Watcher exited before $Pattern" }
        Start-Sleep -Milliseconds 65
    } while ($watch.Elapsed.TotalSeconds -lt 30)
    throw "Watcher timeout: $Pattern"
}
function Read-Image([string]$Tag, [byte]$Command=43, [long]$Nanoseconds=0) {
    if ($Tag -ne 'start') {
        $proc.StandardInput.BaseStream.WriteByte($Command)
        if ($Command -eq 84) { $proc.StandardInput.BaseStream.Write([BitConverter]::GetBytes($Nanoseconds),0,8) }
        $proc.StandardInput.BaseStream.Flush()
    }
    $frame = [byte[]]::new(320*180*4)
    $read = $proc.StandardOutput.BaseStream.ReadExactlyAsync($frame,0,$frame.Length,[Threading.CancellationToken]::None)
    if (!$read.AsTask().Wait(15000)) { throw "Frame timeout: $Tag" }
    $bmp = [Drawing.Bitmap]::new(320,180,[Drawing.Imaging.PixelFormat]::Format32bppRgb)
    try {
        $data = $bmp.LockBits([Drawing.Rectangle]::new(0,0,320,180),'WriteOnly',$bmp.PixelFormat)
        try { [Runtime.InteropServices.Marshal]::Copy($frame,0,$data.Scan0,$frame.Length) }
        finally { $bmp.UnlockBits($data) }
        $colors = [Collections.Generic.HashSet[int]]::new()
        for ($y=0;$y -lt 180;$y+=4) {
            for ($x=0;$x -lt 320;$x+=4) { [void]$colors.Add($bmp.GetPixel($x,$y).ToArgb()) }
        }
        if ($colors.Count -lt 5) { throw 'Scene did not render' }
        $bmp.RotateFlip([Drawing.RotateFlipType]::RotateNoneFlipY)
        $bmp.Save("$profile/$Tag.png",[Drawing.Imaging.ImageFormat]::Png)
    } finally { $bmp.Dispose() }
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($frame))
}
try {
    $listener = Start-ThreadJob -ScriptBlock {
        param($Tool,$Source,$Session)
        & $Tool -Graph $Source -Session $Session -MaxCommits 3 -CookCache "$Source.cache" 3>&1
    } -ArgumentList "$PSScriptRoot/live-graph.ps1",$graph,$id
    Wait-EventText '^committed=1 '
    $start = [Diagnostics.ProcessStartInfo]::new((Get-Item -LiteralPath $Player).FullName,'--verify')
    $start.UseShellExecute = $false
    $start.WindowStyle = 'Hidden'
    $start.CreateNoWindow = $true
    $start.WorkingDirectory = $profile
    $start.Environment['LOCALAPPDATA'] = $profile
    $start.RedirectStandardInput = $start.RedirectStandardOutput = $start.RedirectStandardError = $true
    $proc = [Diagnostics.Process]::Start($start)
    $trace = $proc.StandardError.ReadToEndAsync()
    $initial = Read-Image start
    if ($Behavior) {
        $null = Read-Image focus 65
        $spun = Read-Image spun 84 250000000
        $initial = Read-Image primary 83
        if ($initial -ceq $spun -or (Read-Image held 84 500000000) -cne $initial) { throw 'Expected held pose' }
    }
    $pack = (Get-FileHash $active).Hash
    $edit = if ($Models) { "$sources/models.scene.json" } elseif ($Layers) { "$sources/stone.texture.json" } elseif ($Behavior) { "$sources/behavior.scene.json" } else { $graph }
    $good = [IO.File]::ReadAllText($edit)
    # Save a whitespace-only edit and confirm that the signed version does not advance.
    [IO.File]::WriteAllText($edit,$good+' ')
    Wait-EventText '^Unchanged BE4:'
    $broken = if ($Behavior) { $good.Replace('"secondary":30','"secondary":99') } else { '{"format":' }
    if ($Models) {
        $edit = "$sources/models/orbit.glb"
        $good = [IO.File]::ReadAllBytes($edit)
        [IO.File]::WriteAllBytes($edit,$good[0..31])
    } else {
        [IO.File]::WriteAllText($edit,$broken)
    }
    Wait-EventText 'Keeping last preview'
    if ($Layers -and !($log -match '^Keeping last preview: Texture import failed:')) {
        throw 'Expected rejection from the nested texture importer'
    }
    if ((Get-FileHash $active).Hash -cne $pack -or (Read-Image broken) -cne $initial) {
        throw 'Broken edit changed the active pack or GPU image'
    }
    if ($Models) {
        if (!($log -match 'GLB import failed')) { throw 'Expected nested GLB rejection' }
        # Change only mesh bytes; scene, graph, behavior and bindings are untouched.
        [IO.File]::Copy("$sources/models/lunar.glb",$edit,$true)
        $expected = '^BPK2 cooked=arena reused=alternate,cues,warm$'
    } elseif ($Behavior) {
        if (!($log -match 'Missing behavior target 99')) { throw 'Expected a missing behavior target' }
        [IO.File]::WriteAllText($edit,$good.Replace('"lift":350','"lift":950'))
        $expected = '^BPK2 cooked=arena reused=alternate,cues,warm$'
    } elseif ($Layers) {
        # Change only the nested palette, not the graph or the layer descriptor.
        [IO.File]::WriteAllText($edit,$good.Replace('B04128FF','00FFFFFF'))
        $expected = '^BPK2 cooked=warm reused=cool,courtyard,cues$'
    } else {
        # While the graph is invalid stage two independent edits; repair it last.
        $texture = "$sources/player.texture.json"
        $palette = [IO.File]::ReadAllText($texture)
        [IO.File]::WriteAllText($texture,$palette.Replace('293450FF','FF00FFFF'))
        [IO.File]::WriteAllText($graph,$good.Replace('"default": "main"','"default": "night"'))
        $expected = '^BPK2 cooked=tile reused=courtyard,cues$'
    }
    $beforeSwap = $log.Count
    Wait-EventText '^committed=2 '
    $next = Read-Image night
    if ($initial -ceq $next -or !($log.GetRange($beforeSwap,$log.Count-$beforeSwap) -match $expected)) { throw 'Missing incremental visible change' }
    # Higher version, old dependency closure. Restore both without an intermediate generation.
    if (!$Layers -and !$Behavior) {
        [IO.File]::WriteAllText($graph,'{')
        [IO.File]::WriteAllText($texture,$palette)
    }
    if ($Models) { [IO.File]::WriteAllBytes($edit,$good) }
    else { [IO.File]::WriteAllText($edit,$good) }
    Wait-EventText '^committed=3 '
    if ((Read-Image restored) -cne $initial) { throw 'Original content not restored' }
    $proc.StandardInput.Close()
    if (!$proc.WaitForExit(10000) -or $proc.ExitCode -or $trace.Result -notmatch 'BE4 commits=3\b') {
        throw 'Expected exactly three successful generations'
    }
    if ($Behavior) {
        $states = [regex]::Matches($trace.Result,'BE2 machine key=27 id=20 age=30 phase=15 rgb=3462041 lift=(\d+) ')
        $heights = if ($Models) { '350,350,350,350' } else { '350,350,950,350' }
        if ($Models -and $trace.Result -notmatch 'id=20 age=30 phase=15 rgb=3462041 lift=350 triangles=16658') { throw 'Did not render replacement vertices' }
        if (($states | ForEach-Object { $_.Groups[1].Value }) -join ',' -cne $heights) {
            throw "Expected migration, not reset: $($trace.Result)"
        }
    }
    [ordered]@{player=(Get-FileHash $Player).Hash;pid=$proc.Id;initial=$initial;night=$next;trace=$trace.Result.Trim();log=$log} |
        ConvertTo-Json -Depth 4 | Set-Content "$profile/report.json"
    "PASS same PID=$($proc.Id), no-op, broken edit, live swap and restoration (layers=$Layers behavior=$Behavior models=$Models): $profile/report.json"
} finally {
    if ($proc) {
        if (!$proc.HasExited) { $proc.StandardInput.Close(); if (!$proc.WaitForExit(5000)) { $proc.Kill() } }
        $proc.Dispose()
    }
    if ($listener) { Stop-Job $listener; Remove-Job $listener -Force }
    $log | Set-Content "$sources/watcher.log"
}
