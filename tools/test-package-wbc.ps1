#requires -Version 7.7
# Only compile local, reviewed package entries. No resolver downloads, player
# inventory edits or installation. Run each .wanglib without adjacent source.
[CmdletBinding()]
param([ValidateSet('VFXGraph','SRP','APV','Live2D')][string[]]$Only)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$engine=Split-Path $PSScriptRoot
$wang=Get-Wang
$compiler=Get-BeSha256File $wang
$cases=[ordered]@{
    VFXGraph=@'
    const v=packageApi.Read(packageApi.Sparks());
    Assert(v.ok && v.Send("Hit",1,1,0,0,0) && v.Step(12) && v.Draw(1000));
    Assert(v.Active()==42 && v.stream.Len()==294 && v.Hash()==1153008816);
    Io.Println("particles="+ToString(v.Active())+" hash="+ToString(v.Hash()));
'@
    SRP=@'
    const p=packageApi.New();
    Assert(p.Register("Ink") && p.Register("Bloom"));
    const text=r#"{"format":"blackengine.srp/1","textures":[{"name":"hdr","format":"rgba16f","scale":2}],"passes":[{"name":"Grade","kind":"Ink","reads":["hdr"],"effect":true},{"name":"Half","kind":"Bloom","writes":["hdr"]}]}"#;
    Assert(p.Apply(text,17,9,360));
    Assert(!p.Resize(64,32,360) && p.revision==1);
    Assert(p.plan.order.Join(",")=="Half,Grade" && p.plan.bytes==360);
    Io.Println(p.plan.order.Join(",")+" bytes="+ToString(p.plan.bytes));
'@
    APV=@'
    const v=packageApi.New();
    const text=r#"{"bounds":[0,0,0,8,8,8],"boxes":[],"sky":[0,0],"lights":[[0,8,0,9,16711680,255]]}"#;
    Assert(v.Load(text,0,8) && v.probeCount==8);
    const near=v.Sample(0.0,0.0,0.0,0.0,1.0,0.0,0.0)/65536;
    const mid=v.Sample(4.0,0.0,0.0,0.0,1.0,0.0,0.0)/65536;
    Assert(mid>0 && mid*2>=near-1 && mid*2<=near+1);
    Assert(v.Sample(8.0,0.0,0.0,0.0,1.0,0.0,0.0)==0);
    Io.Println("probes="+ToString(v.probeCount)+" red="+ToString(near)+","+ToString(mid));
'@
    Live2D=@'
    const x=packageApi.ReadExpression(r#"{"Type":"Live2D Expression","Parameters":[{"Id":"Flag","Value":4},{"Id":"Wind","Value":0.5,"Blend":"Multiply"}]}"#);
    const params=packageApi.Parameters();
    Assert(x.ok && params.Set("Flag",10.0) && params.Set("Wind",8.0));
    Assert(params.Apply(x,0.5));
    Assert(params.Get("Flag")==12.0 && params.Get("Wind")==6.0);
    Io.Println("flag="+ToString(params.Get("Flag"))+" wind="+ToString(params.Get("Wind")));
'@
}
$dependencies=@{VFXGraph='vfx';SRP='BlackEngine-RenderGraph'}
function Invoke-Checked([string]$Exe,[string[]]$Argv,[int]$Seconds) {
    $lines=[Collections.Generic.List[string]]::new()
    try { Invoke-BeProcess $Exe $Argv $Seconds -SlotWaitSeconds 30 | ForEach-Object {$lines.Add([string]$_)} }
    catch { throw ($_.Exception.Message+' '+(($lines|Select-Object -Last 10) -join ' ')) }
    return $lines.ToArray()
}
$lease=New-BeRunCache
try {
    $work=$lease.FullName
    $reader=Invoke-BeBuildBin -Wang $wang -Entry "$engine/src/tools/ModulePack.wang" -Root $engine -OutDir "$work/tools" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -SlotWaitSeconds 30
    $detail=Invoke-BeBuildBin -Wang $wang -Entry "$engine/tests/PackageWbcProbe.wang" -Root $engine -OutDir "$work/report" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -SlotWaitSeconds 30
    $failures=[Collections.Generic.List[string]]::new()
    $rows=foreach ($name in $cases.Keys) {
        if ($Only -and $name -notin $Only) { continue }
        $project="$work/$name"
        $play=[IO.Directory]::CreateDirectory("$work/run-$name").FullName
        $null=[IO.Directory]::CreateDirectory("$project/src")
        # Stage only manifests and production modules. Any generated lock
        # belongs to this lease, never to the source package or engine.
        $packages=@("BlackEngine-$name")
        if ($dependencies.ContainsKey($name)) { $packages+=$dependencies[$name] }
        foreach ($dir in $packages) {
            $source="$engine/packages/$dir"
            $target=[IO.Directory]::CreateDirectory("$project/packages/$dir/src").Parent.FullName
            [IO.File]::Copy("$source/wang.toml","$target/wang.toml")
            foreach ($item in Get-ChildItem -LiteralPath "$source/src" -File -Filter '*.wang') {
                if ($item.LinkType) {throw 'Expected regular package source'}
                [IO.File]::Copy($item.FullName,"$target/src/$($item.Name)")
            }
        }
        [IO.File]::WriteAllLines("$project/wang.toml",@('[package]','name = "probe"','version = "0.1.0"','entry = "src/main.wang"','[dependencies]',('packageApi = { path = "packages/BlackEngine-'+$name+'" }')))
        $header=@('import packageApi;','@Version("1")')
        $body=@($cases[$name],'}')
        [IO.File]::WriteAllLines("$project/src/main.wang",$header+@('pub fn Probe(){')+$body)
        try {
            Push-Location -LiteralPath $project
            try {
                $null=Invoke-Checked $wang @('check','src/main.wang','--ownership') 60
                $null=Invoke-Checked $wang @('build-lib','.','--target','server','-o','probe.wanglib') 120
                # ModulePack.archive binds the sidecar to the WbcModules report
                # (including program, module inventory and code completeness).
                $proof=Invoke-Checked $reader.Exe.FullName @('archive','probe.wanglib','probe.pack.json','server') 45 | ConvertFrom-Json -DateKind String
                $pack=Get-Content -LiteralPath 'probe.pack.json' -Raw | ConvertFrom-Json -DateKind String
                if (!$proof.ok -or !$proof.wbcComplete -or $proof.format -cne 'WANGWBC1') {
                    $names=Invoke-Checked $detail.Exe.FullName @('rejected') 45
                    throw "Incomplete WBC: $($proof.blocked) $($pack.execution|ConvertTo-Json -Compress) $names"
                }
                # A library exports Probe. The executable entry has exactly
                # the same body. It is compiled separately to include main.
                [IO.File]::WriteAllLines("$project/src/main.wang",$header+@('fn main(){')+$body)
                $vm=@(Invoke-Checked $wang @('run','src/main.wang') 60)
                if ($vm.Count -ne 1 -or !$vm[0]) { throw 'Missing or ambiguous fixture result' }
                $null=Invoke-Checked $wang @('build-bin','src/main.wang','--backend','vm','-o','bin') 90
                $bundle=Get-Item -LiteralPath "bin/$(Get-BeExecutableName 'probe')"
                if ($bundle.PSIsContainer -or $bundle.LinkType -or $bundle.Length -gt 256MB) { throw 'Expected a regular VM bundle' }
                [IO.File]::Move($bundle.FullName,"$project/bundle.bin")
                $image=Invoke-Checked $detail.Exe.FullName @('extract') 60
                [IO.File]::Move("$project/program.wanglib","$play/program.wanglib")
                if ((Get-BeSha256File "$play/program.wanglib") -cne $image) {throw 'Executable image mismatch'}
            } finally { Pop-Location }
            Push-Location -LiteralPath $play
            try {
                $output=@(Invoke-Checked $wang @('run','program.wanglib') 60)
                if ($output.Count -ne 1 -or $output[0] -cne $vm[0]) {throw "WBC output differs: $output vs $vm"}
            } finally { Pop-Location }
            [ordered]@{name=$name;ok=$true;modules=$proof.compiled.Count;methods=$pack.execution.wbc_methods;
                unresolved=$pack.execution.unresolved_methods;skipped=$pack.execution.skipped_functions;
                wbcComplete=$proof.wbcComplete;vmAndWbc=$output[0];librarySha256=$proof.sha256;programSha256=$image}
        } catch {
            $failures.Add($name)
            [ordered]@{name=$name;ok=$false;error=$_.Exception.Message}
        }
    }
    if ((Get-BeSha256File $wang) -cne $compiler) {throw 'Compiler changed during package verification'}
    [ordered]@{ok=!$failures.Count;compiler=$compiler;target='server';results=@($rows)}|ConvertTo-Json -Compress -Depth 5
    if ($failures.Count) {throw "Failed package probes: $($failures -join ', ')"}
} finally { Close-BeRunCache $lease }
