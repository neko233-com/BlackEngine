#requires -Version 7.7
# Temporary local Git fixture only. No branch switches or network transport.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
. "$engine/editor/tools/build-helpers.ps1"
. "$engine/editor/tools/build-snapshot.ps1"
$run=New-BeRunCache
$project="$($run.FullName)/game"
$store=[IO.Directory]::CreateDirectory("$($run.FullName)/objects").FullName
function FixtureGit([string[]]$a){
    $output=& git -C $project -c core.hooksPath=/dev/null -c user.name=Fixture -c user.email=test@example.invalid @a
    if($LASTEXITCODE){throw "Fixture git failed: $($a[0])"}
    $output
}
function Snapshot($spec){
    $s=New-BuildSnapshot $project $store (Get-SourceOptions $spec) $null
    $dest="$($run.FullName)/copy-$([guid]::NewGuid())"
    $m=Restore-BuildSnapshot $store $s.id $dest
    @{snap=$s;manifest=$m;path=$dest}
}
function Reject($op,$message){
    try{& $op |Out-Null}catch{if($_.Exception.Message -notmatch $message){throw};return}
    throw "Missing rejection $message"
}
try{
    [void][IO.Directory]::CreateDirectory("$project/assets")
    [void][IO.Directory]::CreateDirectory("$project/src")
    foreach($file in 'blackengine.project.json','player.settings.json','game.settings.json','assets/game.graph.json'){
        [IO.File]::WriteAllText("$project/$file",'{}')
    }
    [IO.File]::WriteAllText("$project/.gitignore","assets/ignored.bin`n")
    [IO.File]::WriteAllText("$project/src/gameplay.wang",'v1')
    [IO.File]::WriteAllText("$project/assets/delete.bin",'remove')
    [IO.File]::WriteAllBytes("$project/assets/图集.bin",[byte[]]::new(70000))
    FixtureGit @('init','-b','main')|Out-Null
    FixtureGit @('add','.')|Out-Null
    FixtureGit @('commit','--no-gpg-sign','-m','Fixture base')|Out-Null
    $one=FixtureGit @('rev-parse','HEAD')
    FixtureGit @('branch','release/one')|Out-Null
    [IO.File]::WriteAllText("$project/src/gameplay.wang",'v2')
    FixtureGit @('add','src/gameplay.wang')|Out-Null
    FixtureGit @('commit','--no-gpg-sign','-m','Fixture main')|Out-Null
    $head=FixtureGit @('rev-parse','HEAD')
    [IO.File]::Delete("$project/assets/delete.bin")
    [IO.File]::WriteAllText("$project/assets/new.bin",'added')
    [IO.File]::WriteAllText("$project/assets/ignored.bin",'ignored')
    [IO.File]::WriteAllText("$project/assets/test.pem",'excluded')
    [IO.File]::WriteAllText("$project/src/staged.wang",'staged')
    FixtureGit @('add','src/staged.wang')|Out-Null
    $bytes=[byte[]]::new(70000);$bytes[40211]=173
    [IO.File]::WriteAllBytes("$project/assets/图集.bin",$bytes)
    $before=FixtureGit @('status','--porcelain')
    $pinned=Snapshot @{branch='release/one'}
    FixtureGit @('remote','add','origin','git@example.invalid:game.git')|Out-Null
    Reject {Snapshot @{branch='origin/main'}} 'HTTPS origin'
    if($pinned.snap.commit -cne $one -or [IO.File]::ReadAllText("$($pinned.path)/src/gameplay.wang") -cne 'v1'){throw 'Wrong branch'}
    $fixed=Snapshot @{commit=$one;branch='main';edits=$true}
    $path=$fixed.path
    if(![IO.File]::Exists("$path/src/staged.wang") -or ![IO.File]::Exists("$path/assets/new.bin") -or
        [IO.File]::Exists("$path/assets/delete.bin") -or [IO.File]::Exists("$path/assets/test.pem") -or
        [IO.File]::Exists("$path/assets/ignored.bin") -or [IO.File]::ReadAllBytes("$path/assets/图集.bin")[40211] -ne 173){throw 'Overlay mismatch'}
    $local=Snapshot @{}
    if($local.snap.commit -cne $head -or [IO.File]::ReadAllText("$($local.path)/src/gameplay.wang") -cne 'v2'){throw 'Wrong working copy'}
    if(((FixtureGit @('status','--porcelain')) -join '|') -cne ($before -join '|')){throw 'Index modified'}
    [IO.File]::WriteAllText("$project/src/gameplay.wang",'edited')
    Reject {Snapshot @{branch='release/one';edits=$true}} 'conflicts'
    Reject {Snapshot @{branch='release/one';commit=$head}} 'merge-base'
    Reject {Snapshot @{branch='--bad'}} 'Invalid Git branch'
    [IO.File]::WriteAllText("$project/assets/config.json",'{"client_secret":"do-not-sync"}')
    Reject {Snapshot @{}} 'credential'
    foreach($bad in '../a','assets/../../outside.bin','assets/Editor/secret.json','tests/x.wang','assets/_tmp/file.bin','src/qa.test.wang'){
        if(Test-BuildFile $bad){throw "Unsafe path: $bad"}
    }
    [IO.File]::WriteAllText("$store/$($fixed.snap.id)",'bad')
    Reject {Restore-BuildSnapshot $store $fixed.snap.id "$path-bad"} 'Damaged'
    'PASS branch, pinned commit, staged, untracked, deletion, binary delta, conflicting overlay, secrets and corruption'
}finally{Close-BeRunCache $run}
