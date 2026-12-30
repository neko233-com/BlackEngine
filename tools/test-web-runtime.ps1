#requires -Version 7.7
[CmdletBinding()]
param([Parameter(Mandatory)][string]$VerifiedArchive,[Parameter(Mandatory)][string]$VerifiedCompiler,[string]$PreparedRoot)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/../scripts/scoped-wang.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
if($PreparedRoot){
    if(![IO.Path]::IsPathFullyQualified($PreparedRoot)){throw 'Expected absolute fresh prepared test root'}
    $PreparedRoot=[IO.Path]::GetFullPath($PreparedRoot);Assert-BeRuntimePath $PreparedRoot
    if([IO.Path]::Exists($PreparedRoot)){throw 'Expected fresh prepared test root'}
}
$lease=New-BeRunCache
$root=$lease.FullName
$tool=Join-Path $PSScriptRoot 'web-runtime.ps1'
$sdkTool=Join-Path $PSScriptRoot 'web-sdk.ps1'
$hadOverride=Test-Path Env:WANG_WASM_RUNTIME
$savedOverride=$env:WANG_WASM_RUNTIME
$other=$null;$hostLink=$null
function Require-Refusal([scriptblock]$Action,[string]$Reason){
    try{$null=& $Action}catch{if($_.Exception.Message -match $Reason){return};throw}
    throw "Expected gameplay runtime refusal: $Reason"
}
try{
    if($hadOverride){throw 'Remove existing gameplay VM override before running this test'}
    $cache=Join-Path $root 'verified'
    $params=@{Root=$cache;WangExe=$VerifiedCompiler}
    Require-Refusal {& $tool @params -Action Status} 'Web SDK is not installed'
    $null=& $sdkTool @params -Action Install -Archive $VerifiedArchive
    $empty=& $tool @params -Action Status|ConvertFrom-Json -AsHashtable
    if($empty.prepared -or [IO.Path]::Exists("$cache/web-runtime")){throw 'Runtime status created a cache'}
    Require-Refusal {& $tool @params -Action Require} 'not prepared'
    $env:WANG_WASM_RUNTIME="$root/not-selected.wasm"
    Require-Refusal {& $tool @params -Action Prepare} 'environment override'
    Remove-Item Env:WANG_WASM_RUNTIME
    # A hard link here is an owned test pathname for exact immutable compiler
    # bytes, not an override or mutation of the official compiler/host files.
    $verified=Get-Wang -WangExe $VerifiedCompiler
    $exact=Get-BeScopedWang (Split-Path $PSScriptRoot) (Get-BeScopedHostTarget)
    $separate=[IO.Directory]::CreateDirectory("$root/compiler").FullName
    $other=Join-Path $separate ([IO.Path]::GetFileName($verified))
    $null=New-Item -ItemType HardLink -Path $other -Target $verified
    if($exact.asset.hostSha256){
        $hostLink="$separate/libwang_host.dylib"
        $null=New-Item -ItemType HardLink -Path $hostLink -Target (Join-Path ([IO.Path]::GetDirectoryName($verified)) 'libwang_host.dylib')
    }
    [IO.File]::WriteAllText("$separate/wang_wasm.wasm",'unverified override')
    Require-Refusal {& $tool -Action Prepare -Root $cache -WangExe $other} 'adjacent Web gameplay VM override'
    if([IO.Path]::Exists("$cache/web-runtime")){throw 'Rejected override created runtime cache'}
    $good=& $tool @params -Action Prepare|ConvertFrom-Json -AsHashtable
    if(!$good.prepared -or !$good.generatedThisCall -or $good.identity.runtimeBytes -ne 4487423 -or
       $good.identity.runtimeSha256 -cne 'e2054d313437742304709258f17067801d71bebea9d8f377515581f09e1b59f0' -or
       $good.identity.releaseWasmInputManifestSha256 -cne 'd0b9009de41a95b24653792b20c32e81e1c28fcf78ffa31af3f5ced21463a5bc' -or
       $good.globalComplete -ne $false){throw 'Wrong generated gameplay runtime identity'}
    foreach($action in @('Status','Require','Prepare')){
        $check=& $tool @params -Action $action|ConvertFrom-Json -AsHashtable
        if(!$check.prepared -or $check.generatedThisCall -or $check.root -cne $good.root){throw 'Unexpected gameplay runtime cache reuse'}
    }
    $id=Join-Path $good.root 'runtime-identity.json'
    $old=[IO.File]::ReadAllText($id)
    [IO.File]::WriteAllText($id,'{}')
    Require-Refusal {& $tool @params -Action Require} 'cache identity mismatch'
    [IO.File]::WriteAllText($id,$old)
    $wasm=Join-Path $good.root 'wang_wasm.wasm'
    $backup=Join-Path $root 'verified-runtime.backup'
    [IO.File]::Move($wasm,$backup)
    [IO.File]::WriteAllText($wasm,'wrong')
    Require-Refusal {& $tool @params -Action Require} 'hash or size mismatch'
    Require-Refusal {& $tool @params -Action Prepare} 'hash or size mismatch'
    if([IO.File]::ReadAllText($wasm) -cne 'wrong'){throw 'Unexpected replacement of damaged gameplay runtime cache'}
    # Restore only our own fixture for optional downstream actual gameplay proof.
    # Production Prepare itself refused and did not repair the damaged cache.
    [IO.File]::Delete($wasm);[IO.File]::Move($backup,$wasm)
    $restored=& $tool @params -Action Require|ConvertFrom-Json -AsHashtable
    if(!$restored.prepared -or $restored.generatedThisCall){throw 'Unexpected test fixture restore'}
    if($PreparedRoot){
        $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($PreparedRoot))
        [IO.Directory]::Move($cache,$PreparedRoot)
        $final=& $tool -Root $PreparedRoot -WangExe $VerifiedCompiler -Action Require|ConvertFrom-Json -AsHashtable
        if(!$final.prepared -or $final.generatedThisCall){throw 'Unexpected exported test fixture'}
    }
    @{test='scoped-web-gameplay-runtime';actualBuilds=1;status=$true;require=$true;reuse=$true;refusals=7;runtimeBytes=$good.identity.runtimeBytes;runtimeSha256=$good.identity.runtimeSha256;globalComplete=$false}|ConvertTo-Json -Compress
}finally{
    if($hadOverride){$env:WANG_WASM_RUNTIME=$savedOverride}else{Remove-Item Env:WANG_WASM_RUNTIME -ErrorAction SilentlyContinue}
    # Unlink only our test pathnames; never normalize attributes on the shared inode.
    foreach($link in @($other,$hostLink)){if($link -and [IO.File]::Exists($link)){[IO.File]::Delete($link)}}
    Close-BeRunCache $lease
}
