# Compare the dual-texture frame with two stock single-texture references.
# This is hidden, local experimental rendering, not release qualification.
#requires -Version 7.5
param([Parameter(Mandatory)][string]$RunDirectory)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/paths.ps1"
$engine=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$runParent=(Get-BeStaticPlainPath (Join-Path $engine 'build/static-two-gpu')).FullName
$dir=Get-BeStaticPlainPath $RunDirectory
if($dir.Parent.FullName -ine $runParent -or $dir.Name -cnotmatch '^run-[a-f0-9]{32}$'){throw 'Invalid experiment run'}
$null=Get-BeStaticPlainPath "$dir/.owned"; $null=Get-BeStaticPlainPath "$dir/evidence.json"
if((Get-Content -Raw -LiteralPath "$dir/.owned") -cne 'static-two-layer-gpu/1'){throw 'Invalid experiment run marker'}
$e=Get-Content -Raw -LiteralPath "$dir/evidence.json" | ConvertFrom-Json
if($e.schema -cne 'static-two-layer-gpu/1'){throw 'Unexpected evidence'}
foreach($kind in 'dual','swapped','ref0','ref1','stock','stock_ref','stock_reject','mask0','mask1') {
    $native=Get-BeStaticPlainPath (Join-Path $dir $kind)
    if(!$native.PSIsContainer -or ($native.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Invalid program directory: $kind"}
    foreach($name in 'player.exe','wang_embed.dll') {
        $file=Get-BeStaticPlainPath (Join-Path $native.FullName $name)
        if($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw "Invalid program artifact: $kind/$name"}
        $expected=if($name -eq 'player.exe'){$e.programs.$kind}else{'A2C5E72E73FC6E70BAB8B730C0A81244AA8E62AD3F65D6416482F7E02639059E'}
        if($expected -cnotmatch '^[A-F0-9]{64}$' -or (Get-FileHash -LiteralPath $file.FullName).Hash -cne $expected){throw "Changed program artifact: $kind/$name"}
    }
}
function Capture([string]$kind,[string]$fault='',[string]$external='') {
    $native=Join-Path $dir $kind
    $out=Join-Path $dir ("capture-$kind-"+[guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($out) | Out-Null
    $profile=Join-Path $out 'localappdata'; [IO.Directory]::CreateDirectory($profile) | Out-Null
    if($external) {
        if($kind -cne 'dual' -or $external -cnotin 'btx','bts'){throw 'Invalid external fixture'}
        $cache=Join-Path $profile 'BlackEngine/ExperimentalTemplate'
        [IO.Directory]::CreateDirectory($cache) | Out-Null
        if($external -ceq 'btx') {
            $fixture=[byte[]]@(66,84,88,49,1,0,0,0,1,0,0,0,0,0,0,255)
        } else {
            $fixture=[byte[]]::new(40);[Array]::Copy([Text.Encoding]::ASCII.GetBytes('BTS1'),$fixture,4)
            foreach($pair in @(@(4,2),@(8,1),@(12,1),@(16,4),@(24,1),@(28,1),@(32,4))) {
                [Array]::Copy([BitConverter]::GetBytes([uint32]$pair[1]),0,$fixture,$pair[0],4)
            }
        }
        [IO.File]::WriteAllBytes((Join-Path $cache 'active.betex'),$fixture)
    }
    $start=[Diagnostics.ProcessStartInfo]::new((Join-Path $native 'player.exe'))
    $start.ArgumentList.Add('--verify-reference'); $start.WorkingDirectory=$native
    $start.UseShellExecute=$false; $start.CreateNoWindow=$true; $start.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
    $start.RedirectStandardInput=$true; $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
    $start.Environment['LOCALAPPDATA']=$profile
    [void]$start.Environment.Remove('BE_TEST_DX_LOSS')
    if($fault){$start.Environment['BE_TEST_DX_LOSS']=$fault}
    $proc=[Diagnostics.Process]::new(); $proc.StartInfo=$start
    $frameWidth=960; $frameHeight=540; $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $metrics=[Collections.Generic.List[object]]::new(); $Game=$true
    . (Join-Path $engine 'tools/windows/read-frame.ps1')
    try {
        if(!$proc.Start()){throw 'Failed to start owned Player'}
        $trace=$proc.StandardError.ReadToEndAsync()
        $initial=Read-Frame 'initial' 0
        [IO.File]::WriteAllBytes("$out/initial.bgra",$frame)
        $repeat=Read-Frame 'repeat' 43
        [IO.File]::WriteAllBytes("$out/repeat.bgra",$frame)
        if($initial -cne $repeat){throw "Frame changed: $kind $fault"}
        $proc.StandardInput.Close()
        if(!$proc.WaitForExit(15000)){throw 'Player timeout'}
        $log=$trace.GetAwaiter().GetResult()
        [IO.File]::WriteAllText("$out/stderr.txt",$log)
        $triangles=if($kind -in 'mask0','mask1'){1}else{2}
        if($proc.ExitCode -ne 0 -or $log -notmatch '(?m)^D3D12 renderer: .+ hardware=1 featureLevel=12_0\r?$' -or
           $log -notmatch "(?m)^BE2 embedded triangles=$triangles\r?$"){throw "GPU or scene evidence missing: $out"}
        if($kind -in 'dual','swapped') {
            $expectedTexture=if($kind -eq 'dual'){$e.texture}else{$e.swapped_texture}
            if($log -notmatch '(?m)^BE3 D3D12_TWO_TEXTURE2D depth=2 required=2\r?$' -or
               !$log.Contains("sha256=$expectedTexture") -or
               !$log.Contains("BE2/BEM3 resource=303 bytes=376 sha256=$($e.dual_scene)")){throw "Dual texture/BEM3 evidence missing: $out"}
        } else {
            if($log -notmatch '(?m)^BE3 D3D12_TEXTURE2DARRAY depth=1 required=1\r?$'){throw "Reference texture evidence missing: $out"}
            $expected=if($kind -eq 'ref0'){$e.source0}elseif($kind -eq 'ref1'){$e.source1}else{$e.stock_texture}
            $sceneHash=if($kind -eq 'mask0'){$e.mask0_scene}elseif($kind -eq 'mask1'){$e.mask1_scene}else{$e.reference_scene}
            $sceneSize=if($kind -in 'mask0','mask1'){216}else{348}
            if(!$log.Contains("sha256=$expected") -or
               !$log.Contains("BE2/BEM3 resource=303 bytes=$sceneSize sha256=$sceneHash")){throw "Reference texture/scene hash missing: $out"}
        }
        if($fault -and $log -notmatch '(?m)^D3D12 recovery=1 stage=draw resources=[1-9]'){throw "Missing recovery evidence: $out"}
        if($external -and $log -notmatch '(?m)^BE3 uploads=1\r?$'){throw "External texture was not rejected: $out"}
        return @{hash=$initial;path=$out}
    } finally {
        if(!$proc.HasExited){$proc.Kill($true);$proc.WaitForExit()}
        $proc.Dispose()
    }
}
$stock=Capture 'stock'; $stockReference=Capture 'stock_ref'
if($stock.hash -cne $stockReference.hash){throw 'Unchanged default path differs from stock reference'}
$rejectStart=[Diagnostics.ProcessStartInfo]::new((Join-Path $dir 'stock_reject/player.exe'))
$rejectStart.ArgumentList.Add('--verify-reference'); $rejectStart.WorkingDirectory=(Join-Path $dir 'stock_reject')
$rejectStart.UseShellExecute=$false; $rejectStart.CreateNoWindow=$true; $rejectStart.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
$rejectStart.RedirectStandardInput=$true; $rejectStart.RedirectStandardOutput=$true; $rejectStart.RedirectStandardError=$true
$rejectProfile=Join-Path $dir ('reject-profile-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($rejectProfile) | Out-Null
$rejectStart.Environment['LOCALAPPDATA']=$rejectProfile
$reject=[Diagnostics.Process]::Start($rejectStart)
try {
    $rejectLog=$reject.StandardError.ReadToEndAsync(); $rejectOut=[IO.MemoryStream]::new()
    $copy=$reject.StandardOutput.BaseStream.CopyToAsync($rejectOut); $reject.StandardInput.Close()
    if(!$reject.WaitForExit(15000)){throw 'Default rejection test timed out'}
    $copy.GetAwaiter().GetResult(); $rejectText=$rejectLog.GetAwaiter().GetResult()
    if($reject.ExitCode -eq 0 -or $rejectOut.Length -ne 0 -or
       $rejectText -notmatch '(?m)^D3D12 renderer: .+ hardware=1 featureLevel=12_0\r?$' -or
       !$rejectText.Contains("BE2/BEM3 resource=303 bytes=348 sha256=$($e.reference_scene)") -or
       !$rejectText.Contains('Invalid embedded material or insufficient texture array depth')){throw 'Default texture rejection evidence missing'}
    [IO.File]::WriteAllText((Join-Path $rejectProfile 'stderr.txt'),$rejectText)
} finally {if(!$reject.HasExited){$reject.Kill($true);$reject.WaitForExit()};$reject.Dispose()}
$mask0=Capture 'mask0'; $mask1=Capture 'mask1'
$a=Capture 'ref0'; $b=Capture 'ref1'; $two=Capture 'dual'; $swapped=Capture 'swapped'; $recover=Capture 'dual' 'draw:2'
if($two.hash -cne $recover.hash){throw 'Recovered image differs from no-fault control'}
$externalBtx=Capture 'dual' '' 'btx'; $externalBts=Capture 'dual' '' 'bts'
if($two.hash -cne $externalBtx.hash -or $two.hash -cne $externalBts.hash){throw 'External fixture changed the static frame'}
$ab=[IO.File]::ReadAllBytes("$($a.path)/initial.bgra"); $bb=[IO.File]::ReadAllBytes("$($b.path)/initial.bgra")
$db=[IO.File]::ReadAllBytes("$($two.path)/initial.bgra")
$sb=[IO.File]::ReadAllBytes("$($swapped.path)/initial.bgra")
$m0=[IO.File]::ReadAllBytes("$($mask0.path)/initial.bgra"); $m1=[IO.File]::ReadAllBytes("$($mask1.path)/initial.bgra")
for($c=0;$c -lt 4;$c++){if($m0[$c] -ne $m1[$c] -or $m0[$c] -ne $ab[$c] -or $m0[$c] -ne $bb[$c]){throw 'Mask corner is not a shared background'}}
function Compare-MappedPixels([byte[]]$frame) {
    $area0=0; $area1=0; $ambiguous=0; $uncovered=0
    $distinct0=0; $distinct1=0; $wrong0=0; $wrong1=0; $wrongBackground=0
    for($i=0;$i -lt $frame.Length;$i+=4) {
        $v0=$false; $v1=$false; $d0=0; $d1=0; $referenceDiff=0
        for($c=0;$c -lt 4;$c++) {
            if($m0[$i+$c] -ne $m0[$c]){$v0=$true}
            if($m1[$i+$c] -ne $m1[$c]){$v1=$true}
            $d0=[Math]::Max($d0,[Math]::Abs([int]$frame[$i+$c]-[int]$ab[$i+$c]))
            $d1=[Math]::Max($d1,[Math]::Abs([int]$frame[$i+$c]-[int]$bb[$i+$c]))
            $referenceDiff=[Math]::Max($referenceDiff,[Math]::Abs([int]$ab[$i+$c]-[int]$bb[$i+$c]))
        }
        if($v0 -and $v1) {$ambiguous++}
        elseif($v0) {$area0++;if($referenceDiff -gt 1){$distinct0++};if($d0 -gt 1){$wrong0++}}
        elseif($v1) {$area1++;if($referenceDiff -gt 1){$distinct1++};if($d1 -gt 1){$wrong1++}}
        else {$uncovered++;if($d0 -gt 1 -or $d1 -gt 1 -or $referenceDiff -gt 1){$wrongBackground++}}
    }
    return [ordered]@{area0=$area0;area1=$area1;ambiguous=$ambiguous;uncovered=$uncovered;
        distinct0=$distinct0;distinct1=$distinct1;wrong0=$wrong0;wrong1=$wrong1;wrong_background=$wrongBackground}
}
$mapped=Compare-MappedPixels $db
if($mapped.area0 -lt 10000 -or $mapped.area1 -lt 10000 -or $mapped.distinct0 -lt 10000 -or $mapped.distinct1 -lt 10000 -or
   $mapped.ambiguous -ne 0 -or $mapped.wrong0 -ne 0 -or $mapped.wrong1 -ne 0 -or $mapped.wrong_background -ne 0) {
    throw "Triangle-to-layer mapping failed: $($mapped|ConvertTo-Json -Compress)"
}
$negative=Compare-MappedPixels $sb
if($negative.wrong0 -lt 10000 -or $negative.wrong1 -lt 10000){throw "Swapped layers unexpectedly passed: $($negative|ConvertTo-Json -Compress)"}
$result=[ordered]@{schema='static-two-layer-gpu-test/2';resolution='960x540';stock=$stock;stock_reference=$stockReference;stock_reject=$rejectProfile;
    mask0=$mask0;mask1=$mask1;reference0=$a;reference1=$b;dual=$two;swapped=$swapped;recovery=$recover;external_btx=$externalBtx;external_bts=$externalBts;
    correct_mapping=$mapped;swapped_negative=$negative;tolerance=1}
$report=Join-Path $dir ('comparison-'+[guid]::NewGuid().ToString('N')+'.json')
[IO.File]::WriteAllText($report,($result|ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
"PASS two independent sizes match stock pixel references and recovered frame; report=$report"
