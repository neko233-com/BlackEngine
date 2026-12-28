#requires -Version 7.7
# A minimal independent BE2/BEM3 pair for a clean, disposable test workspace.
# A complete set cooked by the caller takes precedence. Never replace a partial set.
function Initialize-BeSceneFixtures([string]$Root) {
    $dir = Join-Path $Root 'build/bem3'
    $paths = @('behavior-be2.bemesh','behavior.bemesh','tiny.bemesh') | ForEach-Object { Join-Path $dir $_ }
    $existing = @($paths | Where-Object { Test-Path -LiteralPath $_ })
    if ($existing.Count -eq $paths.Count) { return }
    if ($existing.Count) { throw "Incomplete scene fixtures under $dir" }
    $null = [IO.Directory]::CreateDirectory($dir)
    $prefix = [single[]]::new(120)
    foreach ($index in 0,5,10,15,19) { $prefix[$index] = 1 }
    $prefix[20] = 0.3
    $prefix[21] = -16777216
    # One state, initial id 1. The rest of the table is zero padding.
    foreach ($index in 22,23,24) { $prefix[$index] = 1 }
    $triangle = [single[]]@(
        0,0,0, 0,0,1, 16711680,0,0,0,258,
        1,0,0, 0,0,1, 16711680,1,0,0,258,
        0,1,0, 0,0,1, 16711680,0,1,0,258
    )
    for ($i=0; $i -lt $paths.Count; $i++) {
        $writer = [IO.BinaryWriter]::new([IO.File]::Open($paths[$i], [IO.FileMode]::CreateNew))
        try {
            if ($i -eq 1) {
                $writer.Write([Text.Encoding]::ASCII.GetBytes('BEM3'))
                foreach ($word in 1,1,1,1,0) { $writer.Write([int]$word) }
            }
            $length = if ($i -eq 2) { 21 } else { 120 }
            for ($j=0; $j -lt $length; $j++) { $writer.Write($prefix[$j]) }
            if ($i -eq 1) { $writer.Write([int]1) }
            foreach ($word in $triangle) { $writer.Write($word) }
        } finally { $writer.Dispose() }
    }
}
