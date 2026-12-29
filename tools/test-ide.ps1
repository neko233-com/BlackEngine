#requires -Version 7.7
# Host I/O checks only. Adapter arguments and dispatch are tested in Wang.
param([string]$Code, [string]$OpenIdea)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. "$repo/scripts/guard.ps1"
$compiler=Get-Wang
if (!$Code -and $IsMacOS) { $Code='/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code' }
if (!$Code) { throw 'Supply -Code with the absolute path to an installed VS Code executable' }
$lease=New-BeRunCache
try {
    $fixture=Join-Path $lease.FullName '白夜 Demo'
    $src=Join-Path $fixture 'src'
    [void][IO.Directory]::CreateDirectory($src)
    $script='src/潮汐 AI.wang'
    $doc=Join-Path $src '潮汐 AI.wang'
    [IO.File]::WriteAllText($doc,'fn main(){}')
    $manifest=Join-Path $fixture 'blackengine.project.json'
    [IO.File]::WriteAllText($manifest,'{"format":"blackengine.project/1","entry":"src/潮汐 AI.wang"}')
    function Read-BeIdeResult([string[]]$Words) {
        $result=@(& "$PSScriptRoot/be.ps1" ide @Words)
        if ($result.Count -ne 1) { throw 'Expected a single plan line' }
        return ($result[0] | ConvertFrom-Json -AsHashtable)
    }
    function Assert-BeIdeRejected([string[]]$Words) {
        $lines=[Collections.Generic.List[string]]::new()
        try { & "$PSScriptRoot/be.ps1" ide @Words | ForEach-Object { $lines.Add($_) } }
        catch {
            if ($lines.Count -ne 1) { throw }
            $bad=$lines[0] | ConvertFrom-Json -AsHashtable
            if ($bad.ok -ne $false -or !$bad.error -or $bad.ContainsKey('args')) { throw }
            return
        }
        throw 'Expected rejection before exposing an executable plan'
    }
    # Use a real native argv recorder. Never pass an installed IDE to open.
    $install=[IO.Directory]::CreateDirectory((Join-Path $lease.FullName '测试 IDE')).FullName
    $recorder=Join-Path $install $(if ($IsWindows) {'Code.exe'} else {'code'})
    $ideaRecorder=Join-Path $install $(if ($IsWindows) {'openidea.exe'} else {'openidea'})
    $received=Join-Path $install 'received.json'
    Push-Location -LiteralPath "$PSScriptRoot/ide"
    try {
        $probe=Invoke-BeBuildBin -Wang $compiler -Entry 'tests/RecordArgs.wang' -OutDir "$install/bin" -Root $repo `
            -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 90 -SlotWaitSeconds 30
    } finally { Pop-Location }
    [IO.File]::Copy($probe.Exe.FullName,$recorder)
    [IO.File]::Copy($probe.Exe.FullName,$ideaRecorder)
    function Assert-BeIdeArguments([string[]]$Words,[string[]]$Expected) {
        $preview=Read-BeIdeResult $Words
        if (!$preview.ok -or $preview.started -or [IO.File]::Exists($received)) { throw 'Preview started an editor' }
        $launched=Read-BeIdeResult (@('open')+$Words)
        if (!$launched.ok -or !$launched.started -or $launched.pid -le 0) { throw 'Missing process dispatch' }
        $watch=[Diagnostics.Stopwatch]::StartNew()
        while (![IO.File]::Exists($received) -and $watch.ElapsedMilliseconds -lt 5000) { Start-Sleep -Milliseconds 25 }
        $actual=[IO.File]::ReadAllText($received) | ConvertFrom-Json -NoEnumerate
        [IO.File]::Delete($received)
        foreach ($array in $preview.args,$launched.args,$actual) {
            if ($array.Count -ne $Expected.Count) { throw 'Wrong IDE argument count' }
            for ($i=0;$i -lt $Expected.Count;$i++) {
                if ($array[$i] -cne $Expected[$i]) { throw "Wrong IDE argument at $i" }
            }
        }
    }
    Assert-BeIdeArguments @('vscode',$fixture,$script,$recorder,'12','5') @('--goto',"${doc}:12:5")
    Assert-BeIdeArguments @('openidea',$fixture,$script,$ideaRecorder) @('--line','1','--column','1',$doc)
    # Use a real failing check, with one supplementary character before the error.
    $broken="fn main(){`n    const star=`"🌟`"; MissingName();`n}"
    [IO.File]::WriteAllText($doc,$broken)
    $report=Join-Path $fixture '错误 report.json'
    $log=[Collections.Generic.List[string]]::new()
    $badCheck=$false
    try {
        Invoke-BeProcess $compiler @('check',$doc,'--ownership','--json') 45 -SlotWaitSeconds 30 |
            ForEach-Object { $log.Add($_) }
    } catch {
        if ($log.Count -ne 1) { throw }
        $badCheck=$true
    }
    $diagnosis=$log[0] | ConvertFrom-Json -AsHashtable
    if (!$badCheck -or $diagnosis.format -cne 'wang-check/1' -or $diagnosis.ok -or
        $diagnosis.diagnostics[0].line -ne 2 -or $diagnosis.diagnostics[0].column -ne 21) {
        throw 'Unexpected Wang error location'
    }
    [IO.File]::WriteAllText($report,$log[0])
    $jump=@('vscode',$fixture,$script,$recorder,'--diagnostic','错误 report.json')
    Assert-BeIdeArguments $jump @('--goto',"${doc}:2:22")
    Assert-BeIdeArguments @('openidea',$fixture,$script,$ideaRecorder,'--diagnostic','错误 report.json','1') @('--line','2','--column','21',$doc)
    Assert-BeIdeRejected (@('open')+$jump+@('2'))
    Assert-BeIdeRejected @('open','tasks',$fixture,$script,$recorder)
    Assert-BeIdeRejected @('open','vscode',$fixture,$script,$recorder,'--diagnostic','../错误 report.json')
    [IO.File]::WriteAllText((Join-Path $src 'Other.wang'),$broken)
    Assert-BeIdeRejected @('open','vscode',$fixture,'src/Other.wang',$recorder,'--diagnostic','错误 report.json')
    [IO.File]::WriteAllText($doc,'fn main(){}')
    Assert-BeIdeRejected (@('open')+$jump)
    $projectTool=Join-Path $fixture (Split-Path $recorder -Leaf)
    [IO.File]::Copy($recorder,$projectTool)
    Assert-BeIdeRejected @('open','vscode',$fixture,$script,$projectTool)
    if ([IO.File]::Exists((Join-Path $fixture 'received.json'))) { throw 'Started a project-local tool' }
    $editor=Read-BeIdeResult @('vscode',$fixture,$script,$Code,'12','5')
    if (!$editor.ok -or $editor.document -cne $doc -or $editor.args[1] -cne "${doc}:12:5") {
        throw 'Incorrect physical document path or position'
    }
    $task=Read-BeIdeResult @('tasks',$fixture,$script,$compiler)
    if ($task.tasks[0].command -cne $compiler -or $task.tasks[0].args[1] -cne $doc) {
        throw 'Incorrect compiler task'
    }
    if ($OpenIdea) {
        $idea=Read-BeIdeResult @('openidea',$fixture,$script,$OpenIdea)
        if (!$idea.ok -or $idea.args[4] -cne $doc) { throw 'Incorrect OpenIDEA document' }
    }
    Assert-BeIdeRejected @('vscode',$fixture,'src/missing.wang',$Code)
    Assert-BeIdeRejected @('vscode',$fixture,'src/../src/潮汐 AI.wang',$Code)
    Assert-BeIdeRejected @('vscode',$fixture,$script,$Code,'0')
    Assert-BeIdeRejected @('vscode',$fixture,$script,$compiler)
    Assert-BeIdeRejected @('vscode',$fixture,$script,(Join-Path $lease.FullName 'missing/code'))
    $linked=$false
    if (!$IsWindows) {
        # Keep every symlink local to this fixture and unlink it before closing the guard.
        $fake=Join-Path $lease.FullName 'code'
        [IO.File]::WriteAllText($fake,'not an executable')
        [IO.File]::SetUnixFileMode($fake,[IO.UnixFileMode]::UserRead)
        Assert-BeIdeRejected @('vscode',$fixture,$script,$fake)
        [IO.File]::SetUnixFileMode($fake,[IO.UnixFileMode]::UserRead -bor [IO.UnixFileMode]::UserExecute)
        Assert-BeIdeRejected @('open','vscode',$fixture,$script,$fake)
        [IO.File]::Delete($fake)
        $link=Join-Path $src 'Link.wang'
        $folder=Join-Path $src 'alias'
        $actual=Join-Path $src 'actual'
        $reportLink=Join-Path $fixture 'linked.json'
        [void][IO.Directory]::CreateDirectory($actual)
        [IO.File]::WriteAllText((Join-Path $actual '潮汐 AI.wang'),'fn main(){}')
        try {
            [void][IO.File]::CreateSymbolicLink($link,$doc)
            [void][IO.File]::CreateSymbolicLink($fake,$recorder)
            [void][IO.File]::CreateSymbolicLink($reportLink,$report)
            [void][IO.Directory]::CreateSymbolicLink($folder,$actual)
            Assert-BeIdeRejected @('vscode',$fixture,'src/Link.wang',$Code)
            Assert-BeIdeRejected @('vscode',$fixture,'src/alias/潮汐 AI.wang',$Code)
            Assert-BeIdeRejected @('open','vscode',$fixture,$script,$fake)
            Assert-BeIdeRejected @('open','vscode',$fixture,$script,$recorder,'--diagnostic','linked.json')
            $linked=$true
        } finally {
            if ([IO.FileInfo]::new($link).LinkTarget) { [IO.File]::Delete($link) }
            if ([IO.FileInfo]::new($fake).LinkTarget) { [IO.File]::Delete($fake) }
            if ([IO.FileInfo]::new($reportLink).LinkTarget) { [IO.File]::Delete($reportLink) }
            if ([IO.DirectoryInfo]::new($folder).LinkTarget) { [IO.Directory]::Delete($folder) }
        }
    }
    if ([IO.Directory]::Exists((Join-Path $fixture '.vscode')) -or
        [IO.Directory]::Exists((Join-Path $fixture '.idea'))) { throw 'Unexpected editor configuration' }
    if ([IO.File]::Exists($received)) { throw 'A rejected command started the recorder' }
    @{ok=$true; vscode=$true; tasks=$true; openidea=[bool]$OpenIdea; links=$linked; recordedLaunches=4; diagnostic=$true} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $lease }
