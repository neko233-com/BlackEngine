#requires -Version 7.7
param(
    [string]$Engine="$PSScriptRoot/..",
    [string]$Wang=$env:WANG_EXE,
    [ValidateSet('demo2d','demo3d','all')][string]$Id='all',
    [switch]$Tools,
    [switch]$Live,
    [switch]$Models
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$prior=$env:WANG_EXE
$env:WANG_EXE=$Wang
Push-Location -LiteralPath $PSScriptRoot
function Assert-Exit([int]$Expected=0) {
    if ($LASTEXITCODE -ne $Expected) { throw "Expected exit $Expected, got $LASTEXITCODE" }
}
try {
    & "$PSScriptRoot/build.ps1" -Wang $Wang
    $exe=(Get-Item dist/BlackEngine-Editor.exe).FullName
    Invoke-BeProcess $Wang @('test','tests','--strict','-j','4') 900
    Invoke-BeProcess $Wang @('test','tests','--strict','-j','4','--native') 900
    $session=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/verify-$([guid]::NewGuid().ToString('N'))").FullName
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Ui.wang' -OutDir "$session/bin" -Root $PSScriptRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Add-Type -AssemblyName System.Drawing
    foreach ($demo in 'demo2d','demo3d') {
        if ($Id -notin 'all',$demo) {continue}
        $out=[IO.Directory]::CreateDirectory("$session/$demo").FullName
        $project="$out/星海 $demo"
        $preset=if ($Models -and $demo -eq 'demo3d') {'models'} else {'behavior'}
        & "$Engine/tools/templates.ps1" -Action Create -Id $demo -Project $project -ScenePreset $preset
        Assert-Exit
        if ($Models -and $preset -eq 'behavior') {
            Copy-Item -LiteralPath "$Engine/assets/models.scene.json" -Destination "$project/assets/main.scene"
            Copy-Item -LiteralPath "$Engine/assets/models" -Destination "$project/assets" -Recurse
        }
        [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
        $row=& $exe --project $project --inspect scene --node 1 | ConvertFrom-Json
        Assert-Exit
        $path="$project/assets/main.scene"
        if ((Get-FileHash -LiteralPath $path).Hash -ne $row.revision) { throw 'Inspect SHA mismatch' }
        $source=[IO.File]::ReadAllText($path)
        $rgb=if ($Models) {'FF6247'} else {'F45B40'}
        if ($Models) {
            if ($row.value.mesh -cne 'models/orbit.glb' -or $row.value.meshIndex -ne 4) {throw 'GLB selection lost'}
            $fixed=@('game.graph.json','night.scene.json','models/orbit.glb','models/lunar.glb')
            $before=@($fixed | ForEach-Object { (Get-FileHash -LiteralPath "$project/assets/$_").Hash })
            if ($demo -eq 'demo3d') {
                New-Item -ItemType Junction -Path "$project/assets/link" -Target "$project/assets/models" | Out-Null
                foreach ($bad in @($source.Replace('"meshIndex":4','"meshIndex":8'), $source.Replace('models/orbit.glb','../escape.glb'), $source.Replace('orbit.glb','missing.glb'), $source.Replace('models/orbit.glb','link/orbit.glb'))) {
                    [IO.File]::WriteAllText($path,$bad)
                    & $exe --project $project --patch scene --node 1 --expect (Get-FileHash -LiteralPath $path).Hash.ToLowerInvariant() --yaw 0.5 | Out-Host
                    Assert-Exit 2
                    if ($bad -cne [IO.File]::ReadAllText($path)){throw 'Invalid project modified'}
                }
                [IO.File]::WriteAllText($path,$source)
                $model="$project/assets/models/orbit.glb"
                $bytes=[IO.File]::ReadAllBytes($model)
                $metadataLength=[BitConverter]::ToUInt32($bytes,12)
                $metadata=[Text.Encoding]::ASCII.GetString($bytes,20,$metadataLength)
                $glb=$metadata | ConvertFrom-Json
                $indexStart=$glb.bufferViews[$glb.accessors[$glb.meshes[0].primitives[0].indices].bufferView].byteOffset
                foreach ($offset in @(0,12,(28+$metadataLength),(28+$metadataLength+$indexStart))) {
                    $damaged=$bytes.Clone()
                    [Array]::Fill[byte]($damaged,255,$offset,4)
                    [IO.File]::WriteAllBytes($model,$damaged)
                    & $exe --project $project --inspect scene --node 1 | Out-Host
                    Assert-Exit 2
                }
                $length=$glb.bufferViews[0].byteLength
                $badSpan=$metadata.Replace('"byteLength":'+$length,'"byteLength":'+($length-4))
                if ($badSpan -ceq $metadata -or $badSpan.Length -ne $metadataLength){ throw 'Missing span fixture' }
                $damaged=$bytes.Clone()
                [Text.Encoding]::ASCII.GetBytes($badSpan).CopyTo($damaged,20)
                [IO.File]::WriteAllBytes($model,$damaged)
                & $exe --project $project --inspect scene --node 1 | Out-Host
                Assert-Exit 2
                [IO.File]::WriteAllBytes($model,$bytes)
                "Rejected escaping/linked/missing references, invalid meshIndex, damaged header/chunk, invalid span, NaN and invalid indices"
                Copy-Item -LiteralPath "$project/assets/night.scene.json" -Destination $path
                & $exe --project $project --smoke $out | Out-Host
                Assert-Exit
                Move-Item -LiteralPath "$out/scene.bmp" -Destination "$out/night.bmp"
                [IO.File]::WriteAllText($path,$source)
            }
        }
        & $exe --project $project --patch scene --node 1 --expect $row.revision --rgb '7C55DD' | Out-Host
        Assert-Exit
        if ([IO.File]::ReadAllText($path) -cne $source.Replace('"rgb":"'+$rgb+'"','"rgb":"7C55DD"')) { throw 'Changed unrelated bytes' }
        & $exe --project $project --patch scene --node 1 --expect $row.revision --rgb 'FF3399' | Out-Host
        Assert-Exit 3
        $next=& $exe --project $project --inspect scene --node 1 | ConvertFrom-Json
        if ($next.value.rgb -cne '7C55DD'){throw 'Overwrote a stale edit'}
        & $exe --project $project --patch scene --node 1 --expect $next.revision --scale '1,-2,3' | Out-Host
        Assert-Exit 2
        & $exe --project $project --patch scene --node 1 --expect $next.revision --rgb $rgb | Out-Host
        Assert-Exit
        & "$Engine/tools/read-scene.ps1" -Scene $path | Out-Null
        $game=& $exe --project $project --inspect game | ConvertFrom-Json
        Assert-Exit
        $title="星海 $demo $([guid]::NewGuid().ToString('N').Substring(0,6))"
        $updated=& $exe --project $project --patch game --expect $game.revision --title $title --device xiaomi-pad-6 --orientation portrait | ConvertFrom-Json
        Assert-Exit
        if ($updated.value.width -ne 1800 -or $updated.value.height -ne 2880 -or $updated.value.title -cne $title) {throw 'Tablet selection failed'}
        & $exe --project $project --patch game --expect $updated.revision --width 1920 --height 1080 | Out-Host
        Assert-Exit
        $argv=@($project,$Engine,$out)
        if ($Models) { $argv+='models' }
        elseif ($Tools -or $Live) { $argv+='tools' }
        if ($Live) { $argv+='live' }
        & "$session/bin/BlackEngine-Editor.exe" @argv | Tee-Object -FilePath "$out/events.log"
        Assert-Exit
        if (!(Select-String -Path "$out/events.log" -SimpleMatch 'Editor smoke PASS')) {throw 'Smoke did not finish'}
        if ($Models) {
            $after=@($fixed | ForEach-Object { (Get-FileHash -LiteralPath "$project/assets/$_").Hash })
            if (($before -join ',') -ne ($after -join ',') -or $row.revision -ne (Get-FileHash -LiteralPath $path).Hash) {throw 'Unexpected dependency edit'}
            $first=[Drawing.Bitmap]::new("$out/scene.bmp")
            try {
                foreach ($label in 'edit','orbit'){
                    $view=[Drawing.Bitmap]::new("$out/$label.bmp")
                    try {
                        $delta=0
                        for($y=140;$y -lt 560;$y+=2){
                            for($x=320;$x -lt 1024;$x+=2){if($first.GetPixel($x,$y) -ne $view.GetPixel($x,$y)){$delta++}}
                        }
                        if ($delta -lt 100) {throw "No GPU viewport change: $label"}
                        "Viewport $label changed $delta sampled pixels"
                    } finally {$view.Dispose()}
                }
            } finally {$first.Dispose()}
        }
        foreach ($shot in Get-ChildItem "$out/*.bmp") {
            $bmp=[Drawing.Bitmap]::new($shot.FullName)
            try {
                $colors=[Collections.Generic.HashSet[int]]::new()
                for($y=0;$y -lt $bmp.Height;$y+=4){
                    for($x=0;$x -lt $bmp.Width;$x+=4){[void]$colors.Add($bmp.GetPixel($x,$y).ToArgb())}
                }
                if ($colors.Count -lt 20) {throw "Blank frame $shot"}
                $bmp.Save("$out/$($shot.BaseName).png",[Drawing.Imaging.ImageFormat]::Png)
            } finally {$bmp.Dispose()}
        }
        "Verified $demo : $out"
    }
} finally {
    Pop-Location
    $env:WANG_EXE=$prior
}
