#requires -Version 7.7
# Default: compile the WGL benchmark only. Never fall back from WGL to replay.
param([switch]$Headless,[switch]$AllowForeground,[switch]$ImageFrame)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if($Headless -and $AllowForeground){throw 'Choose a single host mode.'}
if($Headless -and $ImageFrame){throw 'ImageFrame requires WGL.'}
# Explicit opt-in for this non-interactive timer. No OS events are injected.
if(!$IsWindows -or ![Environment]::Is64BitProcess){throw 'Windows x64 required'}
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$wang=Resolve-EditorCompiler
$guiRoot=Get-BeGuiRoot
$editor=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$engine=(Get-Item -LiteralPath "$editor/..").FullName
$timer=[Diagnostics.Stopwatch]::StartNew()

function Copy-BenchSource([string]$Source,[string]$Destination) {
    $file=Get-Item -LiteralPath $Source
    if($file.LinkType -or $file.PSIsContainer){throw "Expected plain file. $Source"}
    Copy-Item -LiteralPath $file.FullName -Destination $Destination
}
function New-RecordingBenchmark([string]$Root) {
    # Same recording backend, pointer model and projection as verify-ui-headless.
    $app="$Root/app"
    & "$editor/tools/stage-canvas.ps1" -Destination $Root
    foreach($folder in 'app/src','app/tests','gui/src'){[void][IO.Directory]::CreateDirectory("$Root/$folder")}
    foreach($file in Get-ChildItem -LiteralPath "$editor/src" -File -Filter '*.wang'){
        if($file.Name -notin 'main.wang','Pointer.wang','ViewProjection.wang','LayoutDialog.wang'){
            Copy-BenchSource $file.FullName "$app/src/$($file.Name)"
        }
    }
    foreach($name in 'Pointer','ViewProjection','LayoutDialog'){
        Copy-BenchSource "$editor/tests/headless/$name.wang" "$app/src/$name.wang"
    }
    Copy-BenchSource "$PSScriptRoot/EditorBench.wang" "$app/tests/EditorBench.wang"
    foreach($unit in 'gui','viewport','retained','events','tracks','virtual_list','text_flow','dock'){
        Copy-BenchSource "$guiRoot/src/$unit.wang" "$Root/gui/src/$unit.wang"
    }
    Copy-BenchSource "$editor/tests/headless/Backend.wang" "$Root/gui/src/windows.wang"
    Copy-BenchSource "$guiRoot/wang.toml" "$Root/gui/wang.toml"
    $manifest=Get-Content -LiteralPath "$editor/wang.toml" -Raw
    if(($manifest+(Get-Content "$Root/gui/wang.toml" -Raw)) -match '(?m)^\s*\[build'){throw 'Unexpected package hooks'}
    $packages=[IO.Path]::GetRelativePath($app,"$engine/packages").Replace('\','/')
    $manifest=ConvertTo-BeGuiPath -Manifest $manifest -Path '../gui'
    $manifest.Replace('"BlackEngine-Editor"','"RecordingBench"').Replace('../packages/',"$packages/") |
        Set-Content -LiteralPath "$app/wang.toml"
    return $app
}
function Get-FrameQuantiles([long[]]$Values){
    if($Values.Count -ne 100){throw 'Expected exactly 100 samples'}
    [Array]::Sort($Values)
    [ordered]@{p50=$Values[49];p95=$Values[94];p99=$Values[98];max=$Values[99]}
}
function Read-BenchOutput([string[]]$Lines,[string]$Mode) {
    $report=[ordered]@{scope='editor';host=$Mode;case='demo3d/gameplay';warmup=20;frames=100}
    $tick=[Collections.Generic.List[long]]::new()
    $draw=[Collections.Generic.List[long]]::new()
    $frame=[Collections.Generic.List[long]]::new()
    $pass=$false
    foreach($line in $Lines){
        if($Mode -eq 'wgl' -and $line -match '^wang-gui OpenGL: (.+)$'){
            $report.renderer=$Matches[1]
        }elseif($line -match '^size (\d+) (\d+) (\d+)$'){
            $report.width=[int]$Matches[1];$report.height=[int]$Matches[2];$report.nodes=[int]$Matches[3]
        }elseif($line -match '^load (\d+) (\d+) (\d+) (\d+)$'){
            $report.openProjectUs=[long]$Matches[1];$report.initHostUs=[long]$Matches[2]
            $report.modelUs=[long]$Matches[3];$report.firstFrameUs=[long]$Matches[4]
            $report.toFirstFrameUs=$report.openProjectUs+$report.initHostUs+$report.modelUs+$report.firstFrameUs
        }elseif($line -match '^(before|after) (\d+) (\d+)$'){
            $report[$Matches[1]]=[ordered]@{workingSetBytes=[long]$Matches[2];handles=[int]$Matches[3]}
        }elseif($line -match '^frame (\d+) (\d+)$'){
            $tick.Add([long]$Matches[1]);$draw.Add([long]$Matches[2])
            $frame.Add([long]$Matches[1]+[long]$Matches[2])
        }elseif($line -ceq "PASS $Mode"){$pass=$true}
        else{throw "Unexpected sample. $line"}
    }
    if(!$pass -or !$report.Contains('before') -or !$report.Contains('after') -or
        !$report.Contains('firstFrameUs') -or $report.width -lt 1920 -or $report.height -lt 1080 -or
        $report.nodes -lt 1){throw 'Incomplete editor benchmark'}
    $report.tickUs=Get-FrameQuantiles $tick.ToArray()
    $report.drawUs=Get-FrameQuantiles $draw.ToArray()
    $report.frameUs=Get-FrameQuantiles $frame.ToArray()
    return $report
}

$run=New-BeRunCache
$out=$run.FullName
$profileVars=@{}
try{
    $app=$editor;$mode='wgl';$exe="$out/bin/BlackEngine-Editor.exe"
    if($Headless){
        $app=New-RecordingBenchmark $out
        $mode='recording';$exe="$out/bin/RecordingBench.exe"
    }
    Push-Location -LiteralPath $app
    try {
        $source=if($ImageFrame){'tests/ImageFrame.wang'}else{'tests/EditorBench.wang'}
        Invoke-BeBuildBin -Wang $wang -Entry $source -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 | ForEach-Object {
            if($_ -match 'error|failed'){Write-Warning $_}
        }
    } finally {Pop-Location}
    if(!(Test-Path -LiteralPath $exe -PathType Leaf)){throw "Missing $mode benchmark executable"}
    if(!$Headless -and !$AllowForeground){
        [ordered]@{scope='editor';host='wgl';compiled=$true;executed=$false;ms=$timer.ElapsedMilliseconds} |
            ConvertTo-Json -Compress
        return
    }
    $proj="$out/Temporary Studio"
    $null=& "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $proj
    [IO.File]::WriteAllText("$proj/.editor-disposable",'yes')
    $paths=@("$proj/assets/main.scene","$proj/game.settings.json","$proj/blackengine.project.json")
    $original=(Get-FileHash -LiteralPath $paths).Hash -join ','
    $profileDir=[IO.Directory]::CreateDirectory("$out/profile").FullName
    foreach($key in 'LOCALAPPDATA','APPDATA','USERPROFILE'){
        $profileVars[$key]=[Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key,$profileDir)
    }
    if($AllowForeground){
        $fonts="$guiRoot/fonts/private"
        [void][IO.Directory]::CreateDirectory("$out/bin/fonts")
        foreach($face in (Get-Content "$fonts/manifest.json" -Raw | ConvertFrom-Json)){
            if($face.file -cnotin 'NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf'){throw 'Unexpected font'}
            Copy-BenchSource "$fonts/$($face.file)" "$out/bin/fonts"
            if((Get-FileHash "$out/bin/fonts/$($face.file)").Hash -cne $face.sha256){throw 'Font identity mismatch'}
        }
    }
    Push-Location -LiteralPath $out
    $log="$out/bench.log"
    try {
        $lines=Invoke-BeProcess $exe @($proj,$engine,$out,$mode) 90 -SlotWaitSeconds 30 |
            Tee-Object -FilePath $log
    } catch {
        if(Test-Path -LiteralPath $log){Get-Content -LiteralPath $log -Tail 8}
        throw
    }
    finally {Pop-Location}
    if(((Get-FileHash -LiteralPath $paths).Hash -join ',') -cne $original){throw 'Project changed'}
    if($ImageFrame){
        $sample=@($lines|Where-Object {$_ -like 'texture *'})
        if($sample.Count -ne 1 -or $sample[0] -notmatch '^texture (\d+) (\d+) (\d+) (\d+) (\d+)$'){throw 'No WGL texture sample'}
        $report=[ordered]@{scope='editor-image';width=[int]$Matches[1];height=[int]$Matches[2];toFirstFrameUs=[long]$Matches[3];initialUploadUs=[long]$Matches[4];reuseUploadUs=[long]$Matches[5]}
    }else{$report=Read-BenchOutput $lines $mode}
    if($AllowForeground){
        $image=[Drawing.Bitmap]::new("$out/editor-bench.bmp")
        try {
            if($image.Width -ne $report.width -or $image.Height -ne $report.height){throw 'Unexpected readback size'}
            $colors=[Collections.Generic.HashSet[int]]::new()
            for($y=0;$y -lt $image.Height;$y+=24){
                for($x=0;$x -lt $image.Width;$x+=24){[void]$colors.Add($image.GetPixel($x,$y).ToArgb())}
            }
            if($ImageFrame){
                foreach($point in @(@(128,128,0xdd3d27),@(67,67,0x101820),@(260,100,0x1dd16b),@(316,156,0x1dd16b),@(316,100,0x101820),@(260,156,0x101820))){
                    $actual=$image.GetPixel($point[0],$point[1]).ToArgb() -band 0xffffff
                    if($actual -ne $point[2]){throw "Unexpected texture pixel at $point. Got $actual"}
                }
            }elseif($colors.Count -lt 20){throw 'Empty benchmark capture'}
            $shots=[IO.Directory]::CreateDirectory("$engine/build/shots").FullName
            $report.png=Join-Path $shots 'editor-bench.png'
            if($ImageFrame){$report.png=Join-Path $shots 'editor-image.png'}
            $image.Save($report.png,[Drawing.Imaging.ImageFormat]::Png)
        } finally {$image.Dispose()}
    }
    $report.ms=$timer.ElapsedMilliseconds
    $report | ConvertTo-Json -Compress
}finally{
    foreach($key in $profileVars.Keys){[Environment]::SetEnvironmentVariable($key,$profileVars[$key])}
    Close-BeRunCache $run
}
