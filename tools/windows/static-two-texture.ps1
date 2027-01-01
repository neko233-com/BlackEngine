# Static preview-only BTS1 validator. The signed BTX update validator is
# deliberately separate and unchanged.
function Get-BeStaticTwoTextureDepth([byte[]]$Data) {
    if (![BitConverter]::IsLittleEndian -or !$Data -or $Data.Length -lt 40 -or $Data.Length -gt 50331680 -or
        [Text.Encoding]::ASCII.GetString($Data,0,4) -cne 'BTS1' -or [BitConverter]::ToUInt32($Data,4) -ne 2) {
        throw 'Invalid static two-texture header'
    }
    [long]$at=8; [long]$total=0
    for($i=0;$i -lt 2;$i++) {
        if($at+12 -gt $Data.Length){throw 'Truncated static texture layer'}
        [long]$w=[BitConverter]::ToUInt32($Data,[int]$at)
        [long]$h=[BitConverter]::ToUInt32($Data,[int]($at+4))
        [long]$n=[BitConverter]::ToUInt32($Data,[int]($at+8))
        if($w -lt 1 -or $h -lt 1 -or $w -gt 4096 -or $h -gt 4096 -or
           $w*$h -gt 8388608 -or $n -ne $w*$h*4){throw 'Invalid static texture layer extent'}
        $total+=$w*$h
        if($total -gt 12582912 -or $at+12+$n -gt $Data.Length){throw 'Static texture set exceeds budget or is truncated'}
        $at+=12+$n
    }
    if($at -ne $Data.Length){throw 'Unexpected trailing static texture data'}
    return 2
}
