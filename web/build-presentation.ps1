#requires -Version 7.7
# Resolve the gameplay and optional presentation VMs before packaging a Web
# project. The paths returned here are local inputs, never player metadata.
param([Parameter(Mandatory)][string]$Stage,[switch]$GameplayOnly)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/tools/wang.ps1"
. "$PSScriptRoot/embed-sdk.ps1"
$compiler=Get-Wang
$sdk=Get-BeWebSdk $compiler -GameplayOnly:$GameplayOnly
$result=[ordered]@{source=$sdk.source;compilerSha256=$sdk.compilerSha256
    gameplayRuntime=$sdk.gameplay;gameplaySha256=$sdk.gameplaySha256}
if(!$GameplayOnly){
    $archive=Join-Path $Stage 'presentation.wanglib'
    $built=& "$root/tools/build-presentation.ps1" -OutFile $archive -Target server | ConvertFrom-Json
    $target=Join-Path $Stage 'presentation-embed.wasm'
    [IO.File]::Copy($sdk.embed,$target)
    if((Read-BeWebRuntimeHash $target 12MB) -cne $sdk.embedSha256 -or
       (Get-BeSha256File $archive) -cne $built.sha256){
        throw 'Web presentation candidate changed while staging'
    }
    $result.runtimeSha256=$sdk.embedSha256
    $result.archiveSha256=$built.sha256
}
if((Get-BeSha256File $compiler) -cne $sdk.compilerSha256){
    throw 'Wang Release changed during Web SDK preparation'
}
$result | ConvertTo-Json -Compress
