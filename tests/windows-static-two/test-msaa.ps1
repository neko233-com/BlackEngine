# Hidden, experimental 4x MSAA + static two-texture component test.
# Uses only owned test processes and does not alter the display mode.
#requires -Version 7.5
param([Parameter(Mandatory)][string]$RunDirectory)
$ErrorActionPreference='Stop'; $PSNativeCommandUseErrorActionPreference=$false
. "$PSScriptRoot/paths.ps1"
$engine=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$parent=(Get-BeStaticPlainPath (Join-Path $engine 'build/static-two-gpu')).FullName
$dir=Get-BeStaticPlainPath $RunDirectory
if($dir.Parent.FullName -ine $parent -or $dir.Name -cnotmatch '^run-[a-f0-9]{32}$'){throw 'Invalid run'}
$null=Get-BeStaticPlainPath "$dir/.owned"; $null=Get-BeStaticPlainPath "$dir/evidence.json"
if((Get-Content -Raw -LiteralPath "$dir/.owned") -cne 'static-two-layer-gpu/1'){throw 'Invalid run marker'}
$e=Get-Content -Raw -LiteralPath "$dir/evidence.json" | ConvertFrom-Json
foreach($kind in 'dual4','swapped4') {
    $native=Get-BeStaticPlainPath (Join-Path $dir $kind)
    foreach($name in 'player.exe','wang_embed.dll') {
        $file=Get-BeStaticPlainPath (Join-Path $native.FullName $name)
        $expected=if($name -eq 'player.exe'){$e.programs.$kind}else{'A2C5E72E73FC6E70BAB8B730C0A81244AA8E62AD3F65D6416482F7E02639059E'}
        if($file.PSIsContainer -or $expected -cnotmatch '^[A-F0-9]{64}$' -or
           (Get-FileHash -LiteralPath $file.FullName).Hash -cne $expected){throw "Changed artifact: $kind/$name"}
    }
}
# Existing stock and non-MSAA checks produce independent reference masks.
$pwsh=(Get-Process -Id $PID).Path
$out=@(& $pwsh -NoProfile -File "$PSScriptRoot/test.ps1" -RunDirectory $dir.FullName 2>&1)
if($LASTEXITCODE -ne 0){throw "Base checks failed: $($out -join "`n")"}
$last=@($out | Where-Object { [string]$_ -match '^PASS two independent sizes .*report=' })
if($last.Count -ne 1 -or [string]$last[0] -notmatch 'report=(.+)$'){throw 'Missing reference report'}
$reportPath=$Matches[1]; $null=Get-BeStaticPlainPath $reportPath
$base=Get-Content -Raw -LiteralPath $reportPath | ConvertFrom-Json
function Capture4([string]$kind,[string]$fault='') {
    $native=Join-Path $dir.FullName $kind
    $outdir=Join-Path $dir.FullName ("capture-$kind-"+[guid]::NewGuid().ToString('N'))
    if([IO.Path]::Exists($outdir)){throw 'Output exists'}
    [IO.Directory]::CreateDirectory($outdir) | Out-Null
    $profile=Join-Path $outdir 'localappdata'; [IO.Directory]::CreateDirectory($profile) | Out-Null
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
        $started=$proc.Start(); if(!$started){throw 'Failed to start test Player'}
        $trace=$proc.StandardError.ReadToEndAsync()
        $initial=Read-Frame 'initial' 0
        [IO.File]::WriteAllBytes("$outdir/initial.bgra",$frame)
        $repeat=Read-Frame 'repeat' 43
        if($initial -cne $repeat){throw "Frame changed: $kind $fault"}
        $proc.StandardInput.Close()
        if(!$proc.WaitForExit(15000)){throw 'Player timeout'}
        $log=$trace.GetAwaiter().GetResult(); [IO.File]::WriteAllText("$outdir/stderr.txt",$log)
        $texture=if($kind -eq 'dual4'){$e.texture}else{$e.swapped_texture}
        if($proc.ExitCode -ne 0 -or $log -notmatch '(?m)^D3D12 renderer: .+ hardware=1 featureLevel=12_0\r?$' -or
           $log -notmatch '(?m)^TEST_MSAA_COLOR samples=4\r?$' -or $log -notmatch '(?m)^TEST_MSAA_DEPTH samples=4\r?$' -or
           $log -notmatch '(?m)^BE3 D3D12_TWO_TEXTURE2D depth=2 required=2\r?$' -or
           !$log.Contains("sha256=$texture") -or !$log.Contains("BE2/BEM3 resource=303 bytes=376 sha256=$($e.dual_scene)")) {
            throw "Missing MSAA/texture evidence: $outdir"
        }
        if($fault -and $log -notmatch '(?m)^D3D12 recovery=1 stage=draw resources=[1-9]'){throw 'Missing recovery evidence'}
        return @{hash=$initial;path=$outdir}
    } finally {
        if($started -and !$proc.HasExited){$proc.Kill($true);$proc.WaitForExit()}
        $proc.Dispose()
    }
}
$dual=Capture4 'dual4'; $swapped=Capture4 'swapped4'; $recover=Capture4 'dual4' 'draw:2'
if($dual.hash -cne $recover.hash){throw 'MSAA image changed after device recovery'}
$a=[IO.File]::ReadAllBytes("$($base.reference0.path)/initial.bgra")
$b=[IO.File]::ReadAllBytes("$($base.reference1.path)/initial.bgra")
$m0=[IO.File]::ReadAllBytes("$($base.mask0.path)/initial.bgra")
$m1=[IO.File]::ReadAllBytes("$($base.mask1.path)/initial.bgra")
$d=[IO.File]::ReadAllBytes("$($dual.path)/initial.bgra")
$s=[IO.File]::ReadAllBytes("$($swapped.path)/initial.bgra")
Add-Type -TypeDefinition @'
using System;
public static class StaticMsaaInteriorCompare {
    private static bool Covered(byte[] m, int p) {
        for (int c=0; c<4; ++c) if (m[p*4+c]!=m[c]) return true;
        return false;
    }
    public static int[] Compare(byte[] frame, byte[] m0, byte[] m1, byte[] a, byte[] b) {
        int[] r = new int[4];
        const int width=960, height=540, length=width*height*4;
        if (frame.Length!=length || m0.Length!=length || m1.Length!=length || a.Length!=length || b.Length!=length)
            throw new ArgumentException("unexpected frame size");
        for (int y=1; y<height-1; ++y) for (int x=1; x<width-1; ++x) {
            int p=y*width+x; bool c0=true, c1=true;
            for (int dy=-1; dy<=1; ++dy) for (int dx=-1; dx<=1; ++dx) {
                int q=p+dy*width+dx; bool v0=Covered(m0,q), v1=Covered(m1,q);
                c0 &= v0 && !v1; c1 &= v1 && !v0;
            }
            if (!c0 && !c1) continue;
            byte[] reference=c0 ? a : b; int error=0;
            for (int c=0; c<4; ++c) error=Math.Max(error,Math.Abs((int)frame[p*4+c]-reference[p*4+c]));
            int k=c0 ? 0 : 1; ++r[k]; if (error>1) ++r[k+2];
        }
        return r;
    }
}
'@
function CompareInterior([byte[]]$frame) {
    $r=[StaticMsaaInteriorCompare]::Compare($frame,$m0,$m1,$a,$b)
    return @{area0=$r[0];area1=$r[1];wrong0=$r[2];wrong1=$r[3]}
}
$correct=CompareInterior $d; $negative=CompareInterior $s
if($correct.area0 -lt 10000 -or $correct.area1 -lt 10000 -or $correct.wrong0 -ne 0 -or $correct.wrong1 -ne 0){throw "MSAA interior mapping failed: $($correct|ConvertTo-Json -Compress)"}
if($negative.wrong0 -lt 10000 -or $negative.wrong1 -lt 10000){throw "Swapped MSAA layers unexpectedly passed: $($negative|ConvertTo-Json -Compress)"}
$result=@{schema='static-two-msaa-test/1';correct=$correct;swapped=$negative;dual=$dual;swapped_run=$swapped;recovery=$recover;reference=$reportPath}
$resultPath=Join-Path $dir.FullName ('msaa-comparison-'+[guid]::NewGuid().ToString('N')+'.json')
[IO.File]::WriteAllText($resultPath,($result|ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
"PASS two static layers with explicit 4x color/depth resources, mapped interiors and recovery; report=$resultPath"
