#requires -Version 7.7
# Dot source after scripts/guard.ps1. The optional downloader is a native
# Wang program. This host never runs git or executes downloaded sources.
function Get-BePluginClient([string]$Work) {
    $installed=Get-BeInstalledApp 'fetch'
    if ($installed) {return $installed.path}
    if (Get-BeInstalledBundle) {throw 'This desktop profile omits the optional WangFetch downloader.'}
    return (New-BePluginSourceClient $Work (Get-Wang)).path
}

function New-BePluginSourceClient([string]$Work,[string]$Wang) {
    $language=[IO.Path]::GetFullPath("$PSScriptRoot/../../wang")
    $builder=Resolve-BeRegularFile 'scripts/wang-fetch.ps1' $language
    if (!$builder) {throw 'Missing WangFetch. Select the downloader component or prepare ../wang/tools/wang-fetch.'}
    $destination=Join-Path $Work 'fetch-bin'
    $shell=Join-Path $PSHOME (Get-BeExecutableName 'pwsh')
    $options=@('-NoProfile','-NonInteractive','-File',$builder,'-WangExe',$Wang,'-OutDir',$destination)
    $raw=@(Invoke-BeProcess $shell $options 450 -SlotWaitSeconds 30)
    if ($raw.Count -ne 1) {throw 'Unexpected WangFetch build output'}
    $result=$raw[0] | ConvertFrom-Json -DateKind String
    $file=Resolve-BeRegularFile (Get-BeExecutableName 'wang-fetch') $destination
    if (!$file -or $result.ok -ne $true -or $result.executable -cne $file -or
        $result.sha256 -cnotmatch '^[0-9a-f]{64}$' -or (Get-FileHash -LiteralPath $file).Hash -ne $result.sha256) {
        throw 'Unexpected WangFetch executable or digest'
    }
    @{path=$file;sha256=$result.sha256}
}

function Invoke-BePluginClient([string[]]$Arguments) {
    if ($Arguments.Count -lt 2 -or $Arguments[0] -cnotin 'inspect','fetch','batch','verify') {
        throw 'Usage: be plugin inspect|fetch URL [--tag TAG | --branch BRANCH] [--mirror URL] [--commit SHA --into DIR] or be plugin batch LOCK.json --into DIR [--jobs 1..4] or be plugin verify LOCK.json --into DIR'
    }
    $lease=New-BeRunCache
    try {
        $client=Get-BePluginClient $lease.FullName
        Invoke-BeProcess $client $Arguments 600 -SlotWaitSeconds 30
    } finally { Close-BeRunCache $lease }
}
