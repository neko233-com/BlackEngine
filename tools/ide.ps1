#requires -Version 7.7
# Trusted host boundary. Only an explicit leading open can start an IDE.
# Project, document, tool name and argument policy live in Wang.
param([string[]]$Tokens)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. "$repo/scripts/guard.ps1"

function Get-BeIdePhysicalItem([string]$Path,[switch]$Directory) {
    if (!$Path -or $Path -match '[\x00-\x1f\x7f]|(?:^|[\\/])\.\.(?:[\\/]|$)|^[\\/]{2}') {
        throw 'Expected an unambiguous local path'
    }
    $absolute=[IO.Path]::GetFullPath($Path,$PWD.Path)
    $current=[IO.Path]::GetPathRoot($absolute)
    if (!$current -or $absolute -eq $current) { throw 'Expected a non-root path' }
    # Check parents before touching any child of a linked directory.
    foreach ($component in $absolute.Substring($current.Length).Split([IO.Path]::DirectorySeparatorChar)) {
        if ($component -eq '') { continue }
        if ($component.Contains(':')) { throw 'Unexpected colon in path' }
        $current=[IO.Path]::Combine($current,$component)
        if ([IO.File]::GetAttributes($current) -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Linked IDE path component'
        }
    }
    $item=Get-Item -LiteralPath $current -Force
    if ($Directory) {
        if ($item -isnot [IO.DirectoryInfo]) { throw 'Expected project directory' }
    } elseif ($item -isnot [IO.FileInfo] -or $item.LinkType -or
        (!$IsWindows -and $item.UnixStat.ItemType -ne 'File')) {
        throw 'Expected regular unlinked file'
    }
    return $item
}

function Get-BeIdeDocument([string]$Project,[string]$Relative) {
    if (!$Relative -or $Relative -match '[\\:]|^/|//|(?:^|/)\.' -or
        [IO.Path]::IsPathRooted($Relative)) { throw 'Expected project-relative file' }
    Get-BeIdePhysicalItem ([IO.Path]::Combine($Project,$Relative))
}

function Start-BeIde([IO.FileInfo]$Tool,[string[]]$Arguments) {
    # Do not hand a same-named script to a shell or to a file association.
    # Installation location is the caller's choice. Magic does not prove trust.
    $stream=[IO.File]::OpenRead($Tool.FullName)
    try {
        $head=[byte[]]::new(4)
        $stream.ReadExactly($head,0,4)
        $magic=[Convert]::ToHexString($head)
    } finally { $stream.Dispose() }
    if (($IsWindows -and !$magic.StartsWith('4D5A')) -or
        ($IsLinux -and $magic -cne '7F454C46') -or
        ($IsMacOS -and $magic -cnotin @('CFFAEDFE','FEEDFACF','CAFEBABE','BEBAFECA','CAFEBABF','BFBAFECA'))) {
        throw 'Open requires a trusted native executable. For macOS VS Code select Contents/MacOS/Code inside the app.'
    }
    $info=[Diagnostics.ProcessStartInfo]::new()
    $info.FileName=$Tool.FullName
    $info.WorkingDirectory=$Tool.DirectoryName
    $info.UseShellExecute=$false
    foreach ($word in $Arguments) { $info.ArgumentList.Add($word) }
    $process=[Diagnostics.Process]::Start($info)
    if (!$process) { throw 'Could not start the selected editor' }
    try {
        if ($process.WaitForExit(200) -and $process.ExitCode -ne 0) {
            throw "Editor exited with code $($process.ExitCode)"
        }
        return $process.Id
    } finally { $process.Dispose() }
}

try {
    $open=$Tokens.Count -gt 0 -and $Tokens[0] -ceq 'open'
    if ($open) {
        if ($Tokens.Count -lt 5 -or $Tokens[1] -cnotin @('vscode','openidea')) {
            throw 'Expected open vscode|openidea PROJECT SCRIPT EXE [LINE [COLUMN]]'
        }
        $Tokens=$Tokens[1..($Tokens.Count-1)]
    }
    $diagnostic=$Tokens.Count -gt 4 -and $Tokens[4] -ceq '--diagnostic'
    if ($Tokens.Count -lt 4 -or $Tokens.Count -gt 7 -or
        ($diagnostic -and $Tokens.Count -lt 6) -or (!$diagnostic -and $Tokens.Count -gt 6) -or
        $Tokens[0] -cnotin @('openidea','vscode','tasks') -or
        ($Tokens[0] -ceq 'tasks' -and $Tokens.Count -ne 4)) {
        throw 'Expected [open] vscode|openidea PROJECT SCRIPT EXE [LINE [COLUMN] | --diagnostic REPORT.json [INDEX]] or tasks PROJECT SCRIPT WANG_EXE'
    }
    $project=(Get-BeIdePhysicalItem $Tokens[1] -Directory).FullName
    if (![IO.Path]::IsPathFullyQualified($Tokens[3]) -or
        $Tokens[3] -match '(?:^|[\\/])\.(?:[\\/]|$)|[\\/]{2}|[\\/]$') {
        throw 'Expected an absolute executable path'
    }
    $tool=Get-BeIdePhysicalItem $Tokens[3]
    if ($tool.Length -eq 0 -or (!$IsWindows -and !($tool.UnixFileMode -band [IO.UnixFileMode]::UserExecute))) {
        throw 'Expected an installed executable'
    }
    $manifest=Get-BeIdePhysicalItem ([IO.Path]::Combine($project,'blackengine.project.json'))
    if ($manifest.Length -lt 1 -or $manifest.Length -gt 262144) { throw 'Invalid manifest size' }
    $doc=Get-BeIdeDocument $project $Tokens[2]
    if ($diagnostic) {
        $report=Get-BeIdeDocument $project $Tokens[5]
        if ($report.Length -lt 1 -or $report.Length -gt 2097152 -or $doc.Length -gt 8388608) {
            throw 'Expected a report up to 2 MiB and a document up to 8 MiB'
        }
    }
    $command=[string[]]$Tokens.Clone()
    $command[1]=$project
    $command[3]=$tool.FullName
    $lease=New-BeRunCache
    try {
        Push-Location -LiteralPath "$PSScriptRoot/ide"
        try {
            # The entry and all three path packages live under the engine root.
            $bin=Invoke-BeBuildBin -Wang (Get-Wang) -Entry 'src/main.wang' -OutDir $lease.FullName -Root $repo `
                -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 90 -SlotWaitSeconds 30
        } finally { Pop-Location }
        # The planner reads the manifest, plus the selected source and report
        # only for diagnostic navigation. No sandbox expansion.
        Push-Location -LiteralPath $project
        try {
            $lines=@(Invoke-BeProcess $bin.Exe.FullName $command 20 -SlotWaitSeconds 30)
        } finally { Pop-Location }
    } finally { Close-BeRunCache $lease }
    if ($lines.Count -ne 1) { throw 'Expected one IDE plan' }
    $result=$lines[0] | ConvertFrom-Json -AsHashtable
    if ($result.ContainsKey('ok') -and !$result.ok) { throw $result.error }
    if ($open) {
        if ($result.ok -ne $true -or $result.exe -cne $tool.FullName -or
            $result.document -cne $doc.FullName -or $result.args -isnot [array] -or !$result.args.Count) {
            throw 'IDE plan did not match the selected document and tool'
        }
        # Compilation may have taken time. Repeat physical checks before dispatch.
        $items=@($manifest,$doc,$tool)
        if ($diagnostic) { $items+=$report }
        foreach ($item in $items) {
            $fresh=Get-BeIdePhysicalItem $item.FullName
            if ($fresh.Length -ne $item.Length -or $fresh.LastWriteTimeUtc -ne $item.LastWriteTimeUtc) {
                throw 'IDE input changed while planning'
            }
        }
        $result.pid=Start-BeIde $tool $result.args
        $result.started=$true
        $result | ConvertTo-Json -Compress -Depth 5
    } else { $lines[0] }
} catch {
    @{ok=$false;error=$_.Exception.Message} | ConvertTo-Json -Compress
    throw 'IDE plan rejected'
}
