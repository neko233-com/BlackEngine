#requires -Version 7.7
# Isolated editor builds mirror the monorepo's editor/src -> ../../src tree.
# Keep the reviewed runtime closure small. No project code or lifecycle hooks.
param([Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference='Stop'
$modules=@{
    'core'='Bmath Deflate Image Png Scene Texture TextureAstc TextureAstcWeights TextureAstcColor TextureBc TextureBc7 TextureEtc2'
    'render'='Pipeline Raster Shade Shadow Billboard SpriteMips'
    'particles'='Pool Sim'
    'graphics'='CanvasGl WglContext'
    'ui'='CanvasAsset CanvasEmitter CanvasStage CanvasSystem Canvas WorldCanvas Event Batch Text TextField'
}
$base=Get-Item -LiteralPath $Destination
if(!$base.PSIsContainer -or $base.LinkType -or (Test-Path -LiteralPath "$Destination/src")){throw 'Expected fresh staging root'}
foreach($folder in $modules.Keys){
    $target=[IO.Directory]::CreateDirectory("$Destination/src/$folder")
    foreach($name in $modules[$folder].Split(' ')){
        $file=Get-Item -LiteralPath "$PSScriptRoot/../../src/$folder/$name.wang"
        if($file.PSIsContainer -or $file.LinkType){throw "Expected regular module $name"}
        Copy-Item -LiteralPath $file.FullName -Destination $target.FullName
    }
}
