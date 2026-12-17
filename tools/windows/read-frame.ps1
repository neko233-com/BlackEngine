# Shared hidden HWND transport and GPU pixel/state evidence for Windows game probes.
function Read-Frame([string]$Tag, [byte]$Command = 43, [long]$ElapsedNs=-1, [byte]$VirtualKey=0, [switch]$Press,[switch]$Png,
                    [ValidateSet('Move','Down','Up')][string]$Pointer,$X,$Y) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $point = $PSBoundParameters.ContainsKey('Pointer')
    if ($point) {
        foreach ($other in 'Command','ElapsedNs','VirtualKey','Press') {
            if ($PSBoundParameters.ContainsKey($other)) { throw "Pointer cannot be combined with $other" }
        }
        # Accept only integer pixel coordinates. Casting a float to [int]
        # would silently round it, potentially selecting another control.
        if (!$PSBoundParameters.ContainsKey('X') -or !$PSBoundParameters.ContainsKey('Y') -or
            [string]$X -cnotmatch '\A[0-9]{1,5}\z' -or [string]$Y -cnotmatch '\A[0-9]{1,5}\z' -or
            [int]$X -ge $frameWidth -or [int]$Y -ge $frameHeight -or [int]$X -gt 32767 -or [int]$Y -gt 32767) {
            throw 'Pointer requires integer X and Y inside the client area'
        }
        $phase = @{Move=0;Down=1;Up=2}[$Pointer]
        $packet = [byte[]]@(77,$phase,([int]$X -band 255),([int]$X -shr 8),([int]$Y -band 255),([int]$Y -shr 8))
        $pipe = $proc.StandardInput.BaseStream
        $pipe.Write($packet,0,$packet.Length)
        $pipe.Flush()
    } elseif ($Command -eq 77 -or $PSBoundParameters.ContainsKey('X') -or $PSBoundParameters.ContainsKey('Y')) {
        throw 'Use -Pointer Move|Down|Up -X N -Y N for a pointer command'
    }
    if ($ElapsedNs -ge 0) { $Command=84 }
    if ($VirtualKey) { $Command=75 }
    if (!$point -and $Command) {
        $pipe=$proc.StandardInput.BaseStream
        $pipe.WriteByte($Command)
        if ($VirtualKey) { $pipe.Write([byte[]]@($VirtualKey,[byte]$Press.IsPresent),0,2) }
        if ($ElapsedNs -ge 0) { $pipe.Write([BitConverter]::GetBytes($ElapsedNs),0,8) }
        $pipe.Flush()
    }
    $read = $proc.StandardOutput.BaseStream.ReadExactlyAsync($frame,0,$frame.Length,[Threading.CancellationToken]::None)
    if (-not $read.AsTask().Wait(60000)) { throw "Player timed out: $Tag" }
    $watch.Stop()
    $proc.Refresh()
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($frame))
    $metrics.Add([ordered]@{ tag=$Tag; pid=$proc.Id; ms=$watch.ElapsedMilliseconds; privateBytes=$proc.PrivateMemorySize64; sha256=$hash })
    if ($point) { $metrics[-1].pointer=[ordered]@{phase=$phase;x=[int]$X;y=[int]$Y} }
    if ($Png -or $Tag -in 'base','neutral','updated','scene','cooked','texture','texture-reset','texture-offline-restart',
        'behavior-main','behavior-primary','behavior-night','behavior-cold','behavior-secondary','behavior-timeout',
        'model-tick','model-primary','model-night','model-offline','model-geometry','model-restore',
        'game-move','game-control','game-pickup','game-night','game-reset','game-camera','game-offline','game-animate',
        'sprites-move','sprites-night','sprites-battle','sprites-upgrade','sprites-choice','sprites-offline','sprites-reset',
        'tune-day','tune-night','tune-offline','tune-reset',
        'bundle-v1','bundle-v2','bundle-offline','bundle-rollback','authored-control',
        'graph-quiet','graph-offline','graph-default-v1','graph-default-v2',
        'layers-main','layers-night','layers-offline','layers-animated','layers-mask','layers-64') {
        $bmp = [Drawing.Bitmap]::new($frameWidth,$frameHeight,[Drawing.Imaging.PixelFormat]::Format32bppRgb)
        try {
            $lock = $bmp.LockBits([Drawing.Rectangle]::new(0,0,$frameWidth,$frameHeight),'WriteOnly',$bmp.PixelFormat)
            try { [Runtime.InteropServices.Marshal]::Copy($frame,0,$lock.Scan0,$frame.Length) }
            finally { $bmp.UnlockBits($lock) }
            if ($Game -or ($Tag -eq 'base' -and $probeProfile -eq 'authored')) {
                # BGRA readback, ignore alpha. Scan *every* pixel so a
                # one-color surface, even filling the frame, is valid.
                $visible=0
                for ($i=0;$i -lt $frame.Length;$i+=4) {
                    if ($frame[$i] -ne 56 -or $frame[$i+1] -ne 33 -or $frame[$i+2] -ne 21) { ++$visible }
                }
                if (!$visible) { throw 'Authored scene rendered only the GPU clear color' }
                $metrics[-1].visiblePixels=$visible
            } else {
                $colors = [Collections.Generic.HashSet[int]]::new()
                for ($y=0;$y -lt 180;$y+=5) {
                    for ($x=0;$x -lt 320;$x+=5) { $null=$colors.Add($bmp.GetPixel($x,$y).ToArgb()) }
                }
                if ($colors.Count -lt 5) { throw "Not enough scene colors: $($colors.Count)" }
            }
            $bmp.RotateFlip([Drawing.RotateFlipType]::RotateNoneFlipY)
            $bmp.Save("$dir/$Tag.png",[Drawing.Imaging.ImageFormat]::Png)
        } finally { $bmp.Dispose() }
    }
    return $hash
}
function Get-GameTrace([int]$Begin) {
    $rows=[regex]::Matches($playerLog,'(?m)^GAME ([^\r\n]+)')
    if (!$rows.Count -or $rows.Count -ne $metrics.Count-$Begin) { throw 'Missing Wang game snapshots' }
    for ($i=0;$i -lt $rows.Count;++$i) {
        $state=[ordered]@{}
        foreach ($item in $rows[$i].Groups[1].Value.Split(' ')) {
            $name,$val=$item.Split('=')
            $state[$name]=[double]::Parse($val,[Globalization.CultureInfo]::InvariantCulture)
        }
        $entry=$metrics[$i+$Begin]
        $entry.state=$state
        $states[$entry.tag]=$state
    }
}
