#requires -Version 7.5
if (![IO.File]::Exists("$PSScriptRoot/../scripts/guard.ps1")) {
    throw 'BlackEngine process guard missing. Restore scripts/guard.ps1 from this engine version.'
}
. "$PSScriptRoot/../scripts/guard.ps1"

# A version without a published tag needs an explicit, reviewed source pin.
# Never build from a moving branch, the current working tree or a nearby release.
function Get-BeEmbedSource([string]$Repo,[string]$Compiler) {
    $text=(& $Compiler --version | Out-String).Trim()
    if ($LASTEXITCODE -or $text -cnotmatch '\Awang (\d+\.\d+\.\d+)\z') { throw "Invalid Wang Release version: $text" }
    $version=$Matches[1]
    $ref="refs/tags/v$version"
    $label="v$version"
    if ($version -ceq '1.0.5') {
        $ref='3465f4ee56578bbb570256fe11b534818c506a25'
        $label="rev-$ref"
    }
    $commit=(& git --no-replace-objects -C $Repo rev-parse --verify "$ref^{commit}" 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -or $commit -cnotmatch '\A[0-9a-f]{40}\z') { throw "Missing Wang $version source pin $ref" }
    $manifest=(& git --no-replace-objects -C $Repo show "${commit}:Cargo.toml" | Out-String)
    if ($LASTEXITCODE -or $manifest -cnotmatch '(?m)^\[workspace\.package\]\s*\r?\nversion\s*=\s*"([0-9.]+)"\s*$' -or $Matches[1] -cne $version) {
        throw "Wang workspace version does not match $version at $commit"
    }
    $sdk=(& git --no-replace-objects -C $Repo rev-parse --verify "${commit}:examples/embed/wang_embed.h" | Out-String).Trim()
    $expected=(& git -C $Repo hash-object --no-filters "$PSScriptRoot/ios/WangEmbed.h" | Out-String).Trim()
    if ($LASTEXITCODE -or !$expected -or $sdk -cne $expected) { throw "Wang Embed ABI header mismatch at $commit" }
    [pscustomobject]@{Version=$version;Label=$label;Commit=$commit}
}
