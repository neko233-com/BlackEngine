#requires -Version 7.7
# Isolated editor builds mirror the monorepo's editor/src -> ../../src tree.
# Keep the reviewed runtime closure small. No project code or lifecycle hooks.
param([Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference='Stop'
$modules=@{
    'core'='bmath image png scene texture texture_astc texture_astc_weights texture_astc_color texture_bc texture_bc7 texture_etc2'
    'render'='pipeline raster shade shadow billboard sprite_mips'
    'particles'='pool sim'
    'graphics'='canvas_gl wgl_context'
    'ui'='canvas_asset canvas_emitter canvas_stage canvas_system canvas world_canvas event batch text text_field'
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
