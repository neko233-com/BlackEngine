#requires -Version 7.7
# Same ordered commands for a human-readable report and JSON Lines.
param(
    [ValidateSet('material','model','animation')][string]$Mode='material',
    [string]$Model,
    [string]$Clip,
    [string[]]$Commands=@(),
    [switch]$JsonLines
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
$Mode=$Mode.ToLowerInvariant()
if($Commands.Count -gt 256){throw 'Maximum 256 preview commands'}
if($Mode -ne 'material'){
    if(!$Model){throw 'Specify an OBJ file after model'}
    $mesh=Get-Item -LiteralPath $Model
    if($mesh.PSIsContainer -or $mesh.LinkType -or $mesh.Extension -ine '.obj' -or ($mesh.Length -lt 1 -or $mesh.Length -gt 4MB)){
        throw 'Expected a regular OBJ file of at most 4 MiB'
    }
}elseif($Model){throw 'The material evaluator takes no mesh argument'}
$prefix='pwsh -NoProfile -File ./tools/be.ps1 preview '+$Mode
if($Mode -ne 'material'){
    $prefix+=" '"+($mesh.FullName -replace "['\u2018\u2019\u201a\u201b]",'$0$0')+"'"
}
if($Mode -eq 'animation'){
    if(!$Clip){throw 'Specify a .clip file after the OBJ'}
    $motion=Get-Item -LiteralPath $Clip
    if($motion.PSIsContainer -or $motion.LinkType -or $motion.Extension -ine '.clip' -or $motion.Length -lt 1 -or $motion.Length -gt 32KB){
        throw 'Expected a regular motion file of at most 32 KiB'
    }
    $prefix+=" '"+($motion.FullName -replace "['\u2018\u2019\u201a\u201b]",'$0$0')+"'"
}elseif($Clip){throw 'Only animation accepts a motion file'}
if(!$Commands.Count){
    $Commands=@(foreach($t in 0..15){'seek='+($t*250);'capture'})
}elseif($Commands[-1] -cne 'capture'){$Commands+='capture'}
if($Commands.Count -gt 256 -or @($Commands -ceq 'capture').Count -gt 48){throw 'Preview limit exceeded'}
foreach($c in $Commands){
    if($c -cnotmatch '\A(?:capture|auto|color=[a-fA-F0-9]{6}|(?:seek|step|bloom|saturation|fov|roughness|metallic)=[0-9]{1,6})\z'){
        throw "Invalid preview token: $c"
    }
}
$run=New-BeRunCache
try {
    $base=$run.FullName
    $wang=Get-Wang
    if($Mode -eq 'animation'){Copy-Item -LiteralPath $motion.FullName -Destination "$base/motion.clip"}
    if($Mode -ne 'material'){Copy-Item -LiteralPath $mesh.FullName -Destination "$base/preview.obj"}
    Push-Location -LiteralPath $root
    try {
        Invoke-BeProcess $wang @('build-bin','src/tools/preview_cli.wang','--backend','native','--no-plugins','-o',"$base/bin") 240 | Out-Null
    } finally {Pop-Location}
    Push-Location -LiteralPath $base
    try {
        $argv=@('--preview',$Mode)+$Commands
        # Never treat a native panic as JSON or publish a partial stream.
        $stderr="$base/render.err"
        try {
            $lines=@(Invoke-BeProcess "$base/bin/blackengine.exe" $argv 180 -ErrorFile $stderr)
        }catch{
            if(Test-Path -LiteralPath $stderr){
                $detail=Get-Content -LiteralPath $stderr -TotalCount 8
                if($detail){throw "Preview failed. $($detail -join ' ')"}
            }
            throw
        }
        $frames=@($lines | ForEach-Object {
            $frame=ConvertFrom-Json -InputObject $_ -AsHashtable
            if($frame.file -cnotmatch '^frame-[0-9]+\.png$' -or $frame.hash -isnot [string] -or $frame.hash -cnotmatch '^-?[0-9]+$'){
                throw 'Unexpected frame metadata'
            }
            $command=$prefix+" seek=$($frame.time_ms) fov=$($frame.fov) bloom=$($frame.bloom) saturation=$($frame.saturation) color=$($frame.color)"
            if($Mode -eq 'material'){$command+=" roughness=$($frame.roughness) metallic=$($frame.metallic)"}
            $frame.command=$command+' capture'
            $frame
        })
    } finally {Pop-Location}
    if($frames.Count -ne @($Commands -ceq 'capture').Count){throw 'Incomplete frame collection'}
    $data=[ordered]@{mode=$Mode;frames=$frames;renderer='software';schema='blackengine.preview/1'}
    if($Mode -ne 'material'){$data.sourceSha256=(Get-FileHash -LiteralPath "$base/preview.obj").Hash}
    if($Mode -eq 'animation'){$data.clipSha256=(Get-FileHash -LiteralPath "$base/motion.clip").Hash}
    $json=$data | ConvertTo-Json -Depth 6 -Compress -EscapeHandling EscapeHtml
    $template=[IO.File]::ReadAllText("$root/tools/preview-report.html")
    $html=$template.Replace('__BE_DATA__',$json)
    $id=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($html))).Substring(0,24)
    $folder=$root
    foreach($part in 'build','previews',$id){
        $d=[IO.Directory]::CreateDirectory((Join-Path $folder $part))
        if($d.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unsafe preview output directory'}
        $folder=$d.FullName
    }
    # Content-addressed reports are reusable. Never overwrite a user edit.
    [IO.File]::WriteAllText("$base/report.json",$json)
    [IO.File]::WriteAllText("$base/index.html",$html)
    $files=@()
    for($i=0;$i -lt $frames.Count;$i++){
        if($frames[$i].file -cne "frame-$i.png"){throw 'Unexpected frame order'}
        $png=[IO.File]::ReadAllBytes("$base/frame-$i.png")
        if($png.Length -lt 48 -or [Convert]::ToHexString($png,0,8) -cne '89504E470D0A1A0A'){throw 'Invalid PNG'}
        $files+="frame-$i.png"
    }
    foreach($file in $files+@('report.json','index.html')){
        $dest=Join-Path $folder $file
        if([IO.File]::Exists($dest)){
            if((Get-Item -LiteralPath $dest).LinkType -or (Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath "$base/$file").Hash){throw "Conflicting output: $dest"}
        }else{[IO.File]::Copy("$base/$file",$dest,$false)}
    }
    if($JsonLines){
        foreach($frame in $frames){
            $frame.path=Join-Path $folder $frame.file
            $frame.report=Join-Path $folder 'report.json'
            $frame.schema=$data.schema
            if($Mode -ne 'material'){$frame.sourceSha256=$data.sourceSha256}
            if($Mode -eq 'animation'){$frame.clipSha256=$data.clipSha256}
            $frame.renderer=$data.renderer
            $frame.mode=$data.mode
            $frame | ConvertTo-Json -Depth 4 -Compress
        }
    }else{
        "Preview  $Mode  |  $($frames.Count) frames  |  software"
        Join-Path $folder 'index.html'
        Join-Path $folder 'report.json'
    }
} finally {Close-BeRunCache $run}
