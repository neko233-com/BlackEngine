#requires -Version 7.5
# PNG decoding is a Windows build-host task. Wang owns the mip chain and codecs.
param([Parameter(Mandatory)][string]$Source,[Parameter(Mandatory)][string]$Format,[Parameter(Mandatory)][string]$Output)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/guard.ps1"
. "$PSScriptRoot/test-impact.ps1"
$root=Split-Path $PSScriptRoot -Parent

function Write-BeTexturePixels($File,[string]$Path){
    Add-Type -AssemblyName System.Drawing
    $inputStream=$File.OpenRead()
    try{
        $header=[byte[]]::new(26)
        $inputStream.ReadExactly($header)
        if([Convert]::ToHexString($header,0,16) -cne '89504E470D0A1A0A0000000D49484452'){throw 'Expected PNG with IHDR'}
        $width=[Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($header,16))
        $height=[Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($header,20))
        if($width -lt 1 -or $width -gt 8192 -or $height -lt 1 -or $height -gt 8192 -or $header[24] -gt 8){throw 'Expected PNG up to 8192 x 8192, up to 8 bits per channel'}
        $inputStream.Position=0
        $bmp=[Drawing.Bitmap]::new($inputStream)
        try{
            if($bmp.Width -ne $width -or $bmp.Height -ne $height){throw 'PNG dimension mismatch'}
            $data=$bmp.LockBits([Drawing.Rectangle]::new(0,0,$width,$height),
                [Drawing.Imaging.ImageLockMode]::ReadOnly,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
            try {
                $raw=[IO.File]::Open($Path,'CreateNew','Write','None')
                try {
                    $row=[byte[]]::new(4*$width)
                    for($y=0;$y -lt $height;$y++){
                        [Runtime.InteropServices.Marshal]::Copy([IntPtr]::Add($data.Scan0,$y*$data.Stride),$row,0,$row.Length)
                        $raw.Write($row)
                    }
                } finally { $raw.Dispose() }
            } finally { $bmp.UnlockBits($data) }
        } finally { $bmp.Dispose() }
        return $width,$height
    } finally { $inputStream.Dispose() }
}

function Test-BePackedTexture([string]$Path,$Result,[int]$Width,[int]$Height,[string]$Codec){
    $gl=@{astc=0x93B0;etc2=0x9274;bc7=0x8E8C}
    $size=if($Codec -eq 'etc2'){8}else{16}
    $file=[IO.File]::OpenRead($Path)
    try {
        $h=[byte[]]::new(64)
        $file.ReadExactly($h)
        if([Convert]::ToHexString($h,0,16) -cne 'AB4B5458203131BB0D0A1A0A01020304' -or
           [BitConverter]::ToUInt32($h,28) -ne $gl[$Codec] -or
           [BitConverter]::ToUInt32($h,36) -ne $Width -or [BitConverter]::ToUInt32($h,40) -ne $Height -or
           [BitConverter]::ToUInt32($h,52) -ne 1 -or $Result.format -cne $Codec -or
           $Result.width -ne $Width -or $Result.height -ne $Height -or $Result.bytes -ne $file.Length){
            throw 'KTX header mismatch'
        }
        $file.Position+= [BitConverter]::ToUInt32($h,60)
        $levels=0
        $len=[byte[]]::new(4)
        while($true){
            $file.ReadExactly($len)
            $expected=[math]::Ceiling($Width/4)*[math]::Ceiling($Height/4)*$size
            if([BitConverter]::ToUInt32($len,0) -ne $expected){throw "Wrong KTX mip size at level $levels"}
            $file.Position+=$expected
            $levels++
            if($Width -eq 1 -and $Height -eq 1){break}
            $Width=[math]::Max(1,($Width -shr 1))
            $Height=[math]::Max(1,($Height -shr 1))
        }
        if($levels -ne $Result.levels -or $levels -ne [BitConverter]::ToUInt32($h,56) -or
           $file.Position -ne $file.Length){throw 'Incomplete KTX mip chain'}
    }finally{$file.Dispose()}
}

$run=$null
try {
    if($Format -cnotin 'astc','etc2','bc7'){throw 'Expected astc, etc2 or bc7'}
    $png=Get-Item -LiteralPath $Source
    if($png -isnot [IO.FileInfo] -or $png.LinkType -or $png.Extension -ine '.png'){throw 'Expected a PNG file'}
    $dest=[IO.Path]::GetFullPath($Output,$PWD.Path)
    if([IO.Path]::GetExtension($dest) -ine '.ktx' -or [IO.Path]::Exists($dest) -or
       ![IO.Directory]::Exists([IO.Path]::GetDirectoryName($dest))){throw 'Expected a new .ktx file in an existing folder'}
    $compiler=Get-Wang
    $run=New-BeRunCache
    $base=$run.FullName
    $w,$h=Write-BeTexturePixels $png "$base/input.bgra"
    $entry='src/tools/TexturePack.wang'
    $queue=[Collections.Generic.Queue[string]]::new()
    $queue.Enqueue($entry)
    while($queue.Count){
        $path=$queue.Dequeue()
        if([IO.File]::Exists("$base/$path")){continue}
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$base/$path"))
        [IO.File]::Copy("$root/$path","$base/$path")
        foreach($dep in Get-BeImports $base $path){$queue.Enqueue($dep)}
    }
    [IO.File]::Copy("$root/wang.toml","$base/wang.toml")
    Push-Location $base
    try{
        Invoke-BeBuildBin -Wang $compiler -Entry $entry -OutDir 'bin' -Root $base -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 | Out-Null
        $exe=@(Get-ChildItem ./bin -File -Filter '*.exe')
        if($exe.Count -ne 1){throw 'Texture tool build incomplete'}
        $result=Invoke-BeProcess $exe[0].FullName @($Format,"$w","$h") 240 | ConvertFrom-Json
        if(!$result.ok){throw $result.reason}
        $ktx="$base/result.ktx"
        Test-BePackedTexture $ktx $result $w $h $Format
        $hash=(Get-FileHash -LiteralPath $ktx).Hash.ToLowerInvariant()
        [IO.File]::Move($ktx,$dest,$false)
        $result|Add-Member -NotePropertyMembers @{output=$dest;sha256=$hash}
        $result|ConvertTo-Json -Compress
    }finally{Pop-Location}
}catch{
    [ordered]@{ok=$false;reason=$_.Exception.Message}|ConvertTo-Json -Compress
    exit 1
}finally{if($run){Close-BeRunCache $run}}
