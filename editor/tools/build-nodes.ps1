#requires -Version 7.7
# BuildConfig drives the existing packers. Never mutate game identity, public
# URLs in project files or the user's existing build output.

function Invoke-BePackNode($Build,$Site) {
    $tools=[IO.Path]::GetFullPath("$PSScriptRoot/../../tools")
    if ($Build.kind -ceq 'existing') {return $Build.source}
    $relative="build/$($Build.id)-$([guid]::NewGuid().ToString('N'))"
    $out=Join-Path $root $relative
    if (![IO.Directory]::Exists("$root/build")) {[void][IO.Directory]::CreateDirectory("$root/build")}
    Assert-Physical "$root/build" $true
    if ($Build.kind -cin 'wechat','douyin') {
        $options=@{Project=$root;Platform=$Build.kind;OutDir=$out;Delivery=$Build.mode;WriteAssetPlan=$false}
        if ($Build.profile) {$options.ProfileName=$Build.profile}
        if ($Build.mode -ceq 'remote') {$options.DeliveryUrl=$Site.baseUrl}
        if ($Build.mode -ceq 'local') {$options.DeliveryUrl="http://127.0.0.1:$Port/"}
        & "$tools/mini-game.ps1" @options | Out-Null
        if ($Build.mode -ceq 'profile') {return $relative}
        return "$relative/remote"
    }
    $name=if ($Build.kind -ceq 'archive') {'BLACKENGINE_AB_KEY'} else {'BLACKENGINE_FEED_PEM'}
    $key=[Environment]::GetEnvironmentVariable($name)
    if (!$key -or ![IO.Path]::IsPathFullyQualified($key)) {throw "Set $name to an external key file"}
    Assert-OutsideProject $key
    Assert-Physical $key $false
    if ($Build.kind -ceq 'feed') {
        $signer=[Security.Cryptography.ECDsa]::Create()
        try {
            $signer.ImportFromPem([IO.File]::ReadAllText($key))
            & "$tools/publish-bundle.ps1" -Project $root -Signer $signer -Version $Build.version -OutDir $out | Out-Null
        } finally {$signer.Dispose()}
        return $relative
    }
    $inputDir=Join-Path $root $Build.source
    Assert-Physical $inputDir $true
    # Use an isolated cooked input directory. Keep hidden files, credentials,
    # Editor metadata, test sources and executable content out of archives.
    $dirs=[Collections.Generic.Stack[string]]::new()
    $dirs.Push($inputDir)
    while ($dirs.Count) {
        foreach ($entry in Get-ChildItem -LiteralPath $dirs.Pop() -Force) {
            if ($entry.Name.StartsWith('_') -or $entry.Name -match '^PM[. ]*$') {continue}
            if ($entry.LinkType -or $entry.Name.StartsWith('.') -or $entry.Name -match '^(Editor|tests?|probes?)$') {throw 'Invalid archive entry'}
            if ($entry.PSIsContainer) {$dirs.Push($entry.FullName);continue}
            if ($entry.Extension -notmatch '^\.(bin|png|jpe?g|webp|ogg|wav|mp3|mp4|ktx2?|betex|bemesh|beaudio|bechunk|becat|atlas|bytes)$') {
                throw "Unsupported cooked asset: $($entry.Name)"
            }
        }
    }
    [void][IO.Directory]::CreateDirectory($out)
    $leaf="$($Build.id).assetbundle"
    & node "$tools/assetbundle.mjs" pack $inputDir "$out/$leaf" $key | Out-Null
    if ($LASTEXITCODE) {throw 'Archive pack failed'}
    return "$relative/$leaf"
}
