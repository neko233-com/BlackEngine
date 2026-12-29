#requires -Version 7.7
# Build the single-owner WeChat display VM from a reviewed, matching Wang tree.
param([Parameter(Mandatory)][string]$Source,
      [Parameter(Mandatory)][string]$Stage,
      [string]$WangRepo="$PSScriptRoot/../../wang")
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/../editor/tools/resolve-compiler.ps1"
$compiler=Resolve-PublishedEditorCompiler
$repo=(Resolve-Path -LiteralPath $WangRepo).Path
$pin=Get-BeEmbedSource $repo $compiler
$dest=(Resolve-Path -LiteralPath $Stage).Path
$adapter="$PSScriptRoot/../minigame/display"
$patch="$adapter/wang-$($pin.version).patch"
if (!(Test-Path -LiteralPath $patch -PathType Leaf)) { throw "Unreviewed Wang display runtime $($pin.version)" }
Invoke-BeProcess $compiler @('check',$Source,'--ownership') 120 -SlotWaitSeconds 30 | Out-Host
Invoke-BeProcess $compiler @('build-lib',$Source,'-o',"$dest/player.wanglib",'--target','server','--strip-editor') 300 -SlotWaitSeconds 30 | Out-Host
$info=Get-Content -LiteralPath "$dest/player.pack.json" -Raw | ConvertFrom-Json
if ($info.compiler_version -cne $pin.version -or !$info.execution.wbc_complete -or
    $info.stats.aot_only -or $info.stats.skipped -or $info.static_paths.Count) { throw 'Incomplete or incompatible Wang display image' }
[IO.File]::Move("$dest/player.wanglib","$dest/player.bin")
# Cache the compiled VM only. Rebuild the game image from project sources every time.
$rust=(& rustc -Vv | Out-String)
$key="$($pin.commit)/$rust/$((Get-FileHash $patch).Hash)/$((Get-FileHash "$adapter/session.rs").Hash)"
$id=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($key)))
$cache=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/wechat-runtime/$id").FullName
if (![IO.File]::Exists("$cache/game.wasm")) {
    $temp=[IO.Directory]::CreateTempSubdirectory('be-wx-vm-')
    Push-Location $temp.FullName
    try {
        & git --no-replace-objects -C $repo archive --format=tar --output="$($temp.FullName)/source.tar" $pin.commit Cargo.toml Cargo.lock crates
        & tar -xf source.tar
        & git apply --check $patch
        & git apply $patch
        Copy-Item -LiteralPath "$adapter/session.rs" -Destination 'crates/wang-wasm/src/lib.rs' -Force
        & cargo build --locked -p wang-wasm --target wasm32-unknown-unknown --release --target-dir target `
            --config 'profile.release.opt-level=3' --config 'profile.release.strip="symbols"' `
            --config 'profile.release.panic="abort"' --config 'profile.release.lto="thin"' `
            --config 'profile.release.codegen-units=1' 2>&1 | Tee-Object -FilePath 'build.log' | Out-Null
        $tmpFile="$cache/$([guid]::NewGuid().ToString('N')).wasm"
        [IO.File]::Copy("$($temp.FullName)/target/wasm32-unknown-unknown/release/wang_wasm.wasm",$tmpFile)
        [IO.File]::Move($tmpFile,"$cache/game.wasm",$true)
    } catch {
        if (Test-Path build.log) { Get-Content build.log -Tail 25 | Out-Host }
        throw
    } finally {
        Pop-Location
        $temp.Delete($true)
    }
}
[IO.File]::Copy("$cache/game.wasm","$dest/game.wasm")
