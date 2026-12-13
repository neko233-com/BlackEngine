# The interactive binary uses its actual Wang renderer and hidden Win32
# window. Only --verify requests binary evidence; Play never writes files.
param([string]$Exe,[string]$OutputDir,[int]$Kind,[int]$Speed,[int]$Palette,[int]$Width,[int]$Height)
$ErrorActionPreference='Stop'
$work=Split-Path -Parent $Exe
$proc=[Diagnostics.Process]::new()
$start=$proc.StartInfo
$start.FileName=$Exe
$start.WorkingDirectory=$work
$start.ArgumentList.Add('--verify')
$start.WindowStyle='Hidden'
$start.UseShellExecute=$false
$start.CreateNoWindow=$true
$start.RedirectStandardError=$true
$start.RedirectStandardOutput=$true
$stream=[IO.File]::Open("$work/frames.dat",'CreateNew','ReadWrite','None')
$frames=[Collections.Generic.List[object]]::new()
function Save-Frame([string]$Tag,[int]$W,[int]$H) {
    $bytes=[byte[]]::new(4*$W*$H)
    $stream.ReadExactly($bytes,0,$bytes.Length)
    $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    $frames.Add([ordered]@{tag=$Tag;width=$W;height=$H;sha256=$hash})
    $bmp=[Drawing.Bitmap]::new($W,$H,[Drawing.Imaging.PixelFormat]::Format32bppRgb)
    try {
        $rect=[Drawing.Rectangle]::new(0,0,$W,$H)
        $bits=$bmp.LockBits($rect,'WriteOnly',$bmp.PixelFormat)
        try { [Runtime.InteropServices.Marshal]::Copy($bytes,0,$bits.Scan0,$bytes.Length) }
        finally { $bmp.UnlockBits($bits) }
        $colors=[Collections.Generic.HashSet[int]]::new()
        for ($y=0;$y -lt $H -and $colors.Count -lt 8;$y+=[Math]::Max(1,$H -shr 8)) {
            for ($x=0;$x -lt $W;$x+=[Math]::Max(1,$W -shr 8)) {
                $null=$colors.Add($bmp.GetPixel($x,$y).ToArgb())
            }
        }
        if ($colors.Count -lt 8) { throw "Blank or incomplete native frame: $Tag" }
        $bmp.Save("$work/$Tag.png",[Drawing.Imaging.ImageFormat]::Png)
    } finally { $bmp.Dispose() }
    return $hash
}
try {
    if (!$proc.Start()) { throw 'Native game did not start' }
    $err=$proc.StandardError.ReadToEndAsync()
    $copy=$proc.StandardOutput.BaseStream.CopyToAsync($stream)
    if (!$proc.WaitForExit(60000)) {
        $proc.Kill()
        $proc.WaitForExit()
        throw 'Native probe timed out'
    }
    $log=$err.GetAwaiter().GetResult().Trim()
    $null=$copy.GetAwaiter().GetResult()
    $w,$h=if ($Kind -eq 2) { 160,90 } else { 320,240 }
    $status="demo$($Kind)D keyboard=ok score=[1-9]\d* speed=$Speed stepX=\S+ palette=$Palette title=ok nearest=ok raster=$($w)x$h output=$($Width)x$Height "
    if ($proc.ExitCode -or $log -notmatch $status) { throw "Native probe failed ($($proc.ExitCode)): $log" }
    $tags=@('start','display','idle','move','pause','blur','action','restart','palette')
    if ($Kind -eq 2) { $tags+=@('upgrade','chosen') }
    if ($stream.Length -ne 4*($Width*$Height+($tags.Count-1)*$w*$h)) { throw 'Unexpected native readback byte count' }
    $stream.Position=0
    $hashes=@{}
    foreach ($tag in $tags) {
        $hashes[$tag]=if ($tag -eq 'display') { Save-Frame $tag $Width $Height } else { Save-Frame $tag $w $h }
    }
    if ($hashes.move -in $hashes.start,$hashes.idle,$hashes.action -or $hashes.move -ne $hashes.pause -or
        $hashes.move -ne $hashes.blur -or $hashes.start -ne $hashes.restart -or $hashes.start -eq $hashes.palette -or
        ($Kind -eq 2 -and $hashes.upgrade -eq $hashes.chosen)) { throw 'Unexpected frame sequence' }
    [ordered]@{
        native=(Get-FileHash -LiteralPath $Exe).Hash; summary=$log; frames=$frames
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$work/verify.json"
    foreach ($tag in $tags) { [IO.File]::Move("$work/$tag.png","$OutputDir/$tag.png",$true) }
    [IO.File]::Move("$work/verify.json","$OutputDir/verify.json",$true)
    "$log evidence=$OutputDir/verify.json"
} finally {
    $stream.Dispose()
    $proc.Dispose()
}
