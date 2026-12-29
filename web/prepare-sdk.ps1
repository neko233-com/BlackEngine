#requires -Version 7.7
# Populate the ordinary, content-addressed SDK cache from the published binaries.
param([Parameter(Mandatory)][string]$Archive)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/tools/wang.ps1"
. "$root/editor/tools/resolve-compiler.ps1"
. "$PSScriptRoot/embed-sdk.ps1"
$wang=Resolve-PublishedEditorCompiler
$repo=[IO.Path]::GetFullPath("$root/../wang")
$pin=Get-BeEmbedSource $repo $wang
$release=Get-BeSdkLock
$name="wang-web-embed-sdk-$($release.version)-wasm32-unknown-unknown.zip"
$expected=$release.archives[$name]
$digest=Get-BeRuntimeHash $wang
$directory=Join-Path $repo "target/be-web-embed-$($pin.Version)/$($pin.Commit)/$digest/sdk"
$run=New-BeRunCache
$work=$run.FullName
$mutex=[Threading.Mutex]::new($false,'BlackEngine-Web-'+(Get-BeSha256Text $directory))
$locked=$false
$original=$env:WANG_WASM_RUNTIME
try{
    try{$locked=$mutex.WaitOne([TimeSpan]::FromMinutes(2))}catch [Threading.AbandonedMutexException]{$locked=$true}
    if(!$locked){throw 'Timed out waiting for the Web SDK cache'}
    Copy-Item -LiteralPath $Archive -Destination "$work/sdk.zip"
    if((Get-BeRuntimeHash "$work/sdk.zip") -cne $expected){throw 'Published Web SDK checksum mismatch'}
    Expand-Archive -LiteralPath "$work/sdk.zip" -DestinationPath "$work/web"
    $manifest=Get-Content "$work/web/manifest.json" -Raw | ConvertFrom-Json -AsHashtable
    $embedHash=Read-BeWebRuntimeHash "$work/web/wang_embed.wasm" 12MB
    if($manifest.format -cne 'wang-web-embed-sdk/1' -or $manifest.source -cne $pin.Commit -or
        $manifest.version -cne $release.version -or $manifest.target -cne 'wasm32-unknown-unknown' -or
        $manifest.abi_version -ne 2 -or $manifest.scratch_version -ne 1 -or
        $manifest.files['wang_embed.wasm'].sha256 -cne $embedHash -or
        (Get-BeRuntimeHash "$work/web/wang_embed.h") -cne $release.headerSha256 -or
        (Get-BeRuntimeHash "$work/web/wang_embed_web.h") -cne $release.webHeaderSha256){
        throw 'Web SDK source or ABI differs from the selected Wang release'
    }
    # Ask the verified CLI to emit its embedded gameplay VM, without a runtime override.
    $env:WANG_WASM_RUNTIME=$null
    [IO.File]::WriteAllText("$work/Entry.wang",'fn main(){Io.Println("ok");}')
    Push-Location $work
    try{$null=Invoke-BeProcess $wang @('build','Entry.wang','--target','wasm','-o','bundle') 120 -SlotWaitSeconds 30}
    finally{Pop-Location}
    $gameHash=Read-BeWebRuntimeHash "$work/bundle/wang_wasm.wasm" 16MB
    if((Get-BeRuntimeHash $wang) -cne $digest){throw 'Compiler changed during Web SDK preparation'}
    $receipt=[ordered]@{format='be.web-embed/2';source=$pin.Commit;compilerSha256=$digest
        target='wasm32-unknown-unknown';gameplaySha256=$gameHash;embedSha256=$embedHash;abi=2;scratch=1}
    [IO.File]::WriteAllText("$work/web-embed.json",($receipt|ConvertTo-Json -Compress))
    Assert-BeRuntimePath $directory
    $null=[IO.Directory]::CreateDirectory($directory)
    foreach($path in 'web/wang_embed.wasm','bundle/wang_wasm.wasm','web-embed.json'){
        $tmp="$directory/.$([guid]::NewGuid().ToString('N')).tmp"
        try{
            [IO.File]::Copy("$work/$path",$tmp)
            [IO.File]::Move($tmp,(Join-Path $directory (Split-Path $path -Leaf)),$true)
        }finally{[IO.File]::Delete($tmp)}
    }
    $null=Read-BeWebSdk $directory $digest $pin.Commit
    $receipt|ConvertTo-Json -Compress
}finally{
    $env:WANG_WASM_RUNTIME=$original
    if($locked){$mutex.ReleaseMutex()}
    $mutex.Dispose()
    Close-BeRunCache $run
}
