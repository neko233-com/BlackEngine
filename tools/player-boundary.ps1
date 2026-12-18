#requires -Version 7.5
# An extra check for the editor's production ledger. Existing type checks,
# allowlists, size limits and dependency validation remain authoritative.
function Assert-BePlayerInput([string]$Path) {
    if (!$Path) { return }
    $file = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $leaf = [IO.Path]::GetFileName($file).Split(':')[0].TrimEnd(' ','.')
    if ($leaf -match '\Aproduction\.tsv(?:\.[^\\/]+\.tmp)?\z') {
        throw 'Editor production metadata cannot be a player input'
    }
    # Leave absent optional inputs to their original caller. Inspect only
    # the first line's marker, including for renamed files and link aliases.
    if (![IO.File]::Exists($file)) { return }
    $inputFile = [IO.File]::OpenRead($file)
    try {
        $head = [byte[]]::new([int][Math]::Min(12L,$inputFile.Length))
        $inputFile.ReadExactly($head,0,$head.Length)
        if ([Text.Encoding]::UTF8.GetString($head) -cmatch '\A\uFEFF?BEPROD1(?:\r?\n|\z)') {
            throw 'Editor production metadata cannot be a player input'
        }
    } finally { $inputFile.Dispose() }
}

# Only inspect a fresh private stage, never scan the project or its Editor
# folder. Make this check before a directory is moved or archived en bloc.
function Assert-BePlayerTree([string]$Root) {
    $pending = [Collections.Generic.Stack[string]]::new()
    $pending.Push($Root)
    while ($pending.Count) {
        foreach ($item in Get-ChildItem -LiteralPath $pending.Pop() -Force -ErrorAction Stop) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked player stage entry' }
            if ($item.PSIsContainer) { $pending.Push($item.FullName) }
            else { Assert-BePlayerInput $item.FullName }
        }
    }
}
