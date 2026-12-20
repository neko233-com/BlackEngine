#requires -Version 7.5
# Keep both native output and diagnostics inside one leased run. The caller
# receives one JSON record, including when the native check returns nonzero.
param([string[]]$Commands=@())
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$WarningPreference='SilentlyContinue'
$root=Split-Path -Parent $PSScriptRoot
$schema='blackengine.canvas-gl-check/1'
$stage='arguments'
$run=$null
$report=$null
$code=1

function Get-CanvasPath([string]$Name,[string]$Extension){
    # Reject device/UNC, drive-relative paths and streams before normalization.
    if(!$Name -or $Name -match '^[\\/]' -or $Name -match '^[a-z]:($|[^\\/])' -or
       ($Name -replace '^[a-z]:[\\/]','') -match '[:<>"|?*\x00-\x1f]'){
        throw 'Use a local file path without streams or device names'
    }
    $full=[IO.Path]::GetFullPath($Name,$PWD.Path)
    if($full -notmatch '^[a-z]:\\[^:]+$' -or [IO.Path]::GetExtension($full) -ine $Extension){
        throw "Expected a local $Extension path"
    }
    $base=[IO.Path]::GetPathRoot($full)
    if([IO.DriveInfo]::new($base).DriveType -eq 'Network'){throw 'Network paths are not supported'}
    $parts=$full.Substring($base.Length).Split('\')
    for($i=0;$i -lt $parts.Length;$i++){
        $part=$parts[$i]
        if(!$part -or $part -match '[ .]$|^(con|aux|nul|prn|com[0-9¹²³]|lpt[0-9¹²³]|conin\$|conout\$) *(?:\.|$)'){
            throw 'Invalid Windows file name'
        }
        if($i -eq $parts.Length-1){break}
        $base=[IO.Path]::Combine($base,$part)
        $dir=[IO.DirectoryInfo]::new($base)
        if(!$dir.Exists -or $dir.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)){
            throw 'Provide an existing parent directory without links'
        }
    }
    return $full
}

function Get-CanvasFile([string]$Path,[long]$Limit){
    $file=Get-Item -LiteralPath $Path -Force
    if($file -isnot [IO.FileInfo] -or $file.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint) -or
       $file.LinkType -or $file.Length -lt 1 -or $file.Length -gt $Limit){
        throw "Expected a regular unlinked file of 1..$Limit bytes"
    }
    return $file
}

function Get-NewCanvasPng([string]$Name){
    $full=Get-CanvasPath $Name '.png'
    if([IO.Path]::Exists($full)){throw 'Output already exists, provide a new PNG path'}
    return $full
}

function Assert-CanvasPng([string]$Path,$Data){
    $file=Get-CanvasFile (Get-CanvasPath $Path '.png') 2MB
    $bytes=[IO.File]::ReadAllBytes($file.FullName)
    if($bytes.Length -lt 57 -or [Convert]::ToHexString($bytes,0,16) -cne '89504E470D0A1A0A0000000D49484452' -or
       [Convert]::ToHexString($bytes,$bytes.Length-12,12) -cne '0000000049454E44AE426082' -or
       [Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($bytes,16)) -ne $Data.width -or
       [Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($bytes,20)) -ne $Data.height -or
       $bytes[24] -ne 8 -or $bytes[25] -ne 2){
        throw 'Invalid or incomplete hardware PNG'
    }
}

try{
    . "$PSScriptRoot/guard.ps1"
    $usage='Usage: be cui canvas-gpu INPUT.canvas NEW.png [tick=N] [verify]'
    if($Commands.Count -lt 2 -or $Commands.Count -gt 4){throw $usage}
    $tick='0'
    $verify=$Commands.Count -gt 2 -and $Commands[-1] -ceq 'verify'
    $length=$Commands.Count-[int]$verify
    if($length -gt 2){
        if($length -ne 3 -or $Commands[2] -cnotmatch '\Atick=(0|[1-9][0-9]{0,9})\z' -or [long]$Matches[1] -gt 2147483647){throw $usage}
        $tick=$Matches[1]
    }
    if(!$IsWindows -or ![Environment]::Is64BitProcess){throw 'Canvas GPU requires Windows x64 with hardware OpenGL 4.3'}
    $stage='paths'
    $source=Get-CanvasPath $Commands[0] '.canvas'
    $target=Get-NewCanvasPng $Commands[1]
    $null=Get-CanvasFile $source 32768
    $stage='stage'
    $run=New-BeRunCache
    $base=$run.FullName
    $reader=[IO.File]::Open($source,'Open','Read','Read')
    try{
        if($reader.Length -lt 1 -or $reader.Length -gt 32768){throw 'Canvas must contain 1..32768 bytes'}
        $writer=[IO.File]::Open("$base/input.canvas",'CreateNew','Write','None')
        try{$reader.CopyTo($writer)}finally{$writer.Dispose()}
    }finally{$reader.Dispose()}

    $stage='build'
    $wang=Get-Wang
    Push-Location -LiteralPath $root
    try{
        Invoke-BeBuildBin -Wang $wang -Entry 'src/tools/CanvasGlCheck.wang' -OutDir "$base/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 | Out-Null
    }finally{Pop-Location}

    $stage='hardware'
    $mode=if($verify){'verify'}else{'asset-only'}
    $argv=@('input.canvas','result.png',$mode,$tick)
    $lines=[Collections.Generic.List[string]]::new()
    $failed=$false
    Push-Location -LiteralPath $base
    try{
        try{
            Invoke-BeProcess "$base/bin/blackengine.exe" $argv 120 -ErrorFile "$base/gl.err" |
                ForEach-Object {$lines.Add([string]$_)}
        }catch{
            if(!$lines.Count){throw}
            $failed=$true
        }
    }finally{Pop-Location}
    if($lines.Count -ne 1){throw 'Expected one canvas GPU report'}
    $data=ConvertFrom-Json -InputObject $lines[0] -AsHashtable -Depth 12 -DateKind String
    if($data.schema -cne $schema -or $data.ok -isnot [bool]){throw 'Invalid canvas GPU report'}
    if($data.Contains('asset')){$data.asset.source=$source}
    $data.Remove('png')
    if(!$data.ok){
        $report=$data
        $report.stage=$stage
    }else{
        if($failed){throw 'Hardware process exited after reporting success'}
        $asset=$data.asset
        if(!$asset.closed -or !$asset.renderer -or $asset.frames -ne 1 -or $asset.readbacks -ne 1 -or
           $asset.mismatch_pixels -ne 0 -or $asset.max_channel_error -ne 0 -or
           $asset.frame_hash -ne $asset.cpu_hash -or $asset.pixels -ne $asset.width*$asset.height -or
           $data.Contains('synthetic') -ne $verify){
            throw 'Missing or inconsistent hardware evidence'
        }
        if($verify){
            $checks=$data.synthetic
            if(!$checks.closed -or $checks.layers.Count -ne 3 -or $checks.frames -ne 5 -or
               $checks.readbacks -ne 5 -or $checks.ascii_glyphs -ne 95){
                throw 'Missing synthetic layer evidence'
            }
            $calls=3,3,1
            for($i=0;$i -lt $calls.Count;$i++){
                $layer=$checks.layers[$i]
                if($layer.draw_calls -ne $calls[$i] -or $layer.mismatch_pixels -ne 0 -or $layer.frame_hash -ne $layer.cpu_hash){
                    throw 'Synthetic layer verification failed'
                }
            }
        }
        $stage='publish'
        $png=Join-Path $base 'result.png'
        Assert-CanvasPng $png $asset
        $target=Get-NewCanvasPng $target
        [IO.File]::Copy($png,$target,$false)
        $data.png=$target
        $report=$data
        $code=0
    }
}catch{
    $message=$_.Exception.Message
    if($message -match '(?i)be-guard|\.wang-tmp|run-[0-9a-f]{32}'){
        $message="Canvas GPU $stage failed"
    }
    if($stage -eq 'hardware'){$message="Hardware OpenGL 4.3 check failed. $message"}
    $report=[ordered]@{schema=$schema;ok=$false;stage=$stage;error=$message}
}finally{
    if($null -ne $run){
        try{
            $WarningPreference='Continue'
            $cleanup=@(Close-BeRunCache $run 3>&1)
            if($cleanup.Count){$report.cleanup='deferred'}
        }catch{$report.cleanup='deferred'}
    }
}
ConvertTo-Json -InputObject $report -Depth 12 -Compress
exit $code
