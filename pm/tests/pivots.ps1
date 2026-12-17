#requires -Version 7.7
# Keep handoffs and economics consistent when perspective changes twice.
# These are synthetic production records. No asset conversion is implied.
param([string]$Exe="$PSScriptRoot/../../build/pm/blackengine-PM.exe")
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../../scripts/guard.ps1"
$bin=(Get-Item -LiteralPath $Exe).FullName
$lease=New-BeRunCache
try{
    $prefix=@('--agent','--project',$lease.FullName)
    function Read-BoardSection([string]$Section){
        Invoke-BeProcess $bin ($prefix+@('--section',$Section)) 25 | ConvertFrom-Json
    }
    function Write-DecisionBatch([string]$Revision,[array]$Ops){
        $batch=@{expect=$Revision;ops=$Ops} | ConvertTo-Json -Depth 6 -Compress
        $file="$($lease.FullName)/input.jsonl"
        [IO.File]::WriteAllText($file,$batch)
        Invoke-BeProcess $bin ($prefix+@('--pipe')) 25 -InputFile $file | ConvertFrom-Json
    }
    $blank=Read-BoardSection summary
    $initial=Write-DecisionBatch $blank.revision @(
        @{op='put';id='map';role='art';title='横版地图';owner='Atlas';start='2026-12-01';end='2026-12-03';asset='assets/map.png'}
        @{op='detail';id='map';key='model';value='A'}
        @{op='detail';id='map';key='sketch';value='assets/map-draft.png'}
        @{op='put';id='camera';role='code';title='跟随镜头';owner='Iris';start='2026-12-03';end='2026-12-06';depends='map'}
        @{op='detail';id='camera';key='model';value='B'}
        @{op='put';id='qa';role='qa';title='镜头遮挡验收';start='2026-12-07';end='2026-12-08';depends='camera'}
        @{op='tag';path='assets/map.png';tags='2D,地图'}
        @{op='flow';id='in';from='@source';to='背包';resource='钥匙';amount='1';task='map'}
        @{op='flow';id='out';from='背包';to='@sink';resource='钥匙';amount='1';task='map'}
        @{op='history';revisionName='R1';decision='二维横版';taskIds='map,camera,qa'}
    )
    $spatial=Write-DecisionBatch $initial.revision @(
        @{op='history';revisionName='R2';decision='转 3D 地图，重验相机';taskIds='map,camera,qa'}
        @{op='put';id='map';title='立体地图';asset='assets/map.glb'}
        @{op='tag';path='assets/map.glb';tags='3D,地图'}
        @{op='detail';id='map';key='disposition';value='rework'}
        @{op='detail';id='map';key='revisionName';value='R2'}
        @{op='detail';id='map';key='decision';value='重建为立体地图'}
    )
    $impact=Read-BoardSection coordination
    if($impact.affectedCount -ne 2 -or ($impact.impacts[0].affected -join ',') -ne 'camera,qa'){throw 'Transitive impact was lost'}
    $back=Write-DecisionBatch $spatial.revision @(
        @{op='history';revisionName='R3';decision='恢复 2D，取消跟随镜头，测试直接验收地图';taskIds='map,camera,qa'}
        @{op='put';id='map';title='二维地图';asset='assets/map.png';status='done'}
        @{op='detail';id='map';key='revisionName';value='R3'}
        @{op='detail';id='map';key='decision';value='恢复 2D 后完成验证'}
        @{op='detail';id='map';key='evidence';value='review/map.html'}
        @{op='detail';id='map';key='progress';value='100'}
        @{op='detail';id='camera';key='revisionName';value='R3'}
        @{op='detail';id='camera';key='decision';value='采用固定镜头'}
        @{op='detail';id='camera';key='disposition';value='cut'}
        @{op='put';id='qa';title='固定镜头遮挡验收';depends='map'}
    )
    $records=Read-BoardSection history
    $tasks=Read-BoardSection tasks
    $map=Invoke-BeProcess $bin ($prefix+@('--id','map')) 25|ConvertFrom-Json
    $remaining=Read-BoardSection coordination
    if($back.revision -ne $records.revision -or $back.assetCount -ne 2 -or $back.taskCount -ne 3 -or
       ($records.rows.revisionName -join ',') -ne 'R1,R2,R3' -or $tasks.rows[2].blocked -or
       $map.rows[0].details.sketch -ne 'assets/map-draft.png' -or $map.rows[0].details.model -ne 'A' -or
       $map.rows[0].asset -ne 'assets/map.png' -or $remaining.affectedCount -or !(Read-BoardSection economy).balanced){
        throw 'Reverting direction lost a record or left an unresolved dependency'
    }
    'PASS 2D -> 3D -> 2D production records, transitive review, rework evidence, cancelled feature, re-linked QA, flow balance'
}finally{Close-BeRunCache $lease}
