#requires -Version 7.7
# Build the Wang Embed static library from the exact installed Release tag.
[CmdletBinding()]
param([ValidateSet('Plan','Ensure')][string]$Action='Plan')
$ErrorActionPreference='Stop'
$root=Get-Item (Join-Path $PSScriptRoot '../..')
. "$root/tools/wang.ps1"
$wangRoot=[IO.Path]::GetFullPath((Join-Path $root.FullName '../wang'))
$wang=Get-Wang
$versionText=(& $wang --version | Out-String).Trim()
if ($LASTEXITCODE -or $versionText -cnotmatch '\Awang (\d+\.\d+\.\d+)\z') {
    throw "Expected an exact Wang Release version, got: $versionText"
}
$version=$Matches[1]
$tag="v$version"
$tagCommit=(& git -C $wangRoot rev-parse --verify "$tag^{commit}" | Out-String).Trim()
if ($LASTEXITCODE -or $tagCommit -cnotmatch '\A[0-9a-f]{40}\z') { throw "Missing exact Wang source tag: $tag" }
$triple='x86_64-pc-windows-msvc'
$compilerHash=Get-BeSha256File $wang
$target=Join-Path $wangRoot "target/be-windows-embed/$tag-$tagCommit-$($compilerHash.Substring(0,16))"
$library=Join-Path $target "$triple/release/wang_embed.lib"
$manifest=Join-Path $target 'windows-embed.json'
$header=Join-Path $root.FullName 'tools/ios/WangEmbed.h'
$request=[ordered]@{
    format='be.windows-embed/1';target=$triple;tag=$tag;commit=$tagCommit;abi=2
    compilerSha256=$compilerHash;headerSha256=(Get-BeSha256File $header);library=$library
}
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
    $ready=Get-ReadyEmbed
    if ($ready) { return $ready }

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
        & git -C $wangRoot archive --format=zip "--output=$archive" $tagCommit
        if ($LASTEXITCODE) { throw "Cannot archive Wang Release $tag" }
        Expand-Archive -LiteralPath $archive -DestinationPath $source
        $releaseHeader=Join-Path $source 'examples/embed/wang_embed.h'
        if ((Get-BeSha256File $releaseHeader) -cne $request.headerSha256) {
            throw "BlackEngine Wang Embed ABI header differs from Wang Release $tag"
        }
        $variables=@{
            CARGO_TARGET_DIR=$target
            CARGO_ENCODED_RUSTFLAGS=('-C'+[char]31+'target-feature=+crt-static')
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
            $log=@(Invoke-BeProcess $cargo @('rustc','--color','never','--locked','-p','wang-embed','--lib','--release','--target',$triple,'--','--print=native-static-libs') 1200 -SlotWaitSeconds 30)
        } finally {
            Pop-Location
            foreach ($key in $variables.Keys) { [Environment]::SetEnvironmentVariable($key,$original[$key],'Process') }
        }
        $note=$log | Select-String -Pattern '^note: native-static-libs: (.+)$' | Select-Object -Last 1
        if (!$note -or ![IO.File]::Exists($library)) { throw 'Rust did not publish the Wang Embed library and native link requirements' }
        $dependencies=@($note.Matches[0].Groups[1].Value.Trim() -split '\s+' | Select-Object -Unique)
        if (@($dependencies.Where({ $_ -cnotmatch '\A[0-9A-Za-z_]+\.lib\z' })).Count) {
            throw 'Unexpected Windows Wang Embed link requirement'
        }
        $receipt=[ordered]@{}
        foreach ($key in $request.Keys) { $receipt[$key]=$request[$key] }
        $receipt.bytes=(Get-Item -LiteralPath $library).Length
        $receipt.sha256=Get-BeSha256File $library
        $receipt.nativeLibraries=$dependencies
        $temporary=Join-Path $target "$([guid]::NewGuid().ToString('N')).json"
        [IO.File]::WriteAllText($temporary,($receipt | ConvertTo-Json -Compress))
        [IO.File]::Move($temporary,$manifest,$true)
        return [pscustomobject]$receipt
    } finally { Remove-Item -LiteralPath $work -Recurse -Force }
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
