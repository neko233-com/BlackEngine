#requires -Version 7.7
# Temporary authored game; no project hooks, deployment, player installation,
# IDE, emulator, or remote service. -Build adds WBC and host-native builds.
[CmdletBinding()]
param([switch]$Build,[switch]$Web)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/player-boundary.ps1"
$engine=Split-Path $PSScriptRoot
$lease=New-BeRunCache
$base=$lease.FullName
$game="$base/Game"
$marker='PrivateEditorProbe893'
function Reject([scriptblock]$Call,[string]$Pattern) {
    try { $null=& $Call }
    catch {if($_.Exception.Message -notmatch $Pattern){throw}; return}
    throw "Accepted forbidden player input: $Call"
}
function Check-Bytes([string]$File) {
    $raw=[Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($File))
    foreach ($forbidden in $marker,'EditorProbeClass','EditorProbeCommand','@Editor.','@EditorOnly') {
        if ($raw.Contains($forbidden)) {throw "Found $forbidden in $File"}
    }
}
function Check-Published([string]$Folder) {
    Assert-BePlayerTree $Folder -NoSources
    foreach ($f in Get-ChildItem -LiteralPath $Folder -File -Force -Recurse) {Check-Bytes $f.FullName}
}
function Check-Source([string]$File) {
    $log=[Collections.Generic.List[string]]::new()
    try { Invoke-BeProcess $wang @('check',$File,'--strip-editor') 90 -SlotWaitSeconds 30 |ForEach-Object {$log.Add([string]$_)} }
    catch { throw ($_.Exception.Message+' '+($log -join ' ')) }
}
try {
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Project $game -Id demo2d -ScenePreset gameplay
    $entry="$game/src/gameplay.wang"
    $original=[IO.File]::ReadAllText($entry)
    $annotated=$original.Replace('pub class Session {',@'
@Editor.Inspector("PrivateEditorProbe893")
pub class Session {
    @Editor.Button("PrivateEditorProbe893")
    fn EditorProbeCommand()->string{return "PrivateEditorProbe893";}
    @Editor.Label("PrivateEditorProbe893")
'@)
    if ($annotated -ceq $original){throw 'Expected a Session class in the disposable template'}
    $annotated+="`n@EditorOnly`npub class EditorProbeClass { value:int32; }`n"
    [IO.File]::WriteAllText($entry,$annotated)
    $hash=(Get-FileHash -LiteralPath $entry).Hash
    foreach ($dir in 'Editor','src/Mixed/eDiToR','assets/Editor') {
        [void][IO.Directory]::CreateDirectory("$game/$dir")
        [IO.File]::WriteAllText("$game/$dir/Hook.wang",'pub fn Label()->string{return "PrivateEditorProbe893";}')
    }
    [IO.File]::WriteAllText("$game/Editor/Extensions.wang",'fn main(){Panic("PrivateEditorProbe893");}')
    [IO.File]::WriteAllText("$game/assets/renamed.txt","BEPREVIEW1`n$marker")
    [IO.File]::WriteAllText("$game/assets/Editor/secret.png",$marker)
    Reject { Assert-BePlayerInput "$game/assets/Editor/secret.png" } 'Editor-only'
    Reject { Assert-BePlayerInput "$game/assets/renamed.txt" } 'Editor-only'
    Reject { Assert-BePlayerInput "$game/src/Mixed/eDiToR/Hook.wang" } 'Editor-only'
    Reject { Assert-BePlayerGraph @{format='wang-package-graph/portable-1';ok=$true;graph=@{modules=@(@{identity=@{kind='local';root='.';file='src/Mixed/eDiToR/Hook.wang'}})}} } 'Editor-only'
    $stage=[IO.Directory]::CreateDirectory("$base/stage").FullName
    [void][IO.Directory]::CreateDirectory("$stage/src")
    & "$PSScriptRoot/stage-game.ps1" -Project $game -Stage $stage -ModuleSourcesOnly
    Assert-BePlayerTree $stage
    if ([IO.Path]::Exists("$stage/src/project/Mixed/eDiToR") -or
        ![IO.File]::Exists("$stage/src/project/gameplay.wang")) {throw 'Unexpected gameplay stage'}
    Reject { Assert-BePlayerTree $stage -NoSources } 'Wang source'
    $published=[IO.Directory]::CreateDirectory("$base/published").FullName
    [void][IO.Directory]::CreateDirectory("$published/levels/EDITOR")
    Reject { Assert-BePlayerTree $published } 'Editor-only'
    'PASS stage excludes Editor trees, editor-only inputs, renamed manifests and source in output'
    if ($Build -or $Web){$wang=Get-Wang}
    if ($Build) {
        # Import statements must be checked after resolution, even through a
        # runtime helper, before any packaged image can be accepted.
        [IO.File]::WriteAllText("$game/src/Bridge.wang",'import "../Editor/Hook.wang" as hook; pub fn Label()->string{return hook.Label();}')
        [IO.File]::WriteAllText("$game/src/BadEntry.wang",'import "Bridge.wang" as bridge; fn main(){Io.Println(bridge.Label());}')
        Invoke-BeProcess $wang @('check',"$game/src/BadEntry.wang") 90 -SlotWaitSeconds 30 | Out-Null
        foreach ($name in 'Bridge.wang','BadEntry.wang'){
            Reject { Check-Source "$game/src/$name" } 'E_EDITOR_IMPORT|[Ee]ditor (directory|module|path)'
        }
        foreach ($name in 'Bridge.wang','BadEntry.wang'){[IO.File]::Move("$game/src/$name","$base/$name")}
        'PASS direct and transitive Editor imports rejected'
        $cache="$base/native-cache"
        $native="$game/src/Boundary.wang"
        [IO.File]::WriteAllText($native,@'
@Editor.Label("PrivateEditorProbe893")
class Cue { value:int32; }
fn main(){Io.Println(Reflect.Has("Cue","Editor.Label"));}
'@)
        foreach ($projected in $false,$true,$true) {
            $flags=@('--backend','native','--no-plugins')
            if ($projected) {$flags+='--strip-editor'}
            $built=Invoke-BeBuildBin -Wang $wang -Entry $native -OutDir "$base/native" -Root $game -CacheRoot $cache -ExtraArgs $flags -RequireOwnership -TimeoutSeconds 180 -SlotWaitSeconds 30
            $value=Invoke-BeProcess $built.Exe.FullName @() 30 -SlotWaitSeconds 30
            if ($value -cne $(if ($projected){'false'}else{'true'})) {throw "Incorrect projection: $value"}
            if ($projected){ Check-Bytes $built.Exe.FullName }
        }
        if (!$built.Cached){throw 'Expected the second player build to hit its own native cache'}
        'PASS host-native cache partitions editor and stripped player builds'
        $compiler="$PSScriptRoot/build-wanglib.ps1"
        foreach ($target in 'web','android','ios','windows','macos','linux'){
            $hit=$false
            $dest="$base/modules-$target"
            $manifest=& $compiler -Action Build -Source $game -Out $dest -Platform $target -CacheLease $lease -CacheStatus ([ref]$hit) -WangExe $wang | ConvertFrom-Json -DateKind String
            if ($manifest.platform -cne $target -or $hit){throw "Unexpected $target platform/cache receipt"}
            Check-Published $dest
            "PASS $target gameplay WBC $($manifest.sha256)"
        }
        $hit=$false
        $null=& $compiler -Action Build -Source $game -Out "$base/again" -Platform web -CacheLease $lease -CacheStatus ([ref]$hit) -WangExe $wang
        if (!$hit){throw 'Expected repeat web build to reuse the stripped cache'}
        Check-Published "$base/again"
        'PASS stripped gameplay WBC cache hit'
    }
    if ($Web) {
        $report=& "$PSScriptRoot/export-web.ps1" -Project $game |ConvertFrom-Json -DateKind String
        Check-Published $report.output
        if (![IO.File]::Exists("$($report.output)/gameplay.wasm")) {throw 'Missing gameplay.wasm'}
        "PASS Web export $((Get-FileHash -LiteralPath "$($report.output)/gameplay.wasm").Hash)"
        $mini=& "$PSScriptRoot/mini-game.ps1" -Project $game -Platform wechat -WriteAssetPlan:$false |ConvertFrom-Json -DateKind String
        Check-Published $mini.output
        "PASS WeChat mini-game export $($mini.sha256)"
    }
    if ((Get-FileHash -LiteralPath $entry).Hash -cne $hash){throw 'Build changed the authored gameplay file'}
} finally {Close-BeRunCache $lease}
