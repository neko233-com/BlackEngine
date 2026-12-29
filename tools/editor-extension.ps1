#requires -Version 7.7
# Trusted-session RPC owner. The editor supplies a fixed request, never a
# command line or module to evaluate in PowerShell. Always launch the same
# project entry point with the project as Wang's filesystem root.
param([Parameter(Mandatory)][string]$Request)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$clock=[Diagnostics.Stopwatch]::StartNew()
$utf8=[Text.UTF8Encoding]::new($false,$true)
[Console]::OutputEncoding=$utf8

function Assert-BeExtensionFile([string]$File) {
    $item=Get-Item -LiteralPath $File -Force
    if ($item -isnot [IO.FileInfo] -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a regular project file: $File"
    }
    for ($dir=$item.Directory;$null -ne $dir;$dir=$dir.Parent) {
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Linked directory: $($dir.FullName)"}
    }
}

function New-BeExtensionRead([IO.Stream]$Stream,[int]$Budget) {
    # Reading just one extra byte lets us reject an overflowing producer
    # without buffering an unlimited string or waiting for a full pipe.
    $bytes=[byte[]]::new($Budget+1)
    $task=$Stream.ReadAtLeastAsync([Memory[byte]]::new($bytes),$bytes.Length,$false).AsTask()
    return @{bytes=$bytes;task=$task;text=''}
}

function Get-BeExtensionRemaining {
    # Leave headroom for pwsh startup, final decoding and process cleanup.
    return [Math]::Max(0,9000-[int]$clock.ElapsedMilliseconds)
}

$child=$null
try {
    . "$PSScriptRoot/../editor/tools/resolve-compiler.ps1"
    $compiler=Resolve-PublishedEditorCompiler
    $msg=$utf8.GetString([Convert]::FromBase64String($Request)) | ConvertFrom-Json -AsHashtable -DateKind String
    foreach ($field in 'project','action','path','payload') {
        if ($msg[$field] -isnot [string] -or $msg[$field].Contains([char]0)) {throw "Invalid extension request field: $field"}
    }
    if (![IO.Path]::IsPathFullyQualified($msg.project)) {throw 'Expected an absolute extension project path'}
    $root=[IO.Path]::GetFullPath($msg.project)
    $entry='Editor/Extensions.wang'
    Assert-BeExtensionFile "$root/blackengine.project.json"
    Assert-BeExtensionFile "$root/$entry"
    if ($utf8.GetByteCount($msg.payload) -gt 8192) {throw 'Context exceeds 8 KiB'}
    if ($msg.payload.Length) {
        $document=[Text.Json.JsonDocument]::Parse([string]$msg.payload)
        $document.Dispose()
    }
    if ($msg.action -cin 'register','inspect') {
        if ($msg.path.Length) {throw 'Unexpected extension target'}
    } elseif ($msg.action -ceq 'command') {
        if ($msg.path -cnotmatch '\A[a-z][a-z0-9_]{0,31}\z') {throw 'Invalid extension command id'}
    } elseif ($msg.action -ceq 'preview') {
        if (!$msg.path.StartsWith('assets/',[StringComparison]::Ordinal) -or
            $msg.path -match '[\\:<>?"|*\x00-\x1f\x7f]|/\.|\.\.|//|[. ](/|$)|\.meta$|~$') {throw 'Invalid preview path'}
        Assert-BeExtensionFile "$root/$($msg.path)"
    } else {throw 'Unknown extension action'}

    # Resolve-PublishedEditorCompiler verifies the release digest. Launch exactly one
    # compiler per request, with no extra help process on the edit path.
    $info=[Diagnostics.ProcessStartInfo]::new($compiler)
    $info.WorkingDirectory=$root
    $info.CreateNoWindow=$true
    $info.UseShellExecute=$false
    $info.KillOnParentExit=$true
    $info.RedirectStandardInput=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    foreach ($arg in 'run','--editor-entry',$entry,'--',$msg.action,$msg.path,$msg.payload) { $info.ArgumentList.Add($arg) }
    $child=[Diagnostics.Process]::Start($info)
    $child.StandardInput.Close()
    $stdout=New-BeExtensionRead $child.StandardOutput.BaseStream 262144
    $stderr=New-BeExtensionRead $child.StandardError.BaseStream 65536
    $pending=[Collections.Generic.List[object]]::new()
    $pending.Add($stdout)
    $pending.Add($stderr)
    while ($pending.Count) {
        $index=[Threading.Tasks.Task]::WaitAny([Threading.Tasks.Task[]]$pending.task,(Get-BeExtensionRemaining))
        if ($index -lt 0) {throw 'Wang extension timed out'}
        $read=$pending[$index]
        $count=$read.task.GetAwaiter().GetResult()
        if ($count -ge $read.bytes.Length) {throw "Wang extension output exceeded $($read.bytes.Length-1) bytes"}
        $read.text=$utf8.GetString($read.bytes,0,$count)
        $pending.RemoveAt($index)
    }
    if (!$child.WaitForExit((Get-BeExtensionRemaining))) {throw 'Wang extension timed out'}
    if ($child.ExitCode -ne 0) {
        $detail=$stderr.text.Trim()
        if (!$detail) {$detail=$stdout.text.Trim()}
        if ($detail -cmatch "unexpected argument '--editor-entry'") {
            throw "E_EDITOR_ENTRY: Project callbacks require --editor-entry. Check the pinned Wang release."
        }
        if ($detail.Length -gt 4096) {$detail=$detail.Substring(0,4096)}
        throw "Wang extension failed ($($child.ExitCode)) $detail"
    }
    if ($stdout.text.Contains([char]0)) {throw 'Invalid binary response from Wang extension'}
    [Console]::Out.Write($stdout.text.Replace("`r`n","`n").Replace("`r","`n"))
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
} finally {
    if ($child) {
        try {
            if (!$child.HasExited) {
                $child.Kill($true)
                [void]$child.WaitForExit(300)
            }
        } finally { $child.Dispose() }
    }
}
