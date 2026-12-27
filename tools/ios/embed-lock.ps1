#requires -Version 7.5
# Verify the Apple arm64 Embed payload that travels with a native iOS export.
function Read-BeIosEmbedLock([string]$Root){
    $rootItem=Get-Item -LiteralPath $Root -Force
    if(!$rootItem.PSIsContainer -or $rootItem.LinkType -or $rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint){
        throw 'Expected a regular iOS export root'
    }
    $receiptPath=Join-Path $rootItem.FullName 'Player/embed-release.json'
    $receiptFile=Get-Item -LiteralPath $receiptPath -Force -ErrorAction SilentlyContinue
    if(!$receiptFile -or $receiptFile.PSIsContainer -or $receiptFile.LinkType -or
        $receiptFile.Attributes -band [IO.FileAttributes]::ReparsePoint -or $receiptFile.Length -gt 16384){
        throw 'Missing or unsafe Apple Embed receipt'
    }
    $receipt=Get-Content -LiteralPath $receiptFile.FullName -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    $lockPath=if($rootItem.FullName -ceq $PSScriptRoot){"$PSScriptRoot/wang-release.json"}else{"$PSScriptRoot/../../editor/wang-release.json"}
    $pin=Get-Content -LiteralPath $lockPath -Raw|ConvertFrom-Json -AsHashtable
    $sourceMatches=$pin.schema -ceq 'be.editor-wang-release/1' -and $pin.tag -ceq "v$($pin.version)" -and
        $receipt.wangVersion -ceq $pin.version -and $receipt.wangTag -ceq $pin.tag -and
        $receipt.tagCommit -ceq $pin.commit -and $receipt.headerSha256 -ceq $pin.headerSha256 -and
        $receipt.abiVersion -eq $pin.abi
    if($receipt.format -cne 'be.ios-embed-lock/1' -or !$sourceMatches -or $receipt.abiVersion -ne 2 -or
        $receipt.tagCommit -cnotmatch '\A[0-9a-f]{40}\z' -or $receipt.compilerSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or
        $receipt.headerSha256 -cnotmatch '\A[0-9a-f]{64}\z'){
        throw 'Apple Embed receipt version or ABI mismatch'
    }
    $expected=[ordered]@{
        device=[ordered]@{triple='aarch64-apple-ios';path='Embed/ios-device/libwang_embed.a'}
        simulator=[ordered]@{triple='aarch64-apple-ios-sim';path='Embed/ios-simulator/libwang_embed.a'}
    }
    $resolved=[ordered]@{}
    foreach($role in $expected.Keys){
        $row=$receipt.libraries[$role]
        if(!$row -or $row.triple -cne $expected[$role].triple -or $row.path -cne $expected[$role].path -or
            $row.sha256 -cnotmatch '\A[0-9a-f]{64}\z') {throw "Invalid Apple Embed $role receipt row"}
        $file=Get-Item -LiteralPath (Join-Path $rootItem.FullName $row.path) -Force -ErrorAction SilentlyContinue
        if(!$file -or $file.PSIsContainer -or $file.LinkType -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint -or $file.Length -le 0){
            throw "Missing or unsafe Apple Embed library: $($row.path)"
        }
        $sha=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        if($sha -cne $row.sha256){throw "Apple Embed library hash mismatch: $($row.path)"}
        $resolved[$role]=$file.FullName
    }
    $header=Get-Item -LiteralPath (Join-Path $rootItem.FullName 'Player/WangEmbed.h') -Force -ErrorAction SilentlyContinue
    if(!$header -or $header.PSIsContainer -or $header.LinkType -or $header.Attributes -band [IO.FileAttributes]::ReparsePoint -or
        (Get-FileHash -LiteralPath $header.FullName -Algorithm SHA256).Hash.ToLowerInvariant() -cne $receipt.headerSha256){
        throw 'Apple Embed ABI header hash differs from the release receipt'
    }
    [pscustomobject]@{Receipt=$receipt;Device=$resolved.device;Simulator=$resolved.simulator}
}
