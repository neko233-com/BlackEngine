#requires -Version 7.5
# Deterministic synthetic PCM. Used only in leased test folders.
function Write-WaveFixture([string]$Path,[int]$Channels){
    $rate=48000
    $length=$rate*$Channels*2
    $writer=[IO.BinaryWriter]::new([IO.File]::Open($Path,'CreateNew','Write','None'))
    try {
        $writer.Write([Text.Encoding]::ASCII.GetBytes('RIFF'))
        $writer.Write([int](36+$length))
        $writer.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '))
        $writer.Write([int]16)
        $writer.Write([int16]1)
        $writer.Write([int16]$Channels)
        $writer.Write([int]$rate)
        $writer.Write([int]$length)
        $writer.Write([int16](2*$Channels))
        $writer.Write([int16]16)
        $writer.Write([Text.Encoding]::ASCII.GetBytes('data'))
        $writer.Write([int]$length)
        for($i=0;$i -lt $rate;$i++){
            $angle=2*[Math]::PI*$i/$rate
            $writer.Write([int16](24000*[Math]::Sin($angle*220)*[Math]::Cos($angle*3)))
            if($Channels -eq 2){$writer.Write([int16](16000*[Math]::Sin($angle*330)*[Math]::Sin($angle*5)))}
        }
    } finally {$writer.Dispose()}
}
