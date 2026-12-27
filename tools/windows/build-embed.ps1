#requires -Version 7.7
# Full installations consume a verified static SDK. Source builds use the verified Wang source pin.
[CmdletBinding()]
param([ValidateSet('Plan','Ensure')][string]$Action='Plan',
      [switch]$Pack,[string]$SourceCommit,[string]$PackRoot,[string]$WangExe,
      [switch]$PublisherArchives)
$ErrorActionPreference='Stop'
$root=Get-Item (Join-Path $PSScriptRoot '../..')
. "$root/tools/wang.ps1"
$wangRoot=[IO.Path]::GetFullPath((Join-Path $root.FullName '../wang'))
$bundle=Get-BeInstalledBundle
if ($Pack -and ($bundle -or $Action -cne 'Ensure' -or ![IO.Path]::IsPathFullyQualified($PackRoot) -or
    (($SourceCommit -or $env:GITHUB_ACTIONS -ceq 'true') -and $SourceCommit -cnotmatch '\A[a-f0-9]{40}\z'))) {
    throw 'Packing needs a fixed Wang source SHA and a private stage on the Windows build host'
}
if (!$Pack -and ($SourceCommit -or $PackRoot)) {throw 'The release source override is only valid with -Pack'}
$wang=Get-Wang -WangExe $WangExe
$versionText=(& $wang --version | Out-String).Trim()
if ($LASTEXITCODE -or $versionText -cnotmatch '\Awang (\d+\.\d+\.\d+)\z') {
    throw "Expected an exact Wang Release version, got: $versionText"
}
$compilerVersion=$Matches[1]
. "$root/tools/bootstrap/runtime.ps1"
. "$PSScriptRoot/embed-sdk.ps1"
$pin=Get-BeWindowsEmbedPin
if ($bundle) {
    $install=[IO.Path]::GetFullPath("$bundle/../..")
    $lock=Get-BeSdkLock
    $sdk=Read-BeWindowsEmbedSdk $install $wang -ExpectedVersion $lock.version -ExpectedCommit $lock.commit -ExpectedCompilerVersion $compilerVersion -RequirePublisherArchives:$PublisherArchives
    if ((Get-BeRuntimeHash "$root/tools/ios/WangEmbed.h") -cne $sdk.headerSha256) {throw 'Windows Embed SDK header mismatch'}
    return $sdk
}
$source=Get-BeEmbedSource $wangRoot $wang
$version=$source.Version
$tag=$source.Label
$tagCommit=$source.Commit
if ($Pack -and $SourceCommit) {
    $checkout=(& git --no-replace-objects -C $wangRoot rev-parse --verify 'HEAD^{commit}' | Out-String).Trim()
    if ($LASTEXITCODE -or $checkout -cne $SourceCommit -or $tagCommit -cne $SourceCommit) {
        throw 'Wang checkout or approved SDK pin differs from the reviewed package revision'
    }
}
$edition=''
if ($PublisherArchives -or ($Pack -and !$PSBoundParameters.ContainsKey('PublisherArchives'))) {
    $cargoText=(& git --no-replace-objects -C $wangRoot show "${tagCommit}:crates/wang-embed/Cargo.toml" | Out-String)
    if($LASTEXITCODE){throw "Cannot read Windows Embed source manifest at $tag"}
    $feature=$cargoText -cmatch '(?m)^publisher-archives\s*='
    if ($PublisherArchives -and !$feature) {
        throw "[blocked] Approved Wang source $tag lacks the Windows Embed publisher-archives feature."
    }
    if($feature){
        $headerText=(& git --no-replace-objects -C $wangRoot show "${tagCommit}:examples/embed/wang_embed.h" | Out-String)
        if($LASTEXITCODE){throw "Cannot read Windows Embed ABI header at $tag"}
        if(!(Test-BeWindowsEmbedPublisherHeader $headerText)){
            if($PublisherArchives){throw "[blocked] Approved Wang source $tag lacks the protected signed update ABI."}
        }else{
            $PublisherArchives=$true
        }
    }
}
if($PublisherArchives){$edition='-publisher'}
$triple=$pin.target
$compilerHash=Get-BeSha256File $wang
$target=Join-Path $wangRoot "target/be-windows-embed/$tag-$tagCommit-$($compilerHash.Substring(0,16))$edition"
if ($Pack) {
    # Never consume a cached staticlib or receipt prepared by another run.
    $target=Join-Path $PackRoot 'embed-target'
    Assert-BeRuntimePath $target
    if ([IO.Path]::Exists($target)) {throw 'Expected a fresh Windows Embed stage'}
}
$library=Join-Path $target "$triple/release/wang_embed.lib"
$manifest=Join-Path $target 'windows-embed.json'
$header=Join-Path $root.FullName 'tools/ios/WangEmbed.h'
$request=[ordered]@{
    format='be.windows-embed/1';target=$triple;tag=$tag;commit=$tagCommit;version=$version;abi=2
    compilerVersion=$compilerVersion;compilerSha256=$compilerHash;headerSha256=(Get-BeSha256File $header);library=$library
}
if ($PublisherArchives) { $request.publisherArchives=$true }
if ($Action -eq 'Plan') { return [pscustomobject]$request }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
    [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'Windows Wang Embed builds require a native Windows x64 host'
}

function Get-ReadyEmbed {
    if (!(Test-Path -LiteralPath $library -PathType Leaf) -or !(Test-Path -LiteralPath $manifest -PathType Leaf)) { return }
    try { $cached=Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json -AsHashtable }
    catch { return }
    foreach ($key in $request.Keys) { if ($cached[$key] -cne $request[$key]) { return } }
    $file=Get-Item -LiteralPath $library -Force
    if ($file.LinkType -or !$file.Length -or $file.Length -ne $cached.bytes -or
        (Get-BeSha256File $library) -cne $cached.sha256) { return }
    $dependencies=@($cached.nativeLibraries)
    if (!$dependencies.Count -or @($dependencies.Where({ $_ -isnot [string] -or $_ -cnotmatch '\A[0-9A-Za-z_]+\.lib\z' })).Count) { return }
    return [pscustomobject]$cached
}

$lockName='Local\BlackEngineWindowsEmbed-'+(Get-BeSha256Text $target)
$mutex=[Threading.Mutex]::new($false,$lockName)
$locked=$false
try {
    try { $locked=$mutex.WaitOne([TimeSpan]::FromMinutes(10)) }
    catch [Threading.AbandonedMutexException] { $locked=$true }
    if (!$locked) { throw 'Timed out waiting for the Windows Wang Embed cache' }
    if (!$Pack) {
        $ready=Get-ReadyEmbed
        if ($ready) { return $ready }
    }

    . "$PSScriptRoot/msvc.ps1"
    $cargo=(Get-Command cargo -CommandType Application -ErrorAction Stop).Source
    $rustc=(Get-Command rustc -CommandType Application -ErrorAction Stop).Source
    $sysroot=(& $rustc --print sysroot | Out-String).Trim()
    if ($LASTEXITCODE -or ![IO.Directory]::Exists((Join-Path $sysroot "lib/rustlib/$triple/lib"))) {
        throw "Install the Rust target $triple before building Windows Wang Embed"
    }

    $work=[IO.Directory]::CreateTempSubdirectory('be-window-embed-').FullName
    try {
        $archive=Join-Path $work 'release.zip'
        $source=Join-Path $work 'source'
        # The upstream header has text=auto. A Windows checkout can otherwise
        # rewrite its LF bytes to CRLF even when archiving a fixed commit.
        & git --no-replace-objects -C $wangRoot -c core.autocrlf=false -c core.eol=lf archive --format=zip "--output=$archive" $tagCommit
        if ($LASTEXITCODE) { throw "Cannot archive Wang Release $tag" }
        Expand-Archive -LiteralPath $archive -DestinationPath $source
        $releaseHeader=Join-Path $source 'examples/embed/wang_embed.h'
        if ((Get-BeSha256File $releaseHeader) -cne $request.headerSha256) {
            throw "BlackEngine Wang Embed ABI header differs from Wang Release $tag"
        }
        if ($Pack) {
            $cargoToml=[IO.File]::ReadAllText("$source/Cargo.toml")
            if ($request.headerSha256 -cne $pin.headerSha256 -or $cargoToml -cnotmatch ('(?m)^version\s*=\s*"'+[regex]::Escape($version)+'"\s*$')) {
                throw 'Unapproved ABI header or compiler version differs from the reviewed Wang source'
            }
        }
        $flags=@('-C','target-feature=+crt-static')
        if ($Pack) {
            # Avoid host-specific paths from compiler diagnostics in the SDK.
            foreach ($base in @($source,$target,$sysroot,$env:CARGO_HOME,$env:RUSTUP_HOME,$HOME,$work)) {
                if ($base) {$flags+="--remap-path-prefix=$base=/wang"}
            }
        }
        $variables=@{
            CARGO_TARGET_DIR=$target
            CARGO_ENCODED_RUSTFLAGS=($flags -join [char]31)
            CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_LINKER="$vc/bin/Hostx64/x64/link.exe"
            LIB=("$vc/lib/x64","$lib/ucrt/x64","$lib/um/x64" -join ';')
            INCLUDE=("$vc/include","$include/ucrt","$include/shared","$include/um","$include/winrt" -join ';')
            PATH=("$vc/bin/Hostx64/x64"+ [IO.Path]::PathSeparator +$env:PATH)
        }
        $original=@{}
        foreach ($key in $variables.Keys) {
            $original[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
            [Environment]::SetEnvironmentVariable($key,$variables[$key],'Process')
        }
        Push-Location -LiteralPath $source
        try {
            $cargoArgs=@('rustc','--color','never','--locked','-p','wang-embed','--lib','--release','--target',$triple)
            if ($PublisherArchives) { $cargoArgs+=@('--features','publisher-archives') }
            $log=@(Invoke-BeProcess $cargo ($cargoArgs+@('--','--print=native-static-libs')) 1200 -SlotWaitSeconds 30)
        } finally {
            Pop-Location
            foreach ($key in $variables.Keys) { [Environment]::SetEnvironmentVariable($key,$original[$key],'Process') }
        }
        $note=$log | Select-String -Pattern '^note: native-static-libs: (.+)$' | Select-Object -Last 1
        if (!$note -or ![IO.File]::Exists($library)) { throw 'Rust did not publish the Wang Embed library and native link requirements' }
        $dependencies=@(ConvertTo-BeWindowsLinkLibraries $note.Matches[0].Groups[1].Value | Select-Object -Unique)
        $receipt=[ordered]@{}
        foreach ($key in $request.Keys) { $receipt[$key]=$request[$key] }
        $receipt.bytes=(Get-Item -LiteralPath $library).Length
        $receipt.sha256=Get-BeSha256File $library
        $receipt.nativeLibraries=$dependencies
        if ($Pack) {return [pscustomobject]$receipt}
        $temporary=Join-Path $target "$([guid]::NewGuid().ToString('N')).json"
        [IO.File]::WriteAllText($temporary,($receipt | ConvertTo-Json -Compress))
        [IO.File]::Move($temporary,$manifest,$true)
        return [pscustomobject]$receipt
    } finally { Remove-Item -LiteralPath $work -Recurse -Force }
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
