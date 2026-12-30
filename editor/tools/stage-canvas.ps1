#requires -Version 7.7
# Isolated editor builds mirror the monorepo's editor/src -> ../../src tree.
# Keep the reviewed runtime closure small. No project code or lifecycle hooks.
param([Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference='Stop'
$modules=@{
    'core'='Debug GameObject Component Bmath Deflate Image Png PngDecode PngPalette RasterDecode Gif WebP Scene Texture TextureAstc TextureAstcWeights TextureAstcColor TextureBc TextureBc7 TextureBc7Tables TextureEtc2'
    'render'='Pipeline Raster Shade Shadow Billboard SpriteMips MmdSpace MmdStatic MmdSkin MmdMotion MmdTextures AutoGi Post PostVolume PostVolumeReload PostComponents Cinematic CinematicRenderer CinematicTimeline CinematicScene CinematicPreview CinematicAssetJson CinematicBinding'
    'animation'='Timeline'
    'game'='SkillIndicator CinematicDirector CinematicPlayback'
    'editor'='TextureCreator DiagramDesign FbxPreview ProjectStudio AudioStudio AtlasStudio TerrainStudio VfxStudio VfxNaming VfxTextures PixelStudio'
    'scene'='DataAssetYaml'
    'tools'='BuildProfiles ModulePolicy Asmdef ModuleStrip TargetBuildConfig'
    'particles'='Pool Sim'
    'graphics'='CanvasGl WglContext DesktopGL DesktopRuntime'
    'platform'='DisplayTiming'
    'runtime'='PresentationClock'
    'ui'='DateTimePicker ProgressBar ModelView SceneUi CanvasAsset CanvasEmitter CanvasStage CanvasSystem Canvas WorldCanvas Event Batch Text TextField DynamicFont Typography UiDocument UiProfile CanvasFeedback ScrollView PsdReader PsdCanvas PsdText PsdEffects RichLabel DistanceField DistanceFont FontLibrary TextRenderer VectorOutline VectorText3D'
}
$base=Get-Item -LiteralPath $Destination
if(!$base.PSIsContainer -or $base.LinkType -or (Test-Path -LiteralPath "$Destination/src") -or
    (Test-Path -LiteralPath "$Destination/packages")){throw 'Expected fresh staging root'}
foreach($folder in $modules.Keys){
    $target=[IO.Directory]::CreateDirectory("$Destination/src/$folder")
    foreach($name in $modules[$folder].Split(' ')){
        $file=Get-Item -LiteralPath "$PSScriptRoot/../../src/$folder/$name.wang"
        if($file.PSIsContainer -or $file.LinkType){throw "Expected regular module $name"}
        Copy-Item -LiteralPath $file.FullName -Destination $target.FullName
    }
}
$packages=@{
    'asset-library'=@('Gzip.wang','Fbx.wang','FbxMesh.wang','FbxRig.wang','Tga.wang')
    'asset-library/simd-policy'=@('SimdPolicy.wang')
    'vfx'=@('Vfx.wang')
    'wang-mmd'=@('Mmd.wang','LegacyName.wang','Cp932.wang','Vmd.wang')
    'wang-gltf'=@('lib.wang','SkinnedAsset.wang','SkinPose.wang')
    'wang-aseprite'=@('lib.wang','Zlib.wang')
    'BlackEngine-IDE-OpenIdea'=@('Arguments.wang')
    'BlackEngine-IDE-VSCode'=@('Arguments.wang')
}
foreach($package in $packages.Keys){
    $target=[IO.Directory]::CreateDirectory("$Destination/packages/$package/src")
    foreach($name in $packages[$package]){
        $file=Get-Item -LiteralPath "$PSScriptRoot/../../packages/$package/src/$name"
        if($file.PSIsContainer -or $file.LinkType){throw "Expected regular module $package/$name"}
        [IO.File]::Copy($file.FullName,(Join-Path $target.FullName $name))
    }
}
