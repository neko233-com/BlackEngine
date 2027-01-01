# Non-release dual-texture / 4x readback of the locked project template scene.
# The scene is still a template, not the original game's migrated scene.
#requires -Version 7.5
param([Parameter(Mandatory)][string]$RunDirectory)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/paths.ps1"
$engine=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$parent=(Get-BeStaticPlainPath (Join-Path $engine 'build/static-two-gpu')).FullName
$dir=Get-BeStaticPlainPath $RunDirectory
if($dir.Parent.FullName -ine $parent -or $dir.Name -cnotmatch '^run-[a-f0-9]{32}$'){throw 'Invalid run'}
$null=Get-BeStaticPlainPath "$dir/.owned"; $null=Get-BeStaticPlainPath "$dir/evidence.json"
if((Get-Content -Raw -LiteralPath "$dir/.owned") -cne 'static-two-layer-gpu/1'){throw 'Invalid run marker'}
$e=Get-Content -Raw -LiteralPath "$dir/evidence.json" | ConvertFrom-Json
if($e.schema -cne 'static-two-layer-gpu/1' -or $e.project_scene -cne '2EA3E72F5D521B9121F5BEADA9CF46C05FECBE515C7DB5738E56F0BEF6723A08' -or
   $e.project_gameplay -cne '6DBC26A4DC4DC8B21F649CD566C7591DFC867387361CDDB2AD6CA4EC017D59D6'){throw 'Unexpected project evidence'}
foreach($kind in 'project4','project4_swapped') {
    $native=Get-BeStaticPlainPath (Join-Path $dir $kind)
    foreach($name in 'player.exe','wang_embed.dll') {
        $file=Get-BeStaticPlainPath (Join-Path $native.FullName $name)
        $expected=if($name -eq 'player.exe'){$e.programs.$kind}else{'A2C5E72E73FC6E70BAB8B730C0A81244AA8E62AD3F65D6416482F7E02639059E'}
        if($file.PSIsContainer -or $expected -cnotmatch '^[A-F0-9]{64}$' -or
           (Get-FileHash -LiteralPath $file.FullName).Hash -cne $expected){throw "Changed artifact: $kind/$name"}
    }
}
function CaptureProject([string]$kind,[string]$fault='') {
    $native=Join-Path $dir.FullName $kind
    $out=Join-Path $dir.FullName ("capture-$kind-"+[guid]::NewGuid().ToString('N'))
    if([IO.Path]::Exists($out)){throw 'Output exists'}
    [IO.Directory]::CreateDirectory($out) | Out-Null
    $profile=Join-Path $out 'localappdata'; [IO.Directory]::CreateDirectory($profile) | Out-Null
    $start=[Diagnostics.ProcessStartInfo]::new((Join-Path $native 'player.exe'))
    $start.ArgumentList.Add('--verify-reference'); $start.WorkingDirectory=$native
    $start.UseShellExecute=$false; $start.CreateNoWindow=$true; $start.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
    $start.RedirectStandardInput=$true; $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
    $start.Environment['LOCALAPPDATA']=$profile
    [void]$start.Environment.Remove('BE_TEST_DX_LOSS'); if($fault){$start.Environment['BE_TEST_DX_LOSS']=$fault}
    $proc=[Diagnostics.Process]::new(); $proc.StartInfo=$start
    $frameWidth=960; $frameHeight=540; $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $metrics=[Collections.Generic.List[object]]::new(); $Game=$true
    . (Join-Path $engine 'tools/windows/read-frame.ps1')
    $started=$false
    try {
        $started=$proc.Start(); if(!$started){throw 'Failed to start owned Player'}
        $trace=$proc.StandardError.ReadToEndAsync()
        $initial=Read-Frame 'initial' 0
        $nonClear=0
        for($i=0;$i -lt $frame.Length;$i+=4) {if($frame[$i] -ne 56 -or $frame[$i+1] -ne 33 -or $frame[$i+2] -ne 21){$nonClear++;break}}
        if(!$nonClear){throw 'Scene produced only clear color'}
        $repeat=Read-Frame 'repeat' 43
        if($initial -cne $repeat){throw "Frame changed before input: $kind"}
        $null=Read-Frame 'focus' 65
        $null=Read-Frame 'key-down' -VirtualKey 68 -Press
        $moved=Read-Frame 'move' -ElapsedNs 133333334
        $null=Read-Frame 'key-up' -VirtualKey 68
        if($initial -ceq $moved){throw 'Synthetic movement did not change the template frame'}
        $proc.StandardInput.Close()
        if(!$proc.WaitForExit(15000)){throw 'Player timeout'}
        $log=$trace.GetAwaiter().GetResult(); [IO.File]::WriteAllText("$out/stderr.txt",$log)
        [IO.File]::WriteAllText("$out/metrics.json",($metrics|ConvertTo-Json -Depth 5))
        $texture=if($kind -eq 'project4'){$e.texture}else{$e.swapped_texture}
        if($proc.ExitCode -ne 0 -or $log -notmatch '(?m)^D3D12 renderer: .+ hardware=1 featureLevel=12_0\r?$' -or
           $log -notmatch '(?m)^TEST_MSAA_COLOR samples=4\r?$' -or $log -notmatch '(?m)^TEST_MSAA_DEPTH samples=4\r?$' -or
           $log -notmatch '(?m)^BE3 D3D12_TWO_TEXTURE2D depth=2 required=2\r?$' -or
           $log -notmatch '(?m)^BE2 embedded triangles=21678\r?$' -or
           $log -notmatch '(?m)^GAME ticks=8 buttons=2 .* x=0\.64 ' -or
           !$log.Contains("sha256=$texture") -or !$log.Contains("BE2/BEM3 resource=303 bytes=2861580 sha256=$($e.project_scene)")) {
            throw "Project/GPU evidence missing: $out"
        }
        if($fault -and $log -notmatch '(?m)^D3D12 recovery=1 stage=draw resources=[1-9]'){throw "Recovery evidence missing: $out"}
        return @{initial=$initial;moved=$moved;path=$out}
    } finally {if($started -and !$proc.HasExited){$proc.Kill($true);$proc.WaitForExit()};$proc.Dispose()}
}
$correct=CaptureProject 'project4'
$swapped=CaptureProject 'project4_swapped'
$recovered=CaptureProject 'project4' 'draw:2'
if($correct.initial -ceq $swapped.initial){throw 'Swapping project texture layers made no pixel change'}
if($correct.initial -cne $recovered.initial -or $correct.moved -cne $recovered.moved){throw 'Project frames differ after device recovery'}
$report=Join-Path $dir.FullName ('project-comparison-'+[guid]::NewGuid().ToString('N')+'.json')
[IO.File]::WriteAllText($report,(@{schema='static-two-project-msaa/1';correct=$correct;swapped=$swapped;recovery=$recovered}|ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
"PASS locked project template, two layers + 4x, swapped pixel difference, simulated input and device recovery; report=$report"
