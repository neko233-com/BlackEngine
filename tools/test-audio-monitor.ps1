#requires -Version 7.5
# Verify generated stereo samples independently of the Wang diagnostics.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$root/scripts/wave-fixture.ps1"
$lease=New-BeRunCache
try{
    $d=$lease.FullName
    $project=Join-Path $d '工程 QA'
    [void][IO.Directory]::CreateDirectory($project)
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1"}')
    $file="$d/stereo.wav"
    $mono="$d/voice.wav"
    Write-WaveFixture $file 2
    Write-WaveFixture $mono 1
    $original=(Get-FileHash -LiteralPath $file).Hash
    $report="$project/Editor/audio-monitor.json"
    $out="$d/stereo mix.wav"
    $cli="$root/tools/be.ps1"
    $text=@(& $cli cui mix "bgm=$file" "mic=$mono" "mic=$mono" seek=100 span=500 "out=$out" "project=$project")
    $archive=Get-Content -LiteralPath $report -Raw | ConvertFrom-Json -AsHashtable
    if($archive.schema -cne 'blackengine.audio-series/1' -or $archive.firstMs -ne 100 -or
       $archive.blocks.Count -ne 25 -or $text.Count -ne 25){throw 'Invalid report'}
    $bytes=[IO.File]::ReadAllBytes($out)
    $inputBytes=[IO.File]::ReadAllBytes($file)
    if($bytes.Length -ne 96044 -or [Text.Encoding]::ASCII.GetString($bytes,0,4) -cne 'RIFF' -or
       [BitConverter]::ToInt16($bytes,22) -ne 2 -or [BitConverter]::ToInt32($bytes,24) -ne 48000 -or
       [BitConverter]::ToInt16($bytes,34) -ne 16){throw 'Invalid stereo WAV'}
    $asymmetric=0
    for($i=0;$i -lt 25;$i++){
        $m=$archive.blocks[$i]
        if(($m | ConvertTo-Json -Compress -Depth 5) -cne $text[$i] -or $m.block -ne $i+1 -or
           $m.local -ne 2 -or $m.sending -ne 2 -or $m.remote -or $m.ducking -or $m.clipped -or
           $m.tracks.voice.left -ne 0 -or $m.tracks.voice.right -ne 0){throw "Unexpected block $i"}
        $left=0;$right=0
        for($j=0;$j -lt 960;$j++){
            $p=44+($i*960+$j)*4
            if([BitConverter]::ToInt32($bytes,$p) -ne [BitConverter]::ToInt32($inputBytes,$p+19200)){
                throw "Unexpected local sidetone or changed stereo image at $i / $j"
            }
            $left=[Math]::Max($left,[Math]::Abs([int][BitConverter]::ToInt16($bytes,$p)))
            $right=[Math]::Max($right,[Math]::Abs([int][BitConverter]::ToInt16($bytes,$p+2)))
        }
        if($left -ne $right){$asymmetric++}
        foreach($k in 'bgm','master'){
            if($m.tracks[$k].left -ne $left -or $m.tracks[$k].right -ne $right){throw "Incorrect $k meters"}
        }
    }
    if(!$asymmetric){throw 'Expected different left/right peaks'}
    $first=(Get-FileHash -LiteralPath $report).Hash
    $outHash=(Get-FileHash -LiteralPath $out).Hash
    $invalid="$d/invalid.wav"
    [IO.File]::WriteAllBytes($invalid,[byte[]]::new(72))
    $cases=@(
        @{tokens=@("voice=$invalid"); message='Expected 48 kHz'},
        @{tokens=@("bgm=$file","out=$out"); message='new local'},
        @{tokens=@("bgm=$file",'span=5'); message='span must'},
        @{tokens=@("bgm=$file",'seek=1000'); message='past a source'},
        @{tokens=@("bgm=$file",'seek=3','seek=4'); message='Expected 1..32'}
    )
    foreach($case in $cases){
        $rejected=$false
        try{
            $tokens=$case.tokens
            & $cli cui mix "project=$project" @tokens | Out-Null
        }catch{
            if($_.Exception.Message -notlike ('*'+$case.message+'*')){throw}
            $rejected=$true
        }
        if(!$rejected -or (Get-FileHash -LiteralPath $report).Hash -ne $first -or
           (Get-FileHash -LiteralPath $out).Hash -ne $outHash){throw 'Fault changed output'}
    }
    $tail=& $cli cui mix "sfx=$file" seek=999 "project=$project" "out=$d/tail.wav"
    if((Get-Content -LiteralPath $report -Raw) -cne $tail){throw 'Single block publication failed'}
    $end=[IO.File]::ReadAllBytes("$d/tail.wav")
    for($j=44+48*4;$j -lt $end.Length;$j++){if($end[$j] -ne 0){throw 'Expected a silent tail'}}
    if((Get-FileHash -LiteralPath $file).Hash -ne $original){throw 'Source changed'}

    # Exercise the maximum archive without creating an additional WAV.
    $block=$archive.blocks[0]
    $rows=foreach($index in 1..500){
        $block.block=$index
        $block | ConvertTo-Json -Compress -Depth 5
    }
    $staged=[IO.Directory]::CreateDirectory("$d/check/src").FullName
    Copy-Item -LiteralPath "$root/wang.toml" -Destination "$d/check"
    Copy-Item -LiteralPath "$root/editor/src/Source.wang","$root/editor/src/Rotation.wang","$root/editor/src/ProjectPaths.wang","$root/editor/src/AssetGuid.wang","$root/editor/src/AudioSnapshot.wang" -Destination $staged
    Copy-Item -LiteralPath "$root/editor/tests/headless/AudioBudget.wang" -Destination "$staged/main.wang"
    [IO.File]::WriteAllText("$d/check/large.json",('{"schema":"blackengine.audio-series/1","firstMs":100,"blocks":['+($rows -join ',')+']}'))
    $compiler=Get-Wang
    Push-Location -LiteralPath "$d/check"
    try{
        $build = Invoke-BeBuildBin -Wang $compiler -Entry (Join-Path (Get-Location).Path 'src/main.wang') -OutDir "$d/check/bin" `
            -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -Root (Get-Location).Path
        Invoke-BeProcess $build.Exe.FullName @() 30
    }finally{Pop-Location}
    "PASS 25 blocks, 24000 exact stereo frames, $asymmetric asymmetric peaks, 2 isolated mic routes, 5 rejected runs, silent padding"
}finally{Close-BeRunCache $lease}
