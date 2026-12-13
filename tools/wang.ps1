# Dot-source once from any player builder. Explicit overrides must not fall back.
function Get-Wang {
    if ($env:WANG_EXE) {
        return (Get-Item -LiteralPath $env:WANG_EXE -ErrorAction Stop).FullName
    }
    foreach ($profile in 'debug','release') {
        foreach ($bin in 'wang.exe','wang') {
            $candidate = Join-Path $PSScriptRoot "../../wang/target/$profile/$bin"
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                return (Get-Item -LiteralPath $candidate).FullName
            }
        }
    }
    $cli = Get-Command wang -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cli) { return $cli.Source }
    throw 'Wang CLI missing. Build ../wang or set WANG_EXE to the compiler path.'
}
