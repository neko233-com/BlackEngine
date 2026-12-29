# Dot-source once from any player builder. Explicit overrides must not fall back.
function Get-Wang {
    param([string]$WangExe)
    $execute=[IO.UnixFileMode]'UserExecute,GroupExecute,OtherExecute'
    if (!$WangExe) { $WangExe=$env:WANG_EXE }
    if ($WangExe) {
        $file=Get-Item -LiteralPath $WangExe -ErrorAction SilentlyContinue
        if ($file -isnot [IO.FileInfo] -or ![IO.File]::Exists($file.FullName) -or
            ($IsWindows -and $file.Extension -ine '.exe') -or
            (!$IsWindows -and !([IO.File]::GetUnixFileMode($file.FullName) -band $execute))) {
            throw "Invalid WANG_EXE: $WangExe"
        }
        return $file.FullName
    }
    # Only absolute PATH entries qualify. Do not search the checkout or Wang build outputs.
    $name=if ($IsWindows) { 'wang.exe' } else { 'wang' }
    $dirs=@(([string]$env:PATH).Split([IO.Path]::PathSeparator))
    if ($IsMacOS -and $env:HOME) { $dirs+="$env:HOME/.local/bin" }
    $checkout=[IO.Path]::GetFullPath("$PSScriptRoot/..") + [IO.Path]::DirectorySeparatorChar
    foreach ($dir in $dirs) {
        if (![IO.Path]::IsPathFullyQualified($dir)) { continue }
        $candidate=[IO.Path]::GetFullPath([IO.Path]::Combine($dir,$name))
        if ($candidate.StartsWith($checkout,[StringComparison]::OrdinalIgnoreCase) -or
            $candidate -match '[/\\]target[/\\](debug|release)[/\\]' -or ![IO.File]::Exists($candidate)) { continue }
        if (!$IsWindows -and !([IO.File]::GetUnixFileMode($candidate) -band $execute)) { continue }
        return $candidate
    }
    throw "Missing global $name. Install the latest Wang on PATH or set WANG_EXE."
}
