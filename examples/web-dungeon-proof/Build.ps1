#requires -Version 7.7
# Prepare one bounded Node gameplay proof. No full editor or browser release.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Out,[string]$WangExe)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$engine=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. "$engine/scripts/guard.ps1"
. "$engine/scripts/scoped-wang.ps1"
. "$engine/tools/bootstrap/runtime.ps1"
if(![IO.Path]::IsPathFullyQualified($Out)){throw 'Expected absolute new proof output'}
$Out=[IO.Path]::GetFullPath($Out);Assert-BeRuntimePath $Out
if([IO.Path]::Exists($Out)){throw 'Expected new proof output directory'}
$compiler=Get-Wang -WangExe $WangExe
$target=Get-BeScopedHostTarget
$scope=Get-BeScopedWang $engine $target
 . "$engine/tools/blackengine-version.ps1"
$requirement=Read-BeEngineRequirement ([IO.File]::ReadAllText("$PSScriptRoot/blackengine-module.toml"))
if(!(Test-BeVersionRequirement $scope.record.engineVersion $requirement)){throw 'Web example engine requirement mismatch'}
$toolchain=[IO.File]::ReadAllText("$PSScriptRoot/wang-toolchain.toml")
$expectedToolchain='schema = "wang-toolchain/1"'+"`n`n"+'[wang]'+"`n"+'version = "1.0.11"'+"`n"+'tag = "v1.0.11"'+"`n"
if($toolchain -cne $expectedToolchain){throw 'Web example Wang toolchain mismatch'}
$runtime=& "$engine/tools/web-runtime.ps1" -Action Require -Root $Root -WangExe $compiler|ConvertFrom-Json -AsHashtable
if(!$runtime.prepared -or $runtime.identity.source -cne $scope.record.commit -or
   $runtime.identity.compilerSha256 -cne $scope.asset.compilerSha256 -or
   $runtime.identity.runtimeSha256 -cne $scope.asset.wasmRuntimeSha256){throw 'Invalid prepared gameplay runtime'}
$paths=@('examples/web-dungeon-proof/src/Main.wang','packages/BlackEngine-Dungeon2D/src/Dungeon2D.wang','src/game/GameProtocol.wang')
$adapterPaths=@('web/game.mjs','web/gameplay.mjs','web/logger.mjs')
$rows=[Collections.Generic.List[object]]::new()
$adapters=[Collections.Generic.List[object]]::new()
$parent=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Out)).FullName
$work=[IO.Directory]::CreateDirectory((Join-Path $parent ".web-dungeon-$([guid]::NewGuid().ToString('N'))")).FullName
try{
    $source=[IO.Directory]::CreateDirectory((Join-Path $work 'source')).FullName
    $homeDir=[IO.Directory]::CreateDirectory((Join-Path $work 'home')).FullName
    $stage=[IO.Directory]::CreateDirectory((Join-Path $work 'ready')).FullName
    foreach($path in $paths){
        $file=Join-Path $engine $path;Assert-BeRuntimePath $file
        if(![IO.File]::Exists($file) -or [IO.FileInfo]::new($file).Length -le 0 -or [IO.FileInfo]::new($file).Length -gt 64KB){throw "Invalid proof source $path"}
        $dest=Join-Path $source $path
        $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        [IO.File]::Copy($file,$dest)
        $rows.Add([ordered]@{path=$path;name=$path;bytes=[IO.FileInfo]::new($dest).Length;sha256=Get-BeRuntimeHash $dest})
    }
    $project=Join-Path $source 'examples/web-dungeon-proof'
    foreach($name in @('wang.toml','blackengine-module.toml','wang-toolchain.toml')){
        $file=Join-Path $PSScriptRoot $name;Assert-BeRuntimePath $file
        if([IO.FileInfo]::new($file).Length -gt 16KB){throw 'Unexpected proof manifest size'}
        [IO.File]::Copy($file,(Join-Path $project $name))
    }
    foreach($path in $adapterPaths){
        $file=Join-Path $engine $path;Assert-BeRuntimePath $file
        if(![IO.File]::Exists($file) -or [IO.FileInfo]::new($file).Length -le 0 -or [IO.FileInfo]::new($file).Length -gt 128KB){throw "Invalid Web adapter $path"}
        $dest=Join-Path $stage ([IO.Path]::GetFileName($file));[IO.File]::Copy($file,$dest)
        $adapters.Add([ordered]@{path=$path;bytes=[IO.FileInfo]::new($dest).Length;sha256=Get-BeRuntimeHash $dest})
    }
    function Invoke-ProofWang([string[]]$ArgsList){
        $info=[Diagnostics.ProcessStartInfo]::new($compiler)
        $info.WorkingDirectory=$project;$info.UseShellExecute=$false
        foreach($arg in $ArgsList){$info.ArgumentList.Add($arg)}
        $info.Environment['HOME']=$homeDir;$info.Environment['WANG_HOME']=$homeDir
        if($IsWindows){$info.Environment['USERPROFILE']=$homeDir}
        $info.Environment['WANG_SANDBOX']=$work
        foreach($key in @('TEMP','TMP','TMPDIR')){$info.Environment[$key]=$work}
        $info.Environment['CWANG']='0';$info.Environment['PATH']=$homeDir
        $null=$info.Environment.Remove('WANG_WASM_RUNTIME')
        $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
        $process=[Diagnostics.Process]::Start($info)
        try{
            $stdout=$process.StandardOutput.ReadToEndAsync();$stderr=$process.StandardError.ReadToEndAsync()
            if(!$process.WaitForExit(20000)){$process.Kill($true);$process.WaitForExit();throw 'Web proof compilation timed out'}
            $outText=$stdout.GetAwaiter().GetResult();$errText=$stderr.GetAwaiter().GetResult()
            if($process.ExitCode -ne 0 -or $outText.Length -gt 16384 -or $errText.Length -gt 16384){throw "Web proof compiler refused: "+$errText.Substring(0,[Math]::Min(1500,$errText.Length))+" "+$outText.Substring(0,[Math]::Min(1500,$outText.Length))}
            return $outText
        }finally{$process.Dispose()}
    }
    $check=Invoke-ProofWang @('check','.','--ownership','--json')|ConvertFrom-Json -AsHashtable
    if(!$check.ok -or $check.ownership -cne 'strict' -or $check.diagnostics.Count -ne 0){throw 'Web gameplay source strict proof failed'}
    $compiled=Join-Path $work 'bundle'
    $null=Invoke-ProofWang @('build','.','--target','wasm','-o',$compiled)
    $runtimeFile=Join-Path $compiled 'wang_wasm.wasm'
    $bundleFile=Join-Path $compiled 'bundle.json'
    foreach($file in @($runtimeFile,$bundleFile)){Assert-BeRuntimePath $file}
    if([IO.FileInfo]::new($runtimeFile).Length -ne $scope.asset.wasmRuntimeBytes -or
       (Get-BeRuntimeHash $runtimeFile) -cne $scope.asset.wasmRuntimeSha256 -or
       [IO.FileInfo]::new($bundleFile).Length -le 0 -or [IO.FileInfo]::new($bundleFile).Length -gt 128KB){throw 'Web proof generated runtime/bundle identity mismatch'}
    $bundle=Get-Content -LiteralPath $bundleFile -Raw|ConvertFrom-Json -AsHashtable
    if($bundle.format -cne 'wang-bundle/1' -or $bundle.entry -cne $paths[0] -or $bundle.files.Count -ne $rows.Count){throw 'Unexpected actual Web source bundle graph'}
    foreach($row in $rows){
        $found=@($bundle.files|Where-Object {$_.name -ceq $row.name})
        if($found.Count -ne 1){throw "Missing exact Web bundle module $($row.name)"}
        $bytes=[Text.Encoding]::UTF8.GetBytes($found[0].source)
        if($bytes.Length -ne $row.bytes -or [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes)) -cne $row.sha256){throw "Web bundle source mismatch $($row.path)"}
    }
    # Revalidate actual compiler+host and separately prepared runtime before publication.
    $null=Assert-BeScopedCompiler $engine $compiler
    $again=& "$engine/tools/web-runtime.ps1" -Action Require -Root $Root -WangExe $compiler|ConvertFrom-Json -AsHashtable
    if($again.root -cne $runtime.root -or !$again.prepared){throw 'Prepared runtime changed during proof'}
    $raw=[IO.File]::ReadAllBytes($runtimeFile);$bundleBytes=[IO.File]::ReadAllBytes($bundleFile)
    $marker=[Text.Encoding]::UTF8.GetBytes("`nBEWANG-BUNDLE/1`n")
    $dest=Join-Path $stage 'gameplay.wasm'
    $output=[IO.File]::Open($dest,'CreateNew','Write','None')
    try{$output.Write($raw);$output.Write($marker);$output.Write($bundleBytes)}finally{$output.Dispose()}
    $graph=[ordered]@{schema='be.web-dungeon-source-graph/1';files=$rows.ToArray();adapters=$adapters.ToArray();bundleBytes=$bundleBytes.Length;
        bundleSha256=Get-BeRuntimeHash $bundleFile;runtimeBytes=$raw.Length;runtimeSha256=$scope.asset.wasmRuntimeSha256;
        wangSource=$scope.record.commit;compilerTarget=$target;compilerSha256=$scope.asset.compilerSha256;sdkArchiveSha256=$runtime.identity.sdkArchiveSha256}
    [IO.File]::WriteAllText((Join-Path $stage 'source-graph.json'),($graph|ConvertTo-Json -Depth 8 -Compress)+"`n")
    [IO.File]::Copy((Join-Path $PSScriptRoot 'Verify.mjs'),(Join-Path $stage 'Verify.mjs'))
    $gameHash=Get-BeRuntimeHash $dest;$gameBytes=[IO.FileInfo]::new($dest).Length
    [IO.Directory]::Move($stage,$Out)
    [ordered]@{ok=$true;scope='Node gameplay proof; actual replay required separately';strictDiagnostics=0;gameplayBytes=$gameBytes;gameplaySha256=$gameHash;sourceGraphSha256=Get-BeRuntimeHash (Join-Path $Out 'source-graph.json');output=$Out}|ConvertTo-Json -Compress
}finally{[IO.Directory]::Delete($work,$true)}

