#requires -Version 7.7
# Build host only. Source scripts/guard.ps1 first. Never edit cache entries,
# installed applications, downloaded tools, or files selected by the project.
function Set-BeWindowsLongPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$File,
        [Parameter(Mandatory)][string]$Wang,
        [Parameter(Mandatory)][string]$Root,
        [Parameter(Mandatory)][string]$Work,
        [string]$Stage,
        [switch]$VerifyOnly
    )
    if (!$IsWindows) {throw 'Windows manifest publication requires the Windows build host'}
    $parent=if ($Stage) {$Stage} else {$Work}
    $parent=[IO.Path]::GetFullPath($parent,$PWD.Path)
    $path=[IO.Path]::GetFullPath($File,$PWD.Path)
    $relative=[IO.Path]::GetRelativePath($parent,$path).Replace('\','/')
    if ([IO.Path]::IsPathRooted($relative) -or $relative.StartsWith('../') -or $relative.Contains(':') -or
        !$path.EndsWith('.exe',[StringComparison]::OrdinalIgnoreCase) -or ![IO.File]::Exists($path)) {
        throw 'Expected a newly built application inside its private stage'
    }
    $cursor=[IO.FileInfo]::new($path)
    while ($cursor) {
        if ($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Linked build path: $cursor"}
        if ($cursor -is [IO.FileInfo]) {$cursor=$cursor.Directory} else {$cursor=$cursor.Parent}
    }
    $entry=Resolve-BeRegularFile 'tools/windows/LongPath.wang' $Root
    $manifest=Resolve-BeRegularFile 'tools/windows/BlackEngine.manifest' $Root
    if (!$entry -or !$manifest) {throw 'Missing reviewed Windows manifest inputs'}
    $run=New-BeRunCache
    try {
        # Invoke-BeBuildBin reuses the validated tool between staged programs.
        $tool=Invoke-BeBuildBin -Wang $Wang -Root $Root -Entry $entry -OutDir "$($run.FullName)/bin" -RequireOwnership `
            -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -SlotWaitSeconds 30
        $before=Get-BeSha256File $path
        $copy=Join-Path $run.FullName 'candidate.exe'
        [IO.File]::Copy($path,$copy)
        if ((Get-BeSha256File $copy) -cne $before) {throw 'Application changed while staging manifest'}
        $absolute=if ($copy.StartsWith('\\')) {'\\?\UNC\'+$copy.Substring(2)} else {'\\?\'+$copy}
        $mode=if ($VerifyOnly) {'verify'} else {'embed'}
        $arguments=@($mode,[Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes($absolute)),
            [Convert]::ToHexString([IO.File]::ReadAllBytes($manifest)))
        $lines=[Collections.Generic.List[string]]::new()
        try {
            Invoke-BeProcess $tool.Exe.FullName $arguments 60 -SlotWaitSeconds 30 | ForEach-Object {$lines.Add([string]$_)}
        } catch {
            throw ($_.Exception.Message+"`n"+(($lines|Select-Object -Last 6) -join "`n"))
        }
        if ($lines.Count -ne 1 -or $lines[0] -cne 'BE_MANIFEST_OK') {throw 'Windows manifest resource check failed'}
        if ((Get-BeSha256File $path) -cne $before) {throw 'Application changed during manifest verification'}
        if ($VerifyOnly) {return $before}
        $after=Get-BeSha256File $copy
        if ($after -ceq $before) {throw 'Windows manifest missing after update'}
        $null=Publish-BeBuildFile $copy $path
        if ((Get-BeSha256File $path) -cne $after) {throw 'Staged application digest mismatch'}
        return $after
    } finally {Close-BeRunCache $run}
}
