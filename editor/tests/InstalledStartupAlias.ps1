#requires -Version 7.7
# Run only with an explicitly trusted, unpacked Full tree from this revision.
param(
    [Parameter(Mandatory)][string]$TrustedFull,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$DistributionSha256
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../scripts/guard.ps1"
. "$PSScriptRoot/../../scripts/desktop-distribution.ps1"
if ((Get-BeBootstrapTarget) -cne 'windows-x64') {throw 'This check requires Windows x64'}
$source=(Get-Item -LiteralPath $TrustedFull).FullName
$manifest=Join-Path $source 'distribution.json'
Assert-BeRuntimePath $manifest
if (([IO.FileInfo]$manifest).Length -gt 1MB -or (Get-BeRuntimeHash $manifest) -ne $DistributionSha256) {
    throw 'Expected a trusted distribution.json digest'
}
$doc=[IO.File]::ReadAllText($manifest) | ConvertFrom-Json -AsHashtable
$plan=Get-BeDesktopPlan -Target windows-x64 -Profile Full -WithModel:$doc.withModel -WithDownloader:$doc.withDownloader
$checked=Test-BeDesktopInstallation $plan $source
if ($checked.sha256 -ne $DistributionSha256) {throw 'Distribution changed during verification'}
$rootExe='BlackEngine-Editor.exe'
$bin='bootstrap/windows-x64/bin'
if ($plan.launcher -cne "$bin/Editor.exe" -or $doc.files[$rootExe] -cne $doc.files[$plan.launcher]) {throw 'Unexpected Windows Full entry points'}

$lease=New-BeRunCache
$old=@{USERPROFILE=$env:USERPROFILE;PATH=$env:PATH}
try {
    $run=$lease.FullName
    $engine=Join-Path $run '引擎 QA'
    $files=@($rootExe,$plan.launcher,'distribution.json','bootstrap/windows-x64/runtime.json','tools/templates.ps1')
    foreach ($font in $plan.fonts) {$files+="fonts/$font","$bin/fonts/$font"}
    foreach ($leaf in Get-BeDesktopSeedFiles) {$files+="Projects/Demo3D/$leaf"}
    foreach ($item in $files) {
        Copy-BeDesktopFile "$source/$item" "$engine/$item"
        $hash=if ($item -ceq 'distribution.json') {$DistributionSha256} else {$doc.files[$item]}
        if ((Get-BeRuntimeHash "$engine/$item") -ne $hash) {throw "Unexpected copied file $item"}
    }
    $env:USERPROFILE=[IO.Directory]::CreateDirectory("$run/profile").FullName
    $env:PATH=[IO.Directory]::CreateDirectory("$run/empty").FullName
    $expected=Join-Path $env:USERPROFILE 'BlackEngine/Projects/Demo3D'
    Push-Location -LiteralPath $run
    try {
        $create=$true
        foreach ($entry in $rootExe,$plan.launcher) {
            $result=Invoke-BeProcess "$engine/$entry" @('--startup-check') 60 -SlotWaitSeconds 30 | ConvertFrom-Json
            if (!$result.ok -or $result.created -ne $create -or $result.engine.Replace('\','/') -ine $engine.Replace('\','/') -or
                $result.project.Replace('\','/') -ine $expected.Replace('\','/') -or ![IO.File]::Exists("$expected/assets/main.scene")) {
                throw "Unexpected engine or project for $entry"
            }
            $create=$false
        }
        # Change only the copy. The damaged canonical EXE is never launched.
        $env:USERPROFILE=[IO.Directory]::CreateDirectory("$run/rejected").FullName
        foreach ($item in 'fonts/NotoSansSC-Regular.ttf',"$bin/fonts/NotoSerifSC-Regular.ttf",$plan.launcher) {
            $file=Join-Path $engine $item
            $stream=[IO.File]::Open($file,'Open','ReadWrite','None')
            try {
                $byte=$stream.ReadByte()
                $stream.Position=0
                $stream.WriteByte($byte -bxor 1)
            } finally {$stream.Dispose()}
            $output=[Collections.Generic.List[string]]::new()
            try {
                Invoke-BeProcess "$engine/$rootExe" @('--startup-check') 60 -SlotWaitSeconds 30 | ForEach-Object {$output.Add($_)}
                throw "Accepted changed $item"
            } catch {
                if ($_.Exception.Message -notmatch 'failed with exit code 2$' -or
                    ($output -join ' ') -notmatch 'Windows Full editor or private fonts failed verification') {throw}
            }
            if ([IO.Directory]::Exists("$env:USERPROFILE/BlackEngine")) {throw 'Failed startup wrote a user project'}
            [IO.File]::Delete($file)
            Copy-BeDesktopFile "$source/$item" $file
            if ((Get-BeRuntimeHash $file) -cne $doc.files[$item]) {throw "Could not restore test copy $item"}
        }
        [ordered]@{ok=$true;target='windows-x64';created=$true;reused=$true;rejected=3;window=$false} | ConvertTo-Json -Compress
    } finally {Pop-Location}
} finally {
    foreach ($key in $old.Keys) {[Environment]::SetEnvironmentVariable($key,$old[$key])}
    Close-BeRunCache $lease
}
