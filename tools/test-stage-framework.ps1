#requires -Version 7.5
# Isolated boundary checks. Pass -Framework <checkout> to also exercise the
# real installer and (Windows x64) interpreter + native import path.
param([string]$Framework)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$base=[IO.Directory]::CreateTempSubdirectory('be-stage-fw-')
$helper="$PSScriptRoot/stage-framework.ps1"
$engine="$PSScriptRoot/../wang.toml"
$vendor='vendor/Framework233-BlackEngine'
$dep='fw = { path = "vendor/Framework233-BlackEngine" }'
$package=@('[package]','name = "sample"','version = "1.0.0"','entry = "src/main.wang"')
$projectManifest=$package+@('[dependencies]',$dep)
$fwManifest=@('[package]','name = "Framework233-BlackEngine"','version = "0.1.0"','entry = "src/Lib.wang"')
$count=0

function Run-Stage([string]$Project,[string]$Stage) {
    if (@(& $helper -Project $Project -Stage $Stage).Count) {throw 'Unexpected stage output'}
}
function Reject([string]$Case,[scriptblock]$Tamper) {
    $p="$base/$Case/project"
    $v="$p/$vendor"
    $s="$base/$Case/stage"
    [void][IO.Directory]::CreateDirectory("$v/src")
    [void][IO.Directory]::CreateDirectory($s)
    $projectManifest | Set-Content -LiteralPath "$p/wang.toml"
    $fwManifest | Set-Content -LiteralPath "$v/wang.toml"
    'pub fn example() -> int { return 1; }' | Set-Content -LiteralPath "$v/src/Lib.wang"
    & $Tamper
    $before=if ([IO.File]::Exists("$s/wang.toml")) {(Get-FileHash -LiteralPath "$s/wang.toml").Hash}
    try { & $helper -Project $p -Stage $s }
    catch {
        $after=if ([IO.File]::Exists("$s/wang.toml")) {(Get-FileHash -LiteralPath "$s/wang.toml").Hash}
        if ([IO.Path]::Exists("$s/$vendor") -or $before -cne $after) {
            throw "Failure published partial output: $Case"
        }
        $script:count++
        return
    }
    throw "Accepted invalid input: $Case"
}
try {
    $p="$base/游戏 sample"
    $v="$p/$vendor"
    $s="$base/normal"
    [void][IO.Directory]::CreateDirectory("$p/src")
    [void][IO.Directory]::CreateDirectory($s)
    Run-Stage $p $s
    if ([IO.Path]::Exists("$s/wang.toml")) {throw 'Missing manifest generated a dependency'}
    Copy-Item -LiteralPath $engine -Destination $s
    $original=(Get-FileHash -LiteralPath "$s/wang.toml").Hash
    # A stray vendor directory or a mention outside dependencies does not
    # enable fw, even in a project with other packages and build hooks.
    [void][IO.Directory]::CreateDirectory($v)
    $package+@('[dependencies]','other = { path = "../missing" }',"# $dep",'[build]','before = "fw.wang"') |
        Set-Content -LiteralPath "$p/wang.toml"
    Run-Stage $p $s
    if ([IO.Path]::Exists("$s/vendor") -or (Get-FileHash -LiteralPath "$s/wang.toml").Hash -cne $original) {
        throw 'Undeclared fw changed the build'
    }
    if ($Framework) {
        & "$Framework/tools/framework.ps1" -Action Install -Project $p | Out-Null
    } else {
        [void][IO.Directory]::CreateDirectory("$v/src")
        $fwManifest | Set-Content -LiteralPath "$v/wang.toml"
        'pub fn example() -> int { return 1; }' | Set-Content -LiteralPath "$v/src/Lib.wang"
        $dep+' # local' | Add-Content -LiteralPath "$p/wang.toml" # [build] only
        Run-Stage $p $s
        if ([IO.Path]::Exists("$s/vendor")) {throw 'Wrong table activated fw'}
        $projectManifest+@('[build]','before = "fw.wang"') | Set-Content -LiteralPath "$p/wang.toml" -Encoding utf8BOM
    }
    'pub fn LocalEdit() -> int { return 37; }' | Set-Content -LiteralPath "$v/src/Local.wang"
    'not packaged' | Set-Content -LiteralPath "$v/src/extra.txt","$v/extra.wang"
    $header=[IO.File]::ReadAllText($engine).Split('[dependencies]',[StringSplitOptions]::None)[0]
    $expected=$header+'[dependencies]'+[char]10+$dep+[char]10
    foreach ($stage in $s,"$base/empty") {
        [void][IO.Directory]::CreateDirectory("$stage/src")
        Run-Stage $p $stage
        if ([IO.File]::ReadAllText("$stage/wang.toml") -cne $expected -or
            [IO.Path]::Exists("$stage/$vendor/src/extra.txt") -or [IO.Path]::Exists("$stage/$vendor/extra.wang")) {
            throw 'Stage must only declare the project-owned framework dependency'
        }
        foreach ($f in Get-ChildItem -LiteralPath "$v/src" -File -Filter '*.wang') {
            if ((Get-FileHash -LiteralPath $f.FullName).Hash -cne (Get-FileHash -LiteralPath "$stage/$vendor/src/$($f.Name)").Hash) {
                throw "Local source not preserved: $f"
            }
        }
    }
    if ($Framework) {
        . "$PSScriptRoot/wang.ps1"
        $wang=Get-Wang
        $entry="$s/src/WindowsPlayer.wang"
        @'
import fw;
fn main() {
    const p = fw.InputPlayerNew();
    Assert(fw.InputMaskBind(p.actions, 2, "right"));
    Assert(fw.InputMaskFrame(p.actions, 1, 2));
    Io.Println("fw-input-ok");
}
'@ | Set-Content -LiteralPath $entry
        try { $vm=Invoke-BeProcess $wang @('run',$entry) 120 }
        catch { throw "Interpreter fw import failed: $_" }
        if ($vm -cne 'fw-input-ok') {throw 'Interpreter fw import failed'}
        try { Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir "$s/bin" -Root $s -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 600 }
        catch { throw "Native fw import failed: $_" }
        try { $fwExe=Get-BeExecutableName 'blackengine'; $native=Invoke-BeProcess "$s/bin/$fwExe" @() 120 }
        catch { throw "Native fw output differs: $_" }
        if ($native -cne $vm) {throw 'Native fw output differs'}
    }

    Reject external { $package+@('[dependencies]','fw = { path = "../Framework233-BlackEngine" }') | Set-Content "$p/wang.toml" }
    Reject escape { $package+@('[dependencies]','fw = { path = "vendor/../Framework233-BlackEngine" }') | Set-Content "$p/wang.toml" }
    Reject git { $package+@('[dependencies]','fw = { git = "unreachable", tag = "v1" }') | Set-Content "$p/wang.toml" }
    Reject duplicate { $dep | Add-Content "$p/wang.toml" }
    Reject table { '[dependencies]' | Add-Content "$p/wang.toml" }
    Reject nested { $package+@('[dependencies.fw]','path = "vendor/Framework233-BlackEngine"') | Set-Content "$p/wang.toml" }
    Reject dotted { $package+@('[dependencies]','fw.path = "vendor/Framework233-BlackEngine"') | Set-Content "$p/wang.toml" }
    Reject inline { 'dependencies = { fw = { path = "vendor/Framework233-BlackEngine" } }' | Set-Content "$p/wang.toml" }
    Reject multiline { 'description = """' | Add-Content "$p/wang.toml" }
    Reject alias { '"fw" = "another"' | Add-Content "$p/wang.toml" }
    Reject missing { [IO.File]::Delete("$v/wang.toml") }
    Reject noEntry { [IO.File]::Delete("$v/src/Lib.wang") }
    Reject hooks { @('[build]','before = "bad.wang"') | Add-Content "$v/wang.toml" }
    Reject transit { @('[dependencies]','evil = "other"') | Add-Content "$v/wang.toml" }
    Reject subdir { [void][IO.Directory]::CreateDirectory("$v/src/subdir") }
    Reject invalidName { 'bad' | Set-Content "$v/src/bad.name.wang" }
    Reject oversize { [IO.File]::WriteAllBytes("$v/src/large.wang",[byte[]]::new(4MB+1)) }
    Reject aggregate { foreach ($i in 1..4) {[IO.File]::WriteAllBytes("$v/src/file$i.wang",[byte[]]::new(4MB))} }
    Reject count { foreach ($i in 1..512) {[IO.File]::WriteAllText("$v/src/file$i.wang",'')} }
    Reject reused { [void][IO.Directory]::CreateDirectory("$s/vendor") }
    Reject wrongStage { $package | Set-Content "$s/wang.toml" }
    Reject extraStageDependency {
        [IO.File]::WriteAllText("$s/wang.toml",[IO.File]::ReadAllText($engine)+[char]10+'extra = { path = "external" }')
    }
    Reject changedSpineOrigin {
        [IO.File]::WriteAllText("$s/wang.toml",[IO.File]::ReadAllText($engine).Replace('BlackEngine-Spine2D','Other-Spine2D'))
    }
    if ((Get-FileHash -LiteralPath $engine).Hash -cne $original) {throw 'Framework staging modified the engine manifest'}
    if ($IsWindows) {
        Reject linkedSource {
            [IO.Directory]::Move("$v/src","$p/external")
            New-Item -ItemType Junction -Path "$v/src" -Target "$p/external" | Out-Null
        }
        Reject linkedManifest { New-Item -ItemType HardLink -Path "$p/alias.toml" -Target "$p/wang.toml" | Out-Null }
        Reject junction { New-Item -ItemType Junction -Path "$v/src/linked" -Target $s | Out-Null }
        Reject hardlink { New-Item -ItemType HardLink -Path "$v/src/linked.wang" -Target "$v/wang.toml" | Out-Null }
    }
    "stage-framework: no-op + engine + gameplay-only stages OK; $count rejected; installer/native=$([bool]$Framework)"
} finally {
    if ($base.Parent.FullName -ne [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -or
        $base.Name -notlike 'be-stage-fw-*' -or ($base.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Unexpected scratch location: $base"
    }
    $base.Delete($true)
}
