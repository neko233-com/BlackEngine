#requires -Version 7.5
if (![IO.File]::Exists("$PSScriptRoot/../scripts/guard.ps1")) {
    throw 'BlackEngine process guard missing. Restore scripts/guard.ps1 from this engine version.'
}
. "$PSScriptRoot/../scripts/guard.ps1"

function Get-BeAndroidRoot {
    if ($env:BLACKENGINE_ANDROID_ROOT) {
        if (![IO.Path]::IsPathFullyQualified($env:BLACKENGINE_ANDROID_ROOT)) {throw 'Use an absolute BLACKENGINE_ANDROID_ROOT'}
        . "$PSScriptRoot/bootstrap/runtime.ps1"
        Assert-BeRuntimePath $env:BLACKENGINE_ANDROID_ROOT
        return $env:BLACKENGINE_ANDROID_ROOT
    }
    if (Get-BeInstalledBundle) {return Get-BeInstalledData}
    return (Split-Path $PSScriptRoot)
}

function Get-BeSdkLock {
    $pin=Get-Content -LiteralPath "$PSScriptRoot/../editor/wang-release.json" -Raw | ConvertFrom-Json -AsHashtable
    . "$PSScriptRoot/../scripts/scoped-wang.ps1"
    Assert-BeCurrentFullWang (Split-Path $PSScriptRoot) $pin
    if($pin.schema -cne 'be.editor-wang-release/1' -or $pin.version -cnotmatch '\A\d+\.\d+\.\d+\z' -or
        $pin.tag -cne "v$($pin.version)" -or $pin.commit -cnotmatch '\A[0-9a-f]{40}\z' -or
        $pin.abi -ne 2 -or $pin.headerSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or
        $pin.webHeaderSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $pin.archives.Count -ne 2){
        throw 'Invalid Wang SDK release lock'
    }
    foreach($asset in "wang-embed-sdk-$($pin.version)-x86_64-pc-windows-msvc.zip","wang-web-embed-sdk-$($pin.version)-wasm32-unknown-unknown.zip"){
        if($pin.archives[$asset] -cnotmatch '\A[0-9a-f]{64}\z'){throw "Missing Wang SDK checksum for $asset"}
    }
    $pin
}

# Editor, player toolchains and both SDKs consume one published Wang revision.
function Get-BeEmbedSource([string]$Repo,[string]$Compiler) {
    $pin=Get-BeSdkLock
    $text=(Invoke-BeProcess $Compiler @('--version') 30 -SlotWaitSeconds 30 | Out-String).Trim()
    if ($text -cnotmatch '\Awang (\d+\.\d+\.\d+)\z') { throw "Invalid Wang Release version: $text" }
    $compilerVersion=$Matches[1]
    $version=$pin.version
    if($compilerVersion -cne $version){throw "Wang $compilerVersion cannot build the pinned Embed $version"}
    $ref="refs/tags/$($pin.tag)"
    $tag=@(& git --no-replace-objects -C $Repo tag --list $pin.tag)
    if($LASTEXITCODE){throw 'Cannot inspect Wang SDK tags'}
    # CI can use a detached shallow checkout of the exact public SHA.
    if(!$tag.Count){$ref='HEAD'}
    $commit=(& git --no-replace-objects -C $Repo rev-parse --verify "$ref^{commit}" | Out-String).Trim()
    if ($LASTEXITCODE -or $commit -cne $pin.commit) {
        throw "Wang SDK $($pin.tag) requires $($pin.commit). Fetch the published tag in $Repo."
    }
    $manifest=(& git --no-replace-objects -C $Repo show "${commit}:Cargo.toml" | Out-String)
    if ($LASTEXITCODE -or $manifest -cnotmatch '(?m)^\[workspace\.package\]\s*\r?\nversion\s*=\s*"([0-9.]+)"\s*$' -or $Matches[1] -cne $version) {
        throw "Wang workspace version does not match $version at $commit"
    }
    $sdk=(& git --no-replace-objects -C $Repo rev-parse --verify "${commit}:examples/embed/wang_embed.h" | Out-String).Trim()
    $expected=(& git -C $Repo hash-object --no-filters "$PSScriptRoot/ios/WangEmbed.h" | Out-String).Trim()
    if ($LASTEXITCODE -or !$expected -or $sdk -cne $expected -or
        (Get-BeSha256File "$PSScriptRoot/ios/WangEmbed.h") -cne $pin.headerSha256) { throw "Wang Embed ABI header mismatch at $commit" }
    $web=@(& git --no-replace-objects -C $Repo show "${commit}:examples/embed/wang_embed_web.h")
    $bytes=[Text.Encoding]::UTF8.GetBytes(($web -join "`n")+"`n")
    if($LASTEXITCODE -or [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes)) -cne $pin.webHeaderSha256){
        throw "Wang Web SDK header mismatch at $commit"
    }
    [pscustomobject]@{Version=$version;CompilerVersion=$compilerVersion;Label=$pin.tag;Commit=$commit}
}
