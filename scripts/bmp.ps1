#requires -Version 7.5
# Cross-platform-ish BMP reader for wang-gui capture evidence. No System.Drawing
# dependency: PowerShell 7 on macOS/Linux cannot initialize GDI+ bitmaps.

function Read-BeBmpInfo {
    param([string]$Path)
    $bytes=[IO.File]::ReadAllBytes($Path)
    if($bytes.Length -lt 54 -or $bytes[0] -ne 66 -or $bytes[1] -ne 77){throw "Not a BMP file: $Path"}
    $offset=[BitConverter]::ToInt32($bytes,10)
    $width=[BitConverter]::ToInt32($bytes,18)
    $rawHeight=[BitConverter]::ToInt32($bytes,22)
    $bpp=[BitConverter]::ToInt16($bytes,28)
    if($bpp -ne 32 -and $bpp -ne 24){throw "Unsupported BMP bit depth ${bpp}: $Path"}
    $topDown=$rawHeight -lt 0
    $height=if($topDown){-$rawHeight}else{$rawHeight}
    if($width -le 0 -or $height -le 0){throw "Invalid BMP dimensions ${width}x${height}: $Path"}
    $stride=[int]([Math]::Floor(($width*$bpp+31)/32)*4)
    return [pscustomobject]@{Path=$Path;Bytes=$bytes;Width=$width;Height=$height;Offset=$offset;Stride=$stride;Bpp=$bpp;TopDown=$topDown}
}

function Get-BeBmpPixel {
    param($Info,[int]$X,[int]$Y)
    if($X -lt 0 -or $Y -lt 0 -or $X -ge $Info.Width -or $Y -ge $Info.Height){throw "Pixel out of bounds ($X,$Y) for $($Info.Path)"}
    $row=if($Info.TopDown){$Y}else{$Info.Height-1-$Y}
    $p=$Info.Offset+$row*$Info.Stride+$X*($Info.Bpp/8)
    $b=$Info.Bytes[$p];$g=$Info.Bytes[$p+1];$r=$Info.Bytes[$p+2]
    return [int](([int]$r)*65536+([int]$g)*256+[int]$b)
}

function Get-BeBmpSampleColors {
    param($Info,[int]$Step=3)
    $set=[Collections.Generic.HashSet[int]]::new()
    for($y=0;$y -lt $Info.Height;$y+=$Step){
        for($x=0;$x -lt $Info.Width;$x+=$Step){[void]$set.Add((Get-BeBmpPixel $Info $x $y))}
    }
    return $set.Count
}

function Convert-BeBmpToPng {
    param([string]$Bmp,[string]$Png)
    if($IsWindows){
        try{
            Add-Type -AssemblyName System.Drawing
            $img=[Drawing.Bitmap]::new($Bmp)
            try{$img.Save($Png,[Drawing.Imaging.ImageFormat]::Png);return $true}finally{$img.Dispose()}
        }catch{return $false}
    }
    if($IsMacOS -and (Get-Command sips -ErrorAction SilentlyContinue)){
        $null=& sips -s format png $Bmp --out $Png 2>&1
        if($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $Png)){return $true}
    }
    if($IsLinux){
        foreach($tool in 'magick','convert'){
            $cmd=Get-Command $tool -ErrorAction SilentlyContinue
            if($cmd){
                $null=& $cmd.Source $Bmp $Png 2>&1
                if($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $Png)){return $true}
            }
        }
    }
    return $false
}
