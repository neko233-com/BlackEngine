#requires -Version 7.7
# Trusted local checkout only. The replay fixture and events are fixed; there
# is deliberately no project or external event input and no GUI fallback.
param([switch]$Matrix,[switch]$Render,[switch]$LanguageSwitch,[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
Set-StrictMode -Version Latest
$root=(Get-Item "$PSScriptRoot/..").FullName
$out=[IO.Directory]::CreateDirectory("$root/build/ui-$([guid]::NewGuid().ToString('N'))").FullName
$report=[ordered]@{ok=$false;mode='ui-replay';profiles=0;events=0;frames=0;images=0;cooked=$false;logs=$out}
function Copy-Plain($from,$to) {
    $item=Get-Item -LiteralPath $from
    if($item.PSIsContainer -or $item.LinkType){throw "Expected plain source $from"}
    Copy-Item -LiteralPath $item.FullName -Destination $to
}
function Run-Local($file,$cwd,$arguments,$log,$profile) {
    $previous=@{}
    Push-Location -LiteralPath $cwd
    try {
        foreach($name in 'LOCALAPPDATA','APPDATA','USERPROFILE'){
            $previous[$name]=[Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name,$profile)
        }
        Invoke-BeProcess $file $arguments 300 | Set-Content -LiteralPath $log -Encoding utf8
    } finally {
        foreach($name in $previous.Keys){[Environment]::SetEnvironmentVariable($name,$previous[$name])}
        Pop-Location
    }
}
function Test-Raster {
    $trace="$out/clip.tsv"
    $target="$out/clip.png"
    @("size`t1920`t1080","clip`t10`t10`t8`t8","box`t0`t0`t24`t24`t16711680",
        "clip`t0`t0`t0`t0","box`t25`t25`t2`t2`t255")|Set-Content -LiteralPath $trace
    $null=& "$PSScriptRoot/render-ui-frame.ps1" -Trace $trace -Output $target
    $bitmap=[Drawing.Bitmap]::new($target)
    try {
        if($bitmap.GetPixel(10,10).R -ne 255 -or $bitmap.GetPixel(9,10).R -ne 0 -or
           $bitmap.GetPixel(18,17).R -ne 0 -or $bitmap.GetPixel(25,25).B -ne 255){throw 'Clip/reset pixel mismatch'}
    } finally {$bitmap.Dispose()}
    @("size`t1920`t1080","box`t0`t0")|Set-Content -LiteralPath "$out/bad.tsv"
    try {
        $null=& "$PSScriptRoot/render-ui-frame.ps1" -Trace "$out/bad.tsv" -Output "$out/bad.png"
        throw 'Accepted a truncated command'
    } catch {
        if($_.Exception.Message -notlike '*record 2: Unexpected frame command or field count*'){throw}
    }
    if(Test-Path "$out/bad.png"){throw 'Published malformed frame'}
}
function Check-Split($hits,$lines,$width,$height,$name,$language) {
    $rects=@{}
    $required='Scene','Game','viewport','GameSurface','HierarchyTab','Project','Console','menu:Dock','InspectorTab','PlayFocus'
    if($name -eq 'stats'){$required+='StatsOverlay'}
    foreach($row in $hits){
        $id,$x,$y,$w,$h=$row.Split([char]9)
        if($id -notin $required){continue}
        if($rects.ContainsKey($id)){throw "Duplicate control: $id"}
        $r=@{x=[int]$x;y=[int]$y;w=[int]$w;h=[int]$h}
        if($r.x -lt 0 -or $r.y -lt 0 -or $r.w -lt 1 -or $r.h -lt 1 -or
           $r.x+$r.w -gt $width -or $r.y+$r.h -gt $height){throw "Outside client: $id"}
        $rects[$id]=$r
    }
    foreach($id in $required){if(!$rects.ContainsKey($id)){throw "Missing $id in $name"}}
    $end=0
    foreach($id in 'HierarchyTab','Project','Console','menu:Dock','InspectorTab'){
        $r=$rects[$id]
        if($r.x -lt $end){throw "Overlapping tab: $id"}
        $end=$r.x+$r.w
    }
    if($width -eq 3840 -and ($rects.HierarchyTab.x -ne 1672 -or $rects.Project.x -ne 2433 -or
       $rects.InspectorTab.x -ne 2984 -or $rects.PlayFocus.x -ne 1035)){throw '2 by 3 reference anchors moved'}
    $labels=@('Project','Console','Triangles: 30')
    if($name -eq 'split'){$labels=$labels[0..1]}else{$labels+='Statistics'}
    foreach($label in $labels){
        if(!($lines -clike "*`t$label")){throw "Missing $language label: $label"}
    }
    return $rects
}
function Check-Ink($path,$rects) {
    $bitmap=[Drawing.Bitmap]::new($path)
    try {
        foreach($id in 'Project','Console'){
            $r=$rects[$id]
            $ink=0
            for($y=$r.y+5;$y -lt $r.y+$r.h-5;$y++){
                for($x=$r.x+32;$x -lt $r.x+$r.w-4;$x++){
                    if($bitmap.GetPixel($x,$y).R -gt 125){$ink++}
                }
            }
            if($ink -lt 35){throw "Missing tab text pixels: $id"}
        }
        if($rects.ContainsKey('StatsOverlay')){
            $r=$rects.StatsOverlay
            # Check both ends of the Workspace.PreviewStats header, outside
            # the centered label. The default dark theme uses HEAD here.
            foreach($x in ($r.x+2),($r.x+$r.w-3)){
                if(($bitmap.GetPixel($x,$r.y+8).ToArgb() -band 0xffffff) -ne 0x1e1e21){
                    throw 'Stats overlay obscured'
                }
            }
        }
    } finally {$bitmap.Dispose()}
}
function Check-Frame($dir,$name,$lines,$hits,$width,$height,$language) {
    if($lines.Count -lt 60 -or $lines[0] -cne ("size`t$width`t$height")){throw "Missing frame: $name"}
    $trace="$dir/$name.tsv"
    [IO.File]::WriteAllLines($trace,$lines)
    [IO.File]::WriteAllLines("$dir/$name.hits.tsv",$hits)
    if($hits.Count -lt 15){throw "Missing hit stack: $name"}
    $split=$name -in 'split','stats'
    if($split){$rects=Check-Split $hits $lines $width $height $name $language}
    if($Render) {
        $image=& "$PSScriptRoot/render-ui-frame.ps1" -Trace $trace -Output "$dir/$name.png" | ConvertFrom-Json
        if($image.width -ne $width -or $image.height -ne $height){throw 'Wrong raster size'}
        if($split){Check-Ink "$dir/$name.png" $rects}
        $report.images++
    }
    $report.frames++
}
function Replay($width,$height){
    $language='en'
    $mode=if($LanguageSwitch -and $width -eq 1920){'switch'}else{'en'}
    $dir="$out/$width-$language"
    foreach($d in 'profile','fixture/src','fixture/assets'){[void][IO.Directory]::CreateDirectory("$dir/$d")}
    $fixture=(Get-Item "$dir/fixture").FullName
    'temporary EditorReplay fixture'|Set-Content -LiteralPath "$fixture/replay-only.txt"
    '{"format":"blackengine.project/1","name":"UI Replay","template":"demo3d","scene":"assets/main.scene","entry":"src/main.wang","graph":"assets/game.graph.json"}'|Set-Content "$fixture/blackengine.project.json"
    '{"format":"be.game/1","title":"UI Replay","speed":1,"palette":0,"width":1920,"height":1080}'|Set-Content "$fixture/game.settings.json"
    '{}'|Set-Content "$fixture/assets/game.graph.json"
    '// read-only fixture, never compiled'|Set-Content "$fixture/src/main.wang"
    Copy-Plain "$root/tests/headless/main.scene" "$fixture/assets/main.scene"
    $log="$dir/replay.log"
    Run-Local "$out/bin/EditorReplay.exe" $dir @($fixture,$width,$height,$mode) $log "$dir/profile"
    $expected=[Collections.Generic.Queue[string]]::new([string[]]@('split','removed','stats','layout','default','columns'))
    $lines=[Collections.Generic.List[string]]::new()
    $hits=[Collections.Generic.List[string]]::new()
    $phase='idle';$name='';$passed=$false
    foreach($line in [IO.File]::ReadLines($log)){
        if($phase -eq 'idle'){
            if($line -cmatch '^@frame ([a-z]+)$'){
                $name=$expected.Dequeue()
                if($name -cne $Matches[1]){throw 'Unexpected frame order'}
                $lines.Clear();$hits.Clear();$phase='trace'
            } elseif($line.StartsWith('@event ')){$report.events++}
            elseif($line -cmatch '^@pass [1-9][0-9]*$'){$passed=$true}
            else{throw "Unexpected replay output in $log"}
        } elseif($phase -eq 'trace'){
            if($line -ceq '@hits'){$phase='hits'}else{$lines.Add($line)}
        } elseif($line -ceq '@end'){
            Check-Frame $dir $name $lines $hits $width $height $language
            $phase='idle'
        }else{$hits.Add($line)}
    }
    if(!$passed -or $phase -ne 'idle' -or $expected.Count){throw "Incomplete replay: $log"}
    if((Get-FileHash "$fixture/assets/main.scene").Hash -ne (Get-FileHash "$root/tests/headless/main.scene").Hash){throw 'Unexpected document mutation'}
    if($width -eq 1920){
        # Cook the exact document reopened by the Editor, not a second fixture.
        $source="$fixture/assets/removed.scene"
        $cooked="$dir/removed.bemesh"
        $hash=(Get-FileHash $source).Hash
        $previousWang=$env:WANG_EXE
        try {
            $env:WANG_EXE=$Wang
            $null=& "$root/../tools/cook-scene.ps1" -Scene $source -OutFile $cooked -Independent -Tint 'B45724'
        } finally {$env:WANG_EXE=$previousWang}
        $bytes=[IO.File]::ReadAllBytes($cooked)
        if($bytes.Length -ne (84+30*3*44) -or (Get-FileHash $source).Hash -cne $hash){throw 'Removed material cook mismatch'}
        $white=0
        for($p=84;$p -lt $bytes.Length;$p+=44){
            if([BitConverter]::ToSingle($bytes,$p+24) -eq 16777215){$white++}
        }
        if($white -ne 18){throw 'Expected six white pyramid faces after removing Material'}
        $report.cooked=$true
    }
    $report.profiles++
}
try {
    if(!$IsWindows -or ![Environment]::Is64BitProcess){throw 'Requires Windows x64'}
    . "$PSScriptRoot/resolve-compiler.ps1"
    $Wang=Resolve-EditorCompiler $Wang
    $app="$out/app"
    & "$PSScriptRoot/stage-canvas.ps1" -Destination $out
    foreach($d in 'app/src','gui/src','profile'){[void][IO.Directory]::CreateDirectory("$out/$d")}
    foreach($file in Get-ChildItem -LiteralPath "$root/src" -File -Filter '*.wang'){
        if($file.Name -notin 'main.wang','Pointer.wang','ViewProjection.wang','LayoutDialog.wang'){Copy-Plain $file.FullName "$app/src/$($file.Name)"}
    }
    Copy-Plain "$root/tests/headless/Replay.wang" "$app/src/main.wang"
    Copy-Plain "$root/tests/headless/ViewProjection.wang" "$app/src/ViewProjection.wang"
    Copy-Plain "$root/tests/headless/Pointer.wang" "$app/src/Pointer.wang"
    Copy-Plain "$root/tests/headless/LayoutDialog.wang" "$app/src/LayoutDialog.wang"
    $guiRoot=Get-BeGuiRoot
    foreach($unit in 'gui','viewport','retained','events','tracks','virtual_list','text_flow','dock',
        'native','dx12_host','metal_host'){
        Copy-Plain "$guiRoot/src/$unit.wang" "$out/gui/src/$unit.wang"
    }
    Copy-Plain "$root/tests/headless/Backend.wang" "$out/gui/src/windows.wang"
    Copy-Plain "$guiRoot/wang.toml" "$out/gui/wang.toml"
    $manifest=Get-Content -Raw -LiteralPath "$root/wang.toml"
    if(($manifest+(Get-Content -Raw "$out/gui/wang.toml")) -match '(?m)^\s*\[build'){throw 'Review lifecycle hooks first'}
    $packages=[IO.Path]::GetRelativePath($app,"$root/../packages").Replace('\','/')
    $manifest=ConvertTo-BeGuiPath -Manifest $manifest -Path '../gui'
    $manifest.Replace('"BlackEngine-Editor"','"EditorReplay"').Replace('../packages/',"$packages/")|Set-Content "$app/wang.toml"
    Push-Location -LiteralPath $app
    try {
        $null=Invoke-BeBuildBin -Wang $Wang -Entry 'src/main.wang' -OutDir "$out/bin" -Root $app -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    } finally { Pop-Location }
    if($Render){Test-Raster}
    Replay 1920 1080
    if($Matrix){Replay 2560 1440;Replay 3840 2088}
    $report.ok=$true
}catch{$report.error=$_.Exception.Message}
$report|ConvertTo-Json -Compress
if(!$report.ok){exit 1}
