# The selected build route is the source of truth, not text chosen by the player.
function Get-PlayerRenderer {
    param([Parameter(Mandatory)][string]$Log,
          [Parameter(Mandatory)][ValidateSet('wgl','d3d12')][string]$GraphicsBackend)
    $dx = $GraphicsBackend -eq 'd3d12'
    $backend = $GraphicsBackend.ToUpperInvariant()
    $suffix = $dx ? ' hardware=1 featureLevel=12_0' : ''
    $kind = $dx ? 'D3D12_TEXTURE2DARRAY' : 'GL_TEXTURE_2D_ARRAY'
    $lines = $Log -split '\r?\n'
    $marker = @($lines -match '^\S+ renderer:')
    if ($marker.Count -ne 1 -or $marker[0] -cnotmatch "^$backend renderer: (\S(?:.*\S)?)$suffix$") {
        throw "Expected exactly one $backend hardware renderer: $marker"
    }
    $adapter = $Matches[1]
    if ($adapter -match 'Microsoft Basic|Remote Display|GDI Generic|llvmpipe|softpipe|SwiftShader|software|\bWARP\b|hardware=|featureLevel=') {
        throw "Invalid or software $backend renderer: $adapter"
    }
    $array = @($lines -match '^BE3 \S+ depth=')
    if ($array.Count -ne 1 -or $array[0] -cnotmatch "^BE3 $kind depth=([1-9][0-9]*) required=([0-9]+)$") {
        throw "Expected exactly one $kind material declaration: $array"
    }
    $depth = [int]$Matches[1]
    $required = [int]$Matches[2]
    if ($required -gt $depth -or $depth -gt 64) { throw "Bad $kind depth: $array" }
    [pscustomobject]@{Backend=$backend;Adapter=$adapter;Depth=$depth;Required=$required}
}
