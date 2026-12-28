#requires -Version 7.7
param([switch]$Player,[switch]$Launch)
$ErrorActionPreference='Stop'
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
$lease=New-BeRunCache
$project="$($lease.FullName)/Game"
$desk="$engine/editor/tools/build-desk.ps1"
$before=$env:BLACKENGINE_FEED_PEM;$workers=$env:BLACKENGINE_WORKERS_DIR
function Invoke-Desk([string]$action,$data){
    $edit=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($data|ConvertTo-Json -Compress)))
    & $desk -Project $project -Action $action -Edit $edit | ConvertFrom-Json -AsHashtable
}
function Reject([scriptblock]$work,[string]$pattern){
    try {& $work |Out-Null} catch {if($_.Exception.Message -notmatch $pattern){throw};return}
    throw "Expected $pattern"
}
try {
    $env:BLACKENGINE_WORKERS_DIR="$($lease.FullName)/workers"
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -Project $project -ScenePreset gameplay | Out-Null
    $original=(Get-FileHash "$project/player.settings.json").Hash
    $info=Invoke-Desk Inspect @{}
    if($info.scenes.Count -lt 2 -or $info.revision -ne 'new'){throw 'Scene discovery'}
    $config=@{target=$info.hostTarget;group='night';development=$true;revision='new'}
    $saved=Invoke-Desk SaveConfig $config
    if(!$saved.config.development -or $saved.config.group -ne 'night'){throw 'Config round trip'}
    Reject {Invoke-Desk SaveConfig $config} 'changed'
    $example=Get-Content "$engine/editor/examples/build-variants.json" -Raw|ConvertFrom-Json -AsHashtable
    $entry=@{draft=$example.variants[2];original='';variantRevision=$info.variantRevision}
    $catalog=Invoke-Desk SaveVariant $entry
    Reject {Invoke-Desk SaveVariant $entry} 'catalog changed'
    $entry.variantRevision=$catalog.variantRevision;$entry.original=$entry.draft.id
    $entry.draft.title='星轨审核版'
    $catalog=Invoke-Desk SaveVariant $entry
    if($catalog.variants[0].title -cne $entry.draft.title){throw 'Variant update failed'}
    Reject {Invoke-Desk SaveConfig @{variant='orbit-cn';target='web';group='main';development=$true;revision=$saved.revision}} 'Review builds'
    $entry.variantRevision=$catalog.variantRevision;$entry.original='';$entry.draft=$example.variants[3]
    $null=Invoke-Desk SaveVariant $entry
    Reject {Invoke-Desk SaveConfig @{variant='orbit-government';target='ios';group='main';development=$false;revision=$saved.revision}} 'platform'
    Reject {Invoke-Desk Register @{name='qa';url='http://example.org'}} 'HTTPS'
    $null=Invoke-Desk Register @{name='qa';url='http://127.0.0.1:7354'}
    if((Invoke-Desk Workers @{}).workers.Count -ne 1){throw 'Worker registration'}
    $null=Invoke-Desk Forget @{worker='qa'}
    # Simulate a broken optional registry. It must not affect the local
    # inspector, signing or Player build path.
    $env:BLACKENGINE_WORKERS_DIR="$project/unsafe-registry"
    if((Invoke-Desk Inspect @{}).Contains('workers')){throw 'Local inspection touched the registry'}
    Reject {Invoke-Desk Workers @{}} 'outside the project'
    $env:BLACKENGINE_FEED_PEM="$($lease.FullName)/qa.pem"
    $signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
    try {[IO.File]::WriteAllText($env:BLACKENGINE_FEED_PEM,$signer.ExportPkcs8PrivateKeyPem())}finally{$signer.Dispose()}
    $one=Invoke-Desk Update @{version=1;baseline=0;rollout=10000}
    $cn=Invoke-Desk Update @{version=1;baseline=0;rollout=10000;variant='orbit-cn';target='web'}
    $government=Invoke-Desk Update @{version=1;baseline=0;rollout=10000;variant='orbit-government';target='web'}
    if($cn.source.applicationId -cne 'com.example.orbit' -or $cn.scope -ceq $government.scope -or
       $cn.output -ceq $government.output -or $cn.output -ceq $one.output){throw 'Mixed review channels'}
    $graph="$project/assets/game.graph.json"
    $content=Get-Content $graph -Raw |ConvertFrom-Json -AsHashtable
    $content.assets.sunset.rgb='54FF66'
    [IO.File]::WriteAllText($graph,($content|ConvertTo-Json -Depth 12))
    $two=Invoke-Desk Update @{version=2;baseline=1;rollout=500}
    if($two.release.changed -ne 1 -or $two.release.reused -lt 1 -or @(Get-ChildItem $two.output -Filter '*.bechunk').Count -ne 1){throw 'Delta should only contain new tint'}
    $full=Join-Path (Split-Path $two.output) feed
    foreach($file in Get-ChildItem $full -File){
        $candidate=Join-Path $two.output $file.Name
        if(![IO.File]::Exists($candidate)){$candidate=Join-Path $one.output $file.Name}
        if((Get-FileHash $candidate).Hash -ne (Get-FileHash $file.FullName).Hash){throw 'Delta reconstruction mismatch'}
    }
    Reject {Invoke-Desk Update @{version=2;baseline=1;rollout=10000}} 'must increase'
    $third=Invoke-Desk Update @{version=3;baseline=2;rollout=10000}
    if($third.release.changed -ne 0 -or $third.history.Count -ne 3){throw 'Metadata-only release failed'}
    $rollback=Invoke-Desk Restore @{version=4;baseline=1;rollout=10000}
    if($rollback.release.catalog -cne $one.release.catalog -or $rollback.release.restoredFrom -ne 1){throw 'Restore failed'}
    $null=Invoke-Desk Update @{version=5;baseline=4;rollout=10000}
    [IO.File]::WriteAllText((Get-ChildItem $one.output -Filter '*.bechunk')[0].FullName,'broken')
    Reject {Invoke-Desk Update @{version=6;baseline=1;rollout=10000}} 'Damaged baseline'
    if($Player -or $Launch){
        if(!$IsMacOS){throw 'Metal readback requires macOS'}
        $operation=if($Launch){'BuildRun'}else{'Build'}
        $out=(Invoke-Desk $operation $config).output
        $app="$out/BlackEngine.app/Contents"
        if($Launch){
            $deadline=[DateTime]::UtcNow.AddSeconds(15)
            do{
                Start-Sleep -Milliseconds 250
                $instance=Get-Process -Name BlackEngine -ErrorAction SilentlyContinue | Where-Object Path -CEQ "$app/MacOS/BlackEngine"
            }while(!$instance -and [DateTime]::UtcNow -lt $deadline)
            if(!$instance){throw 'Build And Run did not launch the new app'}
            try{
                Start-Sleep -Seconds 2
                if($instance.HasExited){throw 'New Player exited prematurely'}
                "PASS Build And Run PID $($instance.Id)"
            }finally{
                if(!$instance.HasExited){$instance.Kill();$instance.WaitForExit()}
            }
        }
        $wbc="$app/Resources/gameplay.wanglib"
        Invoke-BeProcess "$app/MacOS/BlackEngine" @('--headless',"$app/Frameworks/libwang_embed.dylib",$wbc,"$app/Resources/default.bemesh","$($lease.FullName)/frame.bmp") 60 -SlotWaitSeconds 30
        . "$engine/scripts/bmp.ps1"
        [void][IO.Directory]::CreateDirectory("$engine/build/shots")
        Convert-BeBmpToPng "$($lease.FullName)/frame.bmp" "$engine/build/shots/build-config-night.png"
    }
    if((Get-FileHash "$project/player.settings.json").Hash -ne $original){throw 'Changed project identity'}
    "PASS Config, Worker registry, signed releases, changed chunks, corruption rejection, identity"
}finally{
    $env:BLACKENGINE_FEED_PEM=$before;$env:BLACKENGINE_WORKERS_DIR=$workers
    Close-BeRunCache $lease
}
