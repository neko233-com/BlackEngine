#requires -Version 7.7
# Exact gameplay Wasm distinct from the verified Web Embed SDK.
[CmdletBinding()]
param([ValidateSet('Status','Prepare','Require')][string]$Action='Status',
      [Parameter(Mandatory)][string]$Root,[string]$WangExe)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/../scripts/scoped-wang.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
$engine=Split-Path $PSScriptRoot
if(![IO.Path]::IsPathFullyQualified($Root)){throw 'Expected absolute private Web runtime cache root'}
$Root=[IO.Path]::GetFullPath($Root);Assert-BeRuntimePath $Root
$target=Get-BeScopedHostTarget
$scope=Get-BeScopedWang $engine $target
$compiler=Get-Wang -WangExe $WangExe
# Do not invoke a compiler which might use any nonembedded runtime source.
if(Test-Path Env:WANG_WASM_RUNTIME){throw 'Remove the Web gameplay VM environment override'}
if([IO.Path]::Exists((Join-Path ([IO.Path]::GetDirectoryName($compiler)) 'wang_wasm.wasm'))){throw 'Remove the adjacent Web gameplay VM override'}
$sdk=& "$PSScriptRoot/web-sdk.ps1" -Action Require -Root $Root -WangExe $compiler|ConvertFrom-Json -AsHashtable
$asset=$scope.asset
if(!$sdk.installed -or $sdk.source -cne $scope.record.commit -or $sdk.tree -cne $scope.record.tree -or
   $sdk.compilerTarget -cne $target -or $sdk.compilerSha256 -cne $asset.compilerSha256 -or
   $sdk.runtimeSha256 -cne $asset.wasmRuntimeSha256 -or $asset.wasmRuntimeBytes -le 0 -or $asset.wasmRuntimeBytes -gt 16MB -or
   $asset.wasmRuntimeSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $asset.wasmManifestSha256 -cnotmatch '\A[0-9a-f]{64}\z'){throw 'Web gameplay runtime scope mismatch'}
# Cache identity includes the actual selected compiler and same-source SDK.
$identity=[ordered]@{schema='be.web-gameplay-runtime/1';engineVersion=$scope.record.engineVersion;wangVersion=$scope.record.version;
    source=$scope.record.commit;tree=$scope.record.tree;compilerTarget=$target;compilerSha256=$asset.compilerSha256;
    compilerReceiptSha256=$asset.receipt.sha256;sdkArchiveSha256=$sdk.archiveSha256;sdkManifestSha256=$sdk.sdkManifestSha256;
    runtimeSha256=$asset.wasmRuntimeSha256;runtimeBytes=$asset.wasmRuntimeBytes;releaseWasmInputManifestSha256=$asset.wasmManifestSha256}
$identityText=($identity|ConvertTo-Json -Compress)+"`n"
$folder=Join-Path $Root "web-runtime/$($asset.wasmRuntimeSha256)-$($asset.compilerSha256)"
Assert-BeRuntimePath $folder
function Confirm-Runtime([string]$Directory){
    Assert-BeRuntimePath $Directory
    $entries=@(Get-ChildItem -LiteralPath $Directory -Force)
    if($entries.Count -ne 2){throw 'Unexpected gameplay runtime cache entries'}
    foreach($name in @('wang_wasm.wasm','runtime-identity.json')){
        $matches=@($entries|Where-Object {$_.Name -ceq $name})
        if($matches.Count -ne 1 -or $matches[0] -isnot [IO.FileInfo]){throw "Missing exact gameplay runtime member $name"}
        $file=$matches[0].FullName;Assert-BeRuntimePath $file
        if($name -ceq 'wang_wasm.wasm'){
            if($matches[0].Length -ne $asset.wasmRuntimeBytes -or (Get-BeRuntimeHash $file) -cne $asset.wasmRuntimeSha256){throw 'Gameplay runtime hash or size mismatch'}
        }elseif($matches[0].Length -gt 16KB -or [IO.File]::ReadAllText($file) -cne $identityText){throw 'Gameplay runtime cache identity mismatch'}
    }
}
$cached=[IO.Directory]::Exists($folder)
$prepared=$false
if([IO.Path]::Exists($folder) -and !$cached){throw 'Unexpected gameplay runtime cache path'}
if($cached){Confirm-Runtime $folder}
elseif($Action -ceq 'Require'){throw 'Current gameplay runtime is not prepared'}
elseif($Action -ceq 'Prepare'){
    $parent=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($folder)).FullName
    $work=[IO.Directory]::CreateDirectory((Join-Path $parent ".incoming-$([guid]::NewGuid().ToString('N'))")).FullName
    try{
        $sourceDir=[IO.Directory]::CreateDirectory((Join-Path $work 'source')).FullName
        $homeDir=[IO.Directory]::CreateDirectory((Join-Path $work 'home')).FullName
        $stage=[IO.Directory]::CreateDirectory((Join-Path $work 'ready')).FullName
        # Fresh source with no project/dependencies and no possible cwd target override.
        [IO.File]::WriteAllText("$sourceDir/wang.toml",'[package]'+"`n"+'name="WebRuntimeProof"'+"`n"+'version="0.1.0"'+"`n"+'entry="Entry.wang"'+"`n")
        [IO.File]::WriteAllText("$sourceDir/Entry.wang","fn main(){}`n")
        $info=[Diagnostics.ProcessStartInfo]::new($compiler)
        $info.WorkingDirectory=$sourceDir;$info.UseShellExecute=$false
        foreach($arg in @('build','Entry.wang','--target','wasm','-o','bundle')){$info.ArgumentList.Add($arg)}
        $info.Environment['WANG_HOME']=$homeDir
        $info.Environment['HOME']=$homeDir
        if($IsWindows){$info.Environment['USERPROFILE']=$homeDir}
        $info.Environment['WANG_SANDBOX']=$work
        foreach($key in @('TEMP','TMP','TMPDIR')){$info.Environment[$key]=$work}
        $info.Environment['CWANG']='0'
        $info.Environment['PATH']=$homeDir
        $null=$info.Environment.Remove('WANG_WASM_RUNTIME')
        $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
        $process=[Diagnostics.Process]::Start($info)
        try{
            $stdout=$process.StandardOutput.ReadToEndAsync();$stderr=$process.StandardError.ReadToEndAsync()
            if(!$process.WaitForExit(20000)){$process.Kill($true);$process.WaitForExit();throw 'Gameplay runtime generation timed out'}
            $out=$stdout.GetAwaiter().GetResult();$err=$stderr.GetAwaiter().GetResult()
            if($process.ExitCode -ne 0 -or $out.Length -gt 16384 -or $err.Length -gt 16384){throw 'Fixed gameplay runtime compilation failed'}
        }finally{$process.Dispose()}
        $wasm=Join-Path $sourceDir 'bundle/wang_wasm.wasm'
        Assert-BeRuntimePath $wasm
        if(![IO.File]::Exists($wasm) -or [IO.FileInfo]::new($wasm).Length -ne $asset.wasmRuntimeBytes -or (Get-BeRuntimeHash $wasm) -cne $asset.wasmRuntimeSha256){throw 'Generated gameplay runtime differs from exact release witness'}
        # Reverify compiler identity/required host before publishing.
        $null=Assert-BeScopedCompiler $engine $compiler
        [IO.File]::Copy($wasm,(Join-Path $stage 'wang_wasm.wasm'))
        [IO.File]::WriteAllText((Join-Path $stage 'runtime-identity.json'),$identityText)
        Confirm-Runtime $stage
        try{[IO.Directory]::Move($stage,$folder)}catch{if(![IO.Directory]::Exists($folder)){throw};Confirm-Runtime $folder}
        $cached=$true;$prepared=$true
    }finally{[IO.Directory]::Delete($work,$true)}
}
[ordered]@{ok=$true;prepared=$cached;generatedThisCall=$prepared;target='web-gameplay-runtime';root=$folder;identity=$identity;globalComplete=$false}|ConvertTo-Json -Compress -Depth 5
