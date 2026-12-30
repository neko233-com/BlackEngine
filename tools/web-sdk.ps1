#requires -Version 7.7
# Scoped official Web Embed SDK only. This is not a complete engine distribution.
[CmdletBinding()]
param([ValidateSet('Status','Install','Require')][string]$Action='Status',
      [Parameter(Mandatory)][string]$Root,[string]$Archive,[string]$WangExe)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/../scripts/scoped-wang.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
$engine=Split-Path $PSScriptRoot
$target=Get-BeScopedHostTarget
$scope=Get-BeScopedWang $engine $target
$mac=Get-BeScopedWang $engine 'macos-arm64'
$compiler=Get-Wang -WangExe $WangExe
if(![IO.Path]::IsPathFullyQualified($Root)){throw 'Expected absolute private Web SDK cache root'}
$Root=[IO.Path]::GetFullPath($Root)
Assert-BeRuntimePath $Root
if($Archive -and $Action -cne 'Install'){throw 'An explicit archive is accepted only by Install'}
function Require-Keys($Object,[string[]]$Names) {
    if($Object -isnot [System.Collections.IDictionary] -or $Object.Count -ne $Names.Count){throw 'Unexpected Web SDK object keys'}
    foreach($name in $Names){if($Object.Keys -cnotcontains $name){throw "Missing exact Web SDK key $name"}}
}
function Assert-SameFiles($First,$Second) {
    $names=@('LICENSE','wang_embed.h','wang_embed_web.h','wang_embed.wasm')
    Require-Keys $First $names
    Require-Keys $Second $names
    foreach($name in $names){
        $x=$First[$name];$y=$Second[$name]
        Require-Keys $x @('bytes','sha256');Require-Keys $y @('bytes','sha256')
        if($x.bytes -le 0 -or $x.bytes -gt 16MB -or $x.bytes -ne $y.bytes -or $x.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $x.sha256 -cne $y.sha256){throw "Web SDK file identity mismatch: $name"}
    }
}
$platform=Get-Content -LiteralPath "$engine/editor/wang-platform-targets.json" -Raw | ConvertFrom-Json -AsHashtable
if($platform.schema -cne 'be.wang-platform-targets/1' -or $platform.engineVersion -cne $scope.record.engineVersion -or
   $platform.version -cne $scope.record.version -or $platform.tag -cne $scope.record.tag -or
   $platform.commit -cne $scope.record.commit -or $platform.tree -cne $scope.record.tree -or $platform.globalComplete -ne $false){throw 'Web SDK scope mismatch'}
Require-Keys $platform.modules @('web')
$item=$platform.modules.web
$package=$item.package
if($package.name -cne 'wang-web-embed-sdk-1.0.11-wasm32-unknown-unknown.zip' -or $package.bytes -le 0 -or $package.bytes -gt 32MB -or
   $package.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $item.receipt.name -cne 'wang-release-web-embed-sdk.json' -or
   $item.checksums.name -cne 'SHA256SUMS-web-embed-sdk' -or $item.abi -ne 2 -or $item.scratchVersion -ne 1 -or
   $item.qualification -cne 'node-synthetic-abi2-replay' -or $item.sdkManifestSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or
   $item.runtimeBytes -ne $scope.asset.wasmRuntimeBytes -or $item.runtimeSha256 -cne $scope.asset.wasmRuntimeSha256 -or
   $item.runtimeManifestSha256 -cne $scope.asset.wasmManifestSha256){throw 'Invalid exact Web SDK identity'}
$records="$engine/editor/wang-target-receipts"
foreach($r in @($item.receipt,$item.checksums)){
    $file=Join-Path $records $r.name;Assert-BeRuntimePath $file
    if($r.bytes -le 0 -or $r.bytes -gt 16KB -or $r.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or
       ![IO.File]::Exists($file) -or [IO.FileInfo]::new($file).Length -ne $r.bytes -or (Get-BeRuntimeHash $file) -cne $r.sha256){throw 'Web SDK official evidence mismatch'}
}
$rows=@(Get-Content -LiteralPath (Join-Path $records $item.checksums.name))
if($rows.Count -ne 1 -or $rows[0] -cne "$($package.sha256)  $($package.name)"){throw 'Web SDK checksum row mismatch'}
$receipt=Get-Content -LiteralPath (Join-Path $records $item.receipt.name) -Raw | ConvertFrom-Json -AsHashtable
$q=$receipt.qualification
if($receipt.format -cne 'wang.release-web-sdk/1' -or $receipt.target -cne 'web-embed-sdk' -or $receipt.global_complete -ne $false -or
   $receipt.tag -cne $platform.tag -or $receipt.source_commit -cne $platform.commit -or $receipt.source_tree -cne $platform.tree -or
   $receipt.package.name -cne $package.name -or $receipt.package.bytes -ne $package.bytes -or $receipt.package.sha256 -cne $package.sha256 -or
   $receipt.checksums.name -cne $item.checksums.name -or $receipt.checksums.bytes -ne $item.checksums.bytes -or $receipt.checksums.sha256 -cne $item.checksums.sha256 -or
   $receipt.sdk_manifest_sha256 -cne $item.sdkManifestSha256 -or $q.kind -cne 'hosted-web-sdk-local-abi2-replay' -or $q.cwang -cne '0' -or
   $q.abi_version -ne 2 -or $q.scratch_version -ne 1 -or $q.browser_bundle_count -ne 3 -or $q.replay_exit_code -ne 0 -or
   $q.mac_target_receipt_sha256 -cne $mac.asset.receipt.sha256 -or $q.compiler_sha256 -cne $mac.asset.compilerSha256){throw 'Web SDK receipt inconsistent with selected scope'}
Assert-SameFiles $item.sdkFiles $receipt.sdk_files
$names=@('LICENSE','wang_embed.h','wang_embed_web.h','wang_embed.wasm','manifest.json')
$folder=Join-Path $Root "web-sdk/$($package.sha256)"
Assert-BeRuntimePath $folder
function Confirm-WebDirectory([string]$Directory) {
    Assert-BeRuntimePath $Directory
    $entries=@(Get-ChildItem -LiteralPath $Directory -Force)
    if($entries.Count -ne $names.Count){throw 'Unexpected Web SDK cache entries'}
    foreach($name in $names){
        $matches=@($entries|Where-Object {$_.Name -ceq $name})
        if($matches.Count -ne 1 -or $matches[0] -isnot [IO.FileInfo]){throw "Missing regular Web SDK member $name"}
        $file=$matches[0].FullName;Assert-BeRuntimePath $file
        if($name -ceq 'manifest.json'){
            if($matches[0].Length -le 0 -or $matches[0].Length -gt 16KB -or (Get-BeRuntimeHash $file) -cne $item.sdkManifestSha256){throw 'Web SDK manifest hash mismatch'}
        }else{
            $pin=$item.sdkFiles[$name]
            if($matches[0].Length -ne $pin.bytes -or (Get-BeRuntimeHash $file) -cne $pin.sha256){throw "Web SDK payload mismatch: $name"}
        }
    }
    $manifest=Get-Content -LiteralPath "$Directory/manifest.json" -Raw | ConvertFrom-Json -AsHashtable
    Require-Keys $manifest @('format','source','version','target','abi_version','scratch_version','files')
    if($manifest.format -cne 'wang-web-embed-sdk/1' -or $manifest.source -cne $platform.commit -or
       $manifest.version -cne $platform.version -or $manifest.target -cne 'wasm32-unknown-unknown' -or
       $manifest.abi_version -ne 2 -or $manifest.scratch_version -ne 1){throw 'Web SDK manifest scope mismatch'}
    Assert-SameFiles $manifest.files $item.sdkFiles
}
$cached=[IO.Directory]::Exists($folder)
if([IO.Path]::Exists($folder) -and !$cached){throw 'Unexpected Web SDK cache path'}
if($cached){
    Confirm-WebDirectory $folder
    # An explicit archive is never silently ignored, even on a cache hit.
    if($Archive){
        if(![IO.Path]::IsPathFullyQualified($Archive)){throw 'Install requires an absolute local official Web SDK archive'}
        $Archive=[IO.Path]::GetFullPath($Archive);Assert-BeRuntimePath $Archive
        if(![IO.File]::Exists($Archive) -or [IO.FileInfo]::new($Archive).Length -ne $package.bytes){throw 'Web SDK archive size mismatch'}
        if((Get-BeRuntimeHash $Archive) -cne $package.sha256){throw 'Web SDK archive hash mismatch'}
    }
}
elseif($Action -ceq 'Require'){throw 'Current exact Web SDK is not installed'}
elseif($Action -ceq 'Install'){
    if(!$Archive -or ![IO.Path]::IsPathFullyQualified($Archive)){throw 'Install requires an explicit absolute local official Web SDK archive'}
    $Archive=[IO.Path]::GetFullPath($Archive);Assert-BeRuntimePath $Archive
    if(![IO.File]::Exists($Archive) -or [IO.FileInfo]::new($Archive).Length -ne $package.bytes){throw 'Web SDK archive size mismatch'}
    $parent=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($folder)).FullName
    $work=[IO.Directory]::CreateDirectory((Join-Path $parent ".incoming-$([guid]::NewGuid().ToString('N'))")).FullName
    try {
        $input=[IO.File]::OpenRead($Archive)
        try {
            $owned=Join-Path $work 'sdk.zip'
            $output=[IO.File]::Open($owned,'CreateNew','Write','None')
            try {
                $buffer=[byte[]]::new(65536);$total=0L
                while(($n=$input.Read($buffer,0,$buffer.Length)) -gt 0){
                    $total+=$n;if($total -gt $package.bytes){throw 'Web SDK archive exceeds exact size'}
                    $output.Write($buffer,0,$n)
                }
                if($total -ne $package.bytes){throw 'Web SDK archive size changed'}
            }finally{$output.Dispose()}
        }finally{$input.Dispose()}
        if((Get-BeRuntimeHash $owned) -cne $package.sha256){throw 'Web SDK archive hash mismatch'}
        $stage=[IO.Directory]::CreateDirectory((Join-Path $work 'ready')).FullName
        $zip=[IO.Compression.ZipFile]::OpenRead($owned)
        try{
            if($zip.Entries.Count -ne $names.Count){throw 'Unexpected Web SDK archive entries'}
            foreach($name in $names){
                $matching=@($zip.Entries|Where-Object {$_.FullName -ceq $name})
                if($matching.Count -ne 1){throw "Missing unique exact Web SDK member $name"}
                $entry=$matching[0]
                $expected=if($name -ceq 'manifest.json'){16384}else{$item.sdkFiles[$name].bytes}
                $kind=($entry.ExternalAttributes -shr 16) -band 0xf000
                if(($kind -ne 0 -and $kind -ne 0x8000) -or $entry.Length -le 0 -or $entry.Length -gt $expected -or ($name -cne 'manifest.json' -and $entry.Length -ne $expected)){throw "Invalid Web SDK archive member $name"}
                $output=[IO.File]::Open((Join-Path $stage $name),'CreateNew','Write','None')
                try{
                    $stream=$entry.Open()
                    try{
                        $total=0L
                        while(($n=$stream.Read($buffer,0,$buffer.Length)) -gt 0){
                            $total+=$n;if($total -gt $entry.Length){throw 'Web SDK member exceeds declared size'}
                            $output.Write($buffer,0,$n)
                        }
                        if($total -ne $entry.Length){throw 'Web SDK member length mismatch'}
                    }finally{$stream.Dispose()}
                }finally{$output.Dispose()}
            }
        }finally{$zip.Dispose()}
        Confirm-WebDirectory $stage
        try{[IO.Directory]::Move($stage,$folder)}catch{if(![IO.Directory]::Exists($folder)){throw};Confirm-WebDirectory $folder}
        $cached=$true
    }finally{[IO.Directory]::Delete($work,$true)}
}
[ordered]@{ok=$true;installed=$cached;target='web-embed-sdk';compilerTarget=$target;compilerSha256=$scope.asset.compilerSha256;version=$platform.version;engineVersion=$platform.engineVersion;source=$platform.commit;tree=$platform.tree;abi=2;scratchVersion=1;root=$folder;archiveSha256=$package.sha256;runtimeSha256=$item.runtimeSha256;sdkManifestSha256=$item.sdkManifestSha256;globalComplete=$false}|ConvertTo-Json -Compress
