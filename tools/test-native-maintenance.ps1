#requires -Version 7.7
# Release-host harness. Exercise the installed entry, not a checkout script.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Engine,[string]$WangExe)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/../editor/tools/resolve-compiler.ps1"
. "$PSScriptRoot/tests/DemoFixture.ps1"
$engineDir=(Get-Item -LiteralPath $Engine).FullName
$be=Join-Path $engineDir (Get-BeExecutableName be)
$compiler=if($WangExe){Resolve-PublishedEditorCompiler $WangExe}else{Resolve-PublishedEditorCompiler}
$mirror=Split-Path $compiler
$lease=New-BeRunCache
$base=$lease.FullName
$environment=@{}
foreach($name in 'PATH','LOCALAPPDATA','BLACKENGINE_RUNTIME_ROOT','BLACKENGINE_OFFLINE','BLACKENGINE_PWSH','WANG_EXE'){
    $environment[$name]=[Environment]::GetEnvironmentVariable($name)
}
function Request([string[]]$Tokens,[switch]$Refuse){
    $raw=& $be @Tokens |Out-String
    if((!$LASTEXITCODE) -eq [bool]$Refuse){throw "Unexpected result for $Tokens : $raw"}
    return ($raw|ConvertFrom-Json -Depth 80 -DateKind String -NoEnumerate)
}
try{
    if(Get-ChildItem -LiteralPath $engineDir -File -Force -Recurse|Where-Object {$_.Name -match '\.(ps1|psm1|psd1)$|^(pwsh|powershell)(\.exe)?$'}){throw 'Unexpected legacy executable'}
    $env:BLACKENGINE_RUNTIME_ROOT="$base/Runtime"
    $env:BLACKENGINE_OFFLINE='1'
    $env:BLACKENGINE_PWSH="$base/never-launch"
    $env:WANG_EXE="$base/not-a-compiler"
    $git=(Get-Command git -CommandType Application|Select-Object -First 1).Source
    $checkout=(Get-Item "$PSScriptRoot/..").FullName
    foreach($id in 'demo2d','demo3d','pet'){Copy-BeDemoFixture $checkout $engineDir $id $git}
    $env:PATH=if($IsWindows){"$env:SystemRoot\System32"}else{'/usr/bin:/bin:/usr/sbin:/sbin'}
    Push-Location $base
    try{
        $catalog=Request @('download','list')
        if($catalog.components.Count -ne 11 -or $catalog.components.id -contains 'pwsh'){throw 'Unexpected component list'}
        $null=Request @('download','install','pwsh') -Refuse
        $null=Request @('legacy','download','install','pwsh') -Refuse
        $status=Request @('legacy','status')
        if(!$status.ok -or $status.compiler.ready){throw 'Unexpected startup state'}
        $null=Request @('new','Test Project')
        $root="$base/Test Project"
        $identity=(Get-FileHash "$root/player.settings.json").Hash
        $null=Request @('agent','tools')
        $null=Request @('editor','inspect',$root,'scene')
        $null=Request @('asset','ensure',$root)
        $before=Request @('asset','resolve',$root,'assets/default.texture.json')
        $plan=Request @('asset','rename',$root,$before.path,'renamed.texture.json','--preview')
        if(!(Test-Path "$root/$($before.path)")){throw 'Preview performed a write'}
        $null=Request @('asset','rename',$root,$before.path,'renamed.texture.json','--apply','--expect',('0'*64)) -Refuse
        $null=Request @('asset','rename',$root,$before.path,'renamed.texture.json','--apply','--expect',$plan.token)
        $after=Request @('asset','resolve',$root,'assets/renamed.texture.json')
        if($before.guid -cne $after.guid -or !(Get-Content "$root/assets/game.graph.json" -Raw).Contains('renamed.texture.json')){throw 'Asset identity or binding changed'}
        $null=Request @('asset','verify',$root)
        $null=Request @('library','verify',"$engineDir/packages/ui-presets",'minimap')
        $null=Request @('library','import',"$engineDir/packages/ui-presets",'minimap',$root)
        $null=Request @('asset','ensure',$root)
        $null=Request @('wang','download','--mirror',$mirror,'--offline')
        $null=Request @('target','Add','-Project',$root,'-Target','snapshot','-Trusted')
        $null=Request @('target','Build','-Project',$root,'-Target','snapshot') -Refuse
        if(Test-Path "$root/build/targets/snapshot/game.scene"){throw 'Unapproved provider invoked'}
        $null=Request @('target','Build','-Project',$root,'-Target','snapshot','-Trusted')
        if(!(Test-Path "$root/build/targets/snapshot/game.scene")){throw 'Provider output missing'}
        $null=Request @('target','Remove','-Project',$root,'-Target','snapshot','-Trusted')
        $null=Request @('skill','list')
        $null=Request @('package','list')
        $null=Request @('package','plan',$root,'input')
        $null=Request @('package','plan',$root,'tween') -Refuse
        $null=Request @('pack','plan')
        $null=Request @('sdk','ensure','SDK_IOS','--sibling-root',$base,'--dry-run')
        if(Test-Path "$base/BlackEngine-SDK-iOS"){throw 'SDK preview wrote files'}
        $null=Request @('diagram','new','Test.diagram.json')
        $null=Request @('diagram','inspect','Test.diagram.json')
        $null=Request @('diagram','svg','Test.diagram.json','flow.svg')
        $null=Request @('diagram','new','Test.diagram.json') -Refuse
        $null=Request @('demo','init','pet',"$base/Pet")
        if(!(Test-Path "$base/Pet/wang.toml")){throw 'Missing standalone demo manifest'}
        $env:LOCALAPPDATA="$base/Local"
        $logs=[IO.Directory]::CreateDirectory("$base/Local/BlackEngine/Editor/logs")
        [IO.File]::WriteAllText("$($logs.FullName)/editor.log","event=open`nprivate text`nevent=info`nevent=save`n")
        $journal=Request @('editor','log','--tail','2')
        if(!$journal.hasOlder -or ($journal.lines -join ',') -cne 'event=info,event=save'){throw 'Unexpected journal output'}
        $null=Request @('editor','log','--archive','8') -Refuse
        $env:LOCALAPPDATA=$environment['LOCALAPPDATA']
        foreach($id in 'demo2d','demo3d'){
            $project="$base/$id"
            $null=Request @('template','init',$id,$project)
            $null=Request @('check',$project)
            $null=Request @('modules','plan',$project)
            if($id -eq 'demo2d'){
                $null=Request @('modules','init',$project)
                $null=Request @('modules','build',$project,"$project/build/modules")
                $null=Request @('modules','verify',"$project/build/modules")
            }
        }
        if((Get-FileHash "$root/player.settings.json").Hash -cne $identity){throw 'Identity changed'}
        $cache="$env:BLACKENGINE_RUNTIME_ROOT/.wang-tmp/be-guard"
        foreach($id in ('a'*32),('b'*32)){
            $folder=[IO.Directory]::CreateDirectory("$cache/run-$id")
            $mark=if($id.StartsWith('a')){"run-$id"}else{'unowned'}
            [IO.File]::WriteAllText("$($folder.FullName)/.be-owner",$mark)
            $folder.LastWriteTimeUtc=[DateTime]::UtcNow.AddDays(-2)
        }
        if((Request @('maintain','--dry-run')).eligible -ne 1 -or (Request @('maintain')).Removed -ne 1 -or
            !(Test-Path "$cache/run-$('b'*32)")){throw 'Unsafe or missing cache maintenance'}
        [ordered]@{ok=$true;shellFiles=0;components=$catalog.components.Count;templates=@('demo2d','demo3d');provider=$true;assetGuid=$true;modules=$true;retention=$true}|ConvertTo-Json -Compress
    }finally{Pop-Location}
}finally{
    foreach($key in $environment.Keys){[Environment]::SetEnvironmentVariable($key,$environment[$key])}
    Close-BeRunCache $lease
}
