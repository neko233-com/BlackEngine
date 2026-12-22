#requires -Version 7.7
# Git is a test server only. No Git, Wang, compiler or helper on client PATH.
[CmdletBinding()]param([switch]$TransportOnly)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$root/tools/plugin.ps1"
. "$root/tools/tests/LocalGitHttp.ps1"
function Test-PluginCase([bool]$Value,[string]$Why) {if (!$Value) {throw $Why}}
function Invoke-ClientRequest([string[]]$Arguments,[switch]$Reject) {
    $lines=[Collections.Generic.List[string]]::new()
    $failed=$false
    try { Invoke-BeProcess $client $Arguments 70 -SlotWaitSeconds 30 | ForEach-Object {$lines.Add($_)} }
    catch {
        if (!$Reject -or $_.Exception.Message -notmatch 'failed with exit code 2$') {
            throw "$($_.Exception.Message) ($($lines -join ', '))"
        }
        $failed=$true
    }
    if ($failed -ne [bool]$Reject -or $lines.Count -ne 1) {throw "Unexpected result: $($lines -join ', ')"}
    $r=$lines[0] | ConvertFrom-Json -DateKind String
    if ($r.ok -eq $failed -or $r.PSObject.Properties.Name -contains 'cleanupRequired') {throw $lines[0]}
    if ($failed -and !$r.error) {throw 'Empty error'}
    return $r
}
function Write-Queue([string]$Name,[object[]]$Rows) {
    $text=[ordered]@{format='wang-fetch/1';packages=$Rows} | ConvertTo-Json -Compress -Depth 5
    [IO.File]::WriteAllText("$consumer/$Name.json",$text)
}
$wang=Get-Wang
$lease=New-BeRunCache
$service=$null
$path=$env:PATH
$sandbox=$env:WANG_SANDBOX
$oldHome=$env:WANG_HOME
try {
    $work=$lease.FullName
    $client=Get-BePluginClient $work
    $service=Start-BeLocalGitHttp -Work $work -DelayMs 120
    $a,$b=$service.Repos
    $consumer="$work/开发 依赖"
    foreach ($dir in 'src','no-tools','home') {$null=[IO.Directory]::CreateDirectory("$consumer/$dir")}
    $rowA=[ordered]@{url=$a.Url;ref='refs/tags/v1.0.0';commit=$a.Commit}
    $rowB=[ordered]@{url=$b.ErrorUrl;ref='refs/heads/main';commit=$b.Commit;mirror=$b.Mirror}
    Write-Queue lock @($rowA,$rowB,$rowA)
    Push-Location -LiteralPath $consumer
    try {
        $env:WANG_HOME="$consumer/home"
        $env:WANG_SANDBOX=$consumer
        $env:PATH="$consumer/no-tools"
        $batch=@('batch','lock.json','--into','Libs','--jobs','2')
        $timer=[Diagnostics.Stopwatch]::StartNew()
        $result=Invoke-ClientRequest $batch
        $duration=$timer.ElapsedMilliseconds
        $state=Get-BeLocalGitHttpState $service
        Test-PluginCase ($result.unique -eq 2 -and !$result.reused -and ($result.entries.slot -join ',') -ceq '0,1,0') 'Wrong duplicate mapping'
        Test-PluginCase ($state.Peak -eq 2 -and $state.Get -eq 2 -and $state.Post -eq 2 -and $state.Errors.Count -eq 0 -and $state.Active -eq 0) "Expected overlapping GET and POST for two repos, got $($state|ConvertTo-Json -Compress)"
        Test-PluginCase (($state.Paths -join ';') -match 'mirror/bravo' -and ($state.Paths -join ';') -notmatch 'error/bravo') 'Wrong mirror'
        foreach ($slot in 0,1) {
            $pkg="$consumer/Libs/$slot/package"
            $paths=@(Get-ChildItem -LiteralPath $pkg -Recurse -File -Force | ForEach-Object {[IO.Path]::GetRelativePath($pkg,$_.FullName).Replace('\','/')} | Sort-Object)
            Test-PluginCase (($paths -join ',') -ceq 'src/Helper.wang,src/Main.wang,wang.toml') 'Unexpected source or missing dependency'
        }
        $timer.Restart()
        $reused=Invoke-ClientRequest $batch
        $warm=$timer.ElapsedMilliseconds
        $verified=Invoke-ClientRequest @('verify','lock.json','--into','Libs')
        Test-PluginCase ($verified.reused -and $reused.reused -and (Get-BeLocalGitHttpState $service).Requests -eq 4) 'Unexpected warm traffic'
        $probe=Invoke-ClientRequest @('inspect',$a.Url,'--tag',$a.Tag)
        Test-PluginCase ($probe.commit -ceq $a.Commit) 'Inspect did not match the Git commit'
        $failed=@()
        foreach ($url in $a.ErrorUrl,$b.Interrupt) {
            $broken=[ordered]@{url=$url;ref='refs/heads/main';commit=$b.Commit}
            Write-Queue bad @($rowA,$broken)
            $failure=Invoke-ClientRequest @('batch','bad.json','--into','Candidate','--jobs','2') -Reject
            Test-PluginCase (!([IO.Path]::Exists("$consumer/Candidate")) -and !(Get-ChildItem -LiteralPath $consumer -Force -Filter '.wang-fetch-*')) 'Partial installation or stage leaked'
            $failed+=$failure.error
        }
        $null=Invoke-ClientRequest @('fetch',$a.Url,'--tag',$a.Tag,'--commit',$b.Commit,'--into','Unpinned') -Reject
        Test-PluginCase (!([IO.Path]::Exists("$consumer/Unpinned"))) 'Wrong pin accepted'
        $before=(Get-BeLocalGitHttpState $service).Requests
        $null=Invoke-ClientRequest @('batch','bad.json','--into','Libs') -Reject
        $valid=Invoke-ClientRequest @('verify','lock.json','--into','Libs')
        Test-PluginCase $valid.reused 'Last known good install not preserved'
        $source="$consumer/Libs/0/package/src/Main.wang"
        $expected=[IO.File]::ReadAllBytes($source)
        try {
            [IO.File]::WriteAllText($source,'@Test fn Unexpected(){}')
            $null=Invoke-ClientRequest $batch -Reject
        } finally {[IO.File]::WriteAllBytes($source,$expected)}
        Test-PluginCase ((Get-BeLocalGitHttpState $service).Requests -eq $before) 'Conflicting index or local damage triggered a download'
        $env:PATH=$path
        $env:WANG_SANDBOX=$sandbox
        $runtime='not-requested'
        if (!$TransportOnly) {
            [IO.File]::WriteAllLines("$consumer/wang.toml",@('[package]','name = "consumer"','version = "0.1.0"','entry = "src/main.wang"','','[dependencies]','alpha = { path = "Libs/0/package" }','bravo = { path = "Libs/1/package" }'))
            [IO.File]::WriteAllLines("$consumer/src/main.wang",@('import alpha;','import bravo;','@Version("1")','fn main(){Assert(alpha.Value()==17 && bravo.Value()==29);Io.Println("two-packages-46");}'))
            $vm=Invoke-BeProcess $wang @('run','src/main.wang') 60 -SlotWaitSeconds 30
            $exe=Invoke-BeBuildBin -Wang $wang -Entry 'src/main.wang' -Root $consumer -OutDir "$work/consumer-bin" -RequireOwnership -TimeoutSeconds 180 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
            $native=Invoke-BeProcess $exe.Exe.FullName @() 60 -SlotWaitSeconds 30
            Test-PluginCase ($vm -contains 'two-packages-46' -and $native -contains 'two-packages-46') 'VM/native consumer mismatch'
            $runtime='VM+native'
        }
        [ordered]@{ok=$true;client='empty PATH';unique=2;entries=3;peak=$state.Peak;requests=$state.Requests;coldMs=$duration;warmMs=$warm;warmRequests=0;failures=$failed;consumer=$runtime} | ConvertTo-Json -Compress
    } finally { Pop-Location }
} finally {
    $env:PATH=$path;$env:WANG_SANDBOX=$sandbox;$env:WANG_HOME=$oldHome
    try { if ($service) {Stop-BeLocalGitHttp $service} } finally {Close-BeRunCache $lease}
}
