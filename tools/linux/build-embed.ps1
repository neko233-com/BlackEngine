#requires -Version 7.7
# Build and cache the exact Wang Release Embed ABI for a native GNU Linux host.
param([switch]$Protected)
$ErrorActionPreference='Stop'
if (!$IsLinux -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'Linux Wang Embed builds require a native x64 Linux host'
}
$engine=(Get-Item "$PSScriptRoot/../..").FullName
. "$engine/tools/wang.ps1"
$wang=Get-Wang
$sibling=[IO.Path]::GetFullPath((Join-Path $engine '../wang'))
$pin=Get-BeEmbedSource $sibling $wang
$tag=$pin.Label
$commit=$pin.Commit
$triple='x86_64-unknown-linux-gnu'
$compiler=Get-BeSha256File $wang
$header=Get-BeSha256File "$engine/tools/ios/WangEmbed.h"
$suffix=if($Protected){'-protected'}else{''}
$target=Join-Path $sibling "target/be-linux-embed/$tag-$commit-$($compiler.Substring(0,16))$suffix"
$library=Join-Path $target "$triple/release/libwang_embed.so"
$manifest=Join-Path $target 'blackengine-embed.json'
$mutex=[Threading.Mutex]::new($false,'BlackEngineLinuxEmbed-'+(Get-BeSha256Text $target))
$locked=$false
try {
    try { $locked=$mutex.WaitOne([TimeSpan]::FromMinutes(10)) }
    catch [Threading.AbandonedMutexException] { $locked=$true }
    if (!$locked) { throw 'Timed out waiting for the Linux Wang Embed cache' }
    if ([IO.File]::Exists($manifest) -and [IO.File]::Exists($library)) {
        $cached=Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json -AsHashtable
        $artifact=Get-Item -LiteralPath $library -Force
        if (!$artifact.LinkType -and $cached.tag -ceq $tag -and $cached.commit -ceq $commit -and
            $cached.compiler -ceq $compiler -and $cached.header -ceq $header -and $cached.abi -eq 2 -and
            $cached.target -ceq $triple -and [bool]$cached.protected -eq [bool]$Protected -and
            $cached.sha256 -ceq (Get-BeSha256File $library)) {
            return [pscustomobject]@{library=$library;compiler=$compiler}
        }
    }
    $cargo=(Get-Command cargo -CommandType Application -ErrorAction Stop).Source
    $run=New-BeRunCache
    try {
        $zip=Join-Path $run.FullName 'release.zip'
        $src=Join-Path $run.FullName 'source'
        & git -C $sibling archive --format=zip "--output=$zip" $commit
        if ($LASTEXITCODE) { throw "Cannot archive Wang Release $tag" }
        Expand-Archive -LiteralPath $zip -DestinationPath $src
        $sdkHeader="$src/examples/embed/wang_embed.h"
        if($Protected){
            $content=[IO.File]::ReadAllText($sdkHeader)
            foreach($symbol in 'wang_embed_enable_signed_updates','wang_embed_apply_signed_update','wang_embed_signed_update_epoch'){
                if(!$content.Contains($symbol)){throw "Wang Release $tag lacks the signed update ABI: $symbol"}
            }
        }
        if ((Get-BeSha256File $sdkHeader) -cne $header) { throw "Wang Embed ABI header mismatch for $tag" }
        $original=$env:CARGO_TARGET_DIR
        Push-Location -LiteralPath $src
        try {
            $env:CARGO_TARGET_DIR=$target
            $arguments=@('build','--locked','-p','wang-embed','--lib','--release','--target',$triple)
            if($Protected){$arguments+=@('--features','publisher-archives')}
            Invoke-BeProcess $cargo $arguments 1200 -SlotWaitSeconds 30 |
                ForEach-Object { Write-Verbose $_ }
        } finally { Pop-Location; $env:CARGO_TARGET_DIR=$original }
        $artifact=Get-Item -LiteralPath $library -Force
        if ($artifact.LinkType -or $artifact.Length -lt 4096) { throw 'Invalid Wang Embed shared library output' }
        $receipt=@{tag=$tag;commit=$commit;target=$triple;compiler=$compiler;header=$header;abi=2;protected=[bool]$Protected;sha256=(Get-BeSha256File $library)}
        $pending=Join-Path $target "$([guid]::NewGuid().ToString('N')).json"
        [IO.File]::WriteAllText($pending,($receipt|ConvertTo-Json -Compress))
        [IO.File]::Move($pending,$manifest,$true)
        return [pscustomobject]@{library=$library;compiler=$compiler}
    } finally { Close-BeRunCache $run }
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
