#requires -Version 7.7
# Native document-only probe. No desktop, editor loop, game project code or input.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$wang=Resolve-EditorCompiler
$null=Get-BeGuiRoot
$old=$env:LOCALAPPDATA
$run=New-BeRunCache
$out=$run.FullName
$root=[IO.Directory]::CreateDirectory("$out/Recovery Test").FullName
Push-Location "$PSScriptRoot/.."
try {
    foreach($folder in 'assets','src'){[void][IO.Directory]::CreateDirectory("$root/$folder")}
    [IO.File]::WriteAllText("$root/.recovery-test",'1')
    [IO.File]::WriteAllText("$root/blackengine.project.json",'{"format":"blackengine.project/1","template":"demo3d","entry":"src/main.wang","graph":"assets/game.graph.json","scene":"assets/main.scene"}')
    [IO.File]::WriteAllText("$root/assets/game.graph.json",'{}')
    [IO.File]::WriteAllText("$root/src/main.wang",'')
    $game="$root/game.settings.json"
    $original='{"format":"be.game/1","title":"Original","speed":1,"palette":0}'
    [IO.File]::WriteAllText($game,$original)
    Copy-Item "$PSScriptRoot/headless/main.scene" "$root/assets/main.scene"
    $null=Invoke-BeProcess $wang @('build-bin','tests/recovery_storage.wang','--backend','native','--no-plugins','-o',"$out/bin") 180 -SlotWaitSeconds 30
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
    foreach($phase in 'checkpoint','stale','recover'){
        $expected=$original
        if($phase -eq 'stale'){$expected=$original.Replace('Original','External')}
        if($phase -ne 'checkpoint'){[IO.File]::WriteAllText($game,$expected)}
        $result=Invoke-BeProcess "$out/bin/BlackEngine-Editor.exe" @($root,$phase) 45 -SlotWaitSeconds 30
        if($phase -eq 'recover'){
            if($result -notcontains 'PASS'){throw 'Incomplete recovery'}
            $expected=$original.Replace('Original','第二版')
        }
        if([IO.File]::ReadAllText($game) -cne $expected){throw "Settings changed during $phase"}
        if((Get-FileHash "$root/assets/main.scene").Hash -ne (Get-FileHash "$PSScriptRoot/headless/main.scene").Hash){throw 'Scene changed'}
    }
    @{ok=$true;scope='recovery-storage';processes=3;documents=2} | ConvertTo-Json -Compress
} finally {$env:LOCALAPPDATA=$old;Pop-Location;Close-BeRunCache $run}
