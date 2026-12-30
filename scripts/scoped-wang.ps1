#requires -Version 7.5
# Exact official target receipts; full SDK/runtime lock remains independent.
function Assert-BeScopedModuleDeclaration([string]$Engine,$Scope) {
    . (Join-Path $Engine 'tools/blackengine-version.ps1')
    $decl=Get-Content -LiteralPath (Join-Path $Engine 'blackengine-module.toml') -Raw
    $requirement=Read-BeEngineRequirement $decl
    if($Scope.engineVersion -cne '0.5.0' -or !(Test-BeVersionRequirement $Scope.engineVersion $requirement)){throw 'Current selected BlackEngine version does not satisfy module declaration'}
}
function Get-BeScopedWang([string]$Engine,[string]$Target) {
    $pin=Get-Content -LiteralPath (Join-Path $Engine 'editor/wang-compiler-targets.json') -Raw|ConvertFrom-Json -AsHashtable
    $triple=@{'macos-arm64'='aarch64-apple-darwin';'linux-x64'='x86_64-unknown-linux-musl'}[$Target]
    if(!$triple){throw "Wang 1.0.11 compiler for $Target is not yet qualified; no older fallback"}
    if($pin.schema -cne 'be.wang-compiler-targets/1' -or $pin.version -cne '1.0.11' -or $pin.tag -cne "v$($pin.version)" -or
       $pin.commit -cnotmatch '\A[0-9a-f]{40}\z' -or $pin.tree -cnotmatch '\A[0-9a-f]{40}\z' -or
       $pin.globalComplete -ne $false -or $pin.releaseId -le 0 -or $pin.assets.Count -ne 2 -or $pin.assets.Keys -cnotcontains 'macos-arm64' -or $pin.assets.Keys -cnotcontains 'linux-x64'){throw 'Invalid scoped compiler lock'}
    Assert-BeScopedModuleDeclaration $Engine $pin
    $asset=$pin.assets[$Target];if(!$asset){throw "Missing verified target $Target"}
    $directory=Join-Path $Engine 'editor/wang-target-receipts'
    $rname="wang-release-target-$triple.json";$sname="SHA256SUMS-$triple"
    if($asset.target -cne $triple -or $asset.archive -cne "wang-$($pin.version)-$triple.tar.gz" -or $asset.archiveBytes -le 0 -or $asset.archiveBytes -gt 256MB -or
       $asset.archiveSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $asset.compilerSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or
       $asset.receipt.name -cne $rname -or $asset.checksum.name -cne $sname){throw 'Invalid scoped target identity'}
    foreach($item in @($asset.receipt,$asset.checksum)){
        $leaf=Join-Path $directory $item.name
        if($item.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $item.bytes -le 0 -or $item.bytes -gt 16KB -or
           (Get-Item -LiteralPath $leaf -Force).Length -ne $item.bytes -or
           ((Get-Item -LiteralPath $leaf -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
           (Get-FileHash -LiteralPath $leaf -Algorithm SHA256).Hash.ToLowerInvariant() -cne $item.sha256){throw 'Scoped target evidence mismatch'}
    }
    $receipt=Get-Content -LiteralPath (Join-Path $directory $rname) -Raw|ConvertFrom-Json -AsHashtable
    if($receipt.format -cne 'wang.release-target/1' -or $receipt.global_complete -ne $false -or $receipt.tag -cne $pin.tag -or
       $receipt.source_commit -cne $pin.commit -or $receipt.source_tree -cne $pin.tree -or $receipt.target -cne $triple -or
       $receipt.package.name -cne $asset.archive -or $receipt.package.bytes -ne $asset.archiveBytes -or
       $receipt.package.sha256 -cne $asset.archiveSha256 -or $receipt.compiler_sha256 -cne $asset.compilerSha256 -or
       $receipt.host_sha256 -cne $asset.hostSha256 -or $receipt.qualification.cwang -cne '0' -or
       $receipt.qualification.provider -cne $asset.provider -or $receipt.qualification.source_clean -ne $true -or
       $receipt.checksums.name -cne $sname -or $receipt.checksums.bytes -ne $asset.checksum.bytes -or
       $receipt.checksums.sha256 -cne $asset.checksum.sha256 -or $receipt.wasm.runtime_sha256 -cne $asset.wasmRuntimeSha256 -or $receipt.wasm.runtime_bytes -ne $asset.wasmRuntimeBytes -or $receipt.wasm.manifest_sha256 -cne $asset.wasmManifestSha256){throw 'Scoped official target receipt inconsistent with compiler lock'}
    $rows=@(Get-Content -LiteralPath (Join-Path $directory $sname))
    if($rows.Count -ne 1 -or $rows[0] -cne "$($asset.archiveSha256)  $($asset.archive)"){throw 'Scoped target checksum row mismatch'}
    if($Target -ceq 'macos-arm64'){
        if($asset.hostSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $receipt.qualification.host_os -cne 'Darwin' -or $receipt.qualification.host_arch -cne 'arm64' -or $asset.provider -cne 'in-tree-macho-experimental'){throw 'Mac scoped target mismatch'}
    }elseif($null -ne $asset.hostSha256 -or $receipt.qualification.host_os -cne 'Linux' -or $receipt.qualification.host_arch -cne 'x86_64' -or $asset.provider -cne 'in-tree-elf-experimental'){throw 'Linux scoped target mismatch'}
    return @{record=$pin;asset=$asset}
}
function Get-BeScopedHostTarget {
    $os=[Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
    $proc=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString().ToLowerInvariant()
    if($os -cne $proc){throw 'Require native architecture; no emulation fallback'}
    if($IsMacOS){return "macos-$os"}
    if($IsLinux){return "linux-$os"}
    if($IsWindows){return "windows-$os"}
    throw 'Unsupported desktop compiler host'
}
function Assert-BeScopedCompiler([string]$Engine,[string]$Compiler) {
    $scope=Get-BeScopedWang $Engine (Get-BeScopedHostTarget)
    $asset=$scope.asset
    $file=Get-Item -LiteralPath $Compiler -Force
    if($file -is [IO.FileInfo] -and ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)){$file=$file.ResolveLinkTarget($true)}
    if($file -isnot [IO.FileInfo] -or (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant() -cne $asset.compilerSha256){throw 'Expected exact scoped Wang 1.0.11 compiler bytes; no fallback'}
    # Hash the required host before invoking any compiler. Linux x64 is sole
    # executable payload, not an invitation to pick a host from another version.
    if($asset.hostSha256){
        $hostPath=Join-Path $file.DirectoryName 'libwang_host.dylib'
        if((Get-FileHash -LiteralPath $hostPath -Algorithm SHA256).Hash.ToLowerInvariant() -cne $asset.hostSha256){throw 'Scoped compiler host library mismatch'}
    }
    return $file.FullName
}
function Assert-BeCurrentFullWang([string]$Engine,$Full) {
    # Full distribution/SDK compatibility is independent of scoped compiler
    # availability. Never substitute the prior complete release.
    $scope=Get-Content -LiteralPath (Join-Path $Engine 'editor/wang-compiler-targets.json') -Raw|ConvertFrom-Json -AsHashtable
    Assert-BeScopedModuleDeclaration $Engine $scope
    $manifest=Get-Content -LiteralPath (Join-Path $Engine 'wang.toml') -Raw
    $package=[regex]::Match($manifest,'(?ms)\A[ \t]*\[package\][ \t]*\r?\n(.*?)(?=^\[|\z)')
    $versions=[regex]::Matches($package.Groups[1].Value,'(?m)^[ \t]*version[ \t]*=[ \t]*"([^"\r\n]+)"[ \t]*\r?$')
    if(!$package.Success -or $versions.Count -ne 1 -or $versions[0].Groups[1].Value -cne $scope.engineVersion){throw 'Full packaging requires exact declared BlackEngine release version'}
    if($scope.schema -cne 'be.wang-compiler-targets/1' -or $Full.version -cne $scope.version -or $Full.commit -cne $scope.commit -or $Full.tag -cne $scope.tag){throw 'Full runtime or SDK lock has not qualified the current Wang compiler source; no old fallback'}
}
