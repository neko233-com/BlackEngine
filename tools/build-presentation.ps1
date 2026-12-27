#requires -Version 7.7
param([Parameter(Mandatory)][string]$OutFile,[ValidateSet('server','ios','android')][string]$Target='server')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$output=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if(![IO.Directory]::Exists([IO.Path]::GetDirectoryName($output)) -or [IO.Path]::Exists($output)){
    throw 'Presentation archive requires a new file in a prepared export folder'
}
$entry=Join-Path $PSScriptRoot 'ios/PresentationRuntime.wang'
$wang=Get-Wang
$compilerHash=(Get-FileHash -LiteralPath $wang -Algorithm SHA256).Hash
$run=New-BeRunCache
try{
    $staged=Join-Path $run.FullName 'presentation.wanglib'
    $null=Invoke-BeProcess $wang @('check',$entry,'--ownership') 90 -SlotWaitSeconds 30
    $null=Invoke-BeProcess $wang @('build-lib',$entry,'-o',$staged,'--target',$Target) 150 -SlotWaitSeconds 30
    $pack=Get-Content -LiteralPath "$($run.FullName)/presentation.pack.json" -Raw | ConvertFrom-Json
    $execution=$pack.execution
    if($pack.archive -cne 'wanglib/1' -or $pack.target -cne "wanglib-$Target" -or
       !$execution.wbc_complete -or $execution.native_slab_present -or
       $execution.skipped_functions -ne 0 -or $execution.unresolved_methods -ne 0 -or
       ($Target -eq 'ios' -and (!$execution.apple_pure_interpreter_required -or $execution.hot_update_native_allowed))){
        throw "Presentation runtime requires complete interpreter WBC for $Target"
    }
    if((Get-FileHash -LiteralPath $wang -Algorithm SHA256).Hash -cne $compilerHash){
        throw 'Wang Release changed during presentation archive staging'
    }
    $item=Get-Item -LiteralPath $staged -Force
    if($item.LinkType -or $item.PSIsContainer -or $item.Length -lt 8 -or $item.Length -gt 4MB){
        throw 'Invalid bounded presentation archive'
    }
    $stream=[IO.File]::OpenRead($item.FullName)
    try{
        $magic=[byte[]]::new(8)
        $stream.ReadExactly($magic)
        if([Text.Encoding]::ASCII.GetString($magic) -cne 'WANGWBC1'){throw 'Presentation archive has invalid WBC magic'}
    }finally{$stream.Dispose()}
    [IO.File]::Copy($staged,$output,$false)
    [ordered]@{sha256=(Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash.ToLowerInvariant()
        bytes=$item.Length;methods=$execution.wbc_methods;target=$pack.target}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $run}
