#requires -Version 7.7
# Return exactly the validated SPIR-V modules selected for this APK or AAB.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Ndk,
    [switch]$Sprites,
    [switch]$Particles,
    [switch]$Live2D,
    [switch]$DynamicPost,
    [Collections.IDictionary]$PostVolume
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$platform = if ($IsWindows) { 'windows-x86_64' } elseif ($IsMacOS) { 'darwin-x86_64' } elseif ($IsLinux) { 'linux-x86_64' } else { throw 'Unsupported Android NDK host' }
$bin = Join-Path $Ndk "shader-tools/$platform"
$suffix = $IsWindows ? '.exe' : ''
$compiler = Join-Path $bin "glslc$suffix"
$validator = Join-Path $bin "spirv-val$suffix"
foreach ($tool in $compiler,$validator) {
    if (!(Test-Path -LiteralPath $tool -PathType Leaf)) { throw "Missing managed Android NDK shader tool $tool" }
}
$pipelines = @($Sprites ? 'sprite' : 'player')
if ($Particles) { $pipelines += 'particle' }
if ($Live2D) { $pipelines += "live2d" }
if ($DynamicPost -or ($null -ne $PostVolume -and $PostVolume.enabled)) {
    $post = if ($DynamicPost) { & "$PSScriptRoot/../windows/post-shader.ps1" -Backend vulkan-dynamic }
        else { & "$PSScriptRoot/../windows/post-shader.ps1" -Backend vulkan -Volume $PostVolume }
    $pipelines += 'post'
}
$modules = [ordered]@{}
$temp = [IO.Directory]::CreateTempSubdirectory('be-vulkan-').FullName
try {
    foreach ($pipeline in $pipelines) {
        foreach ($stage in 'vert','frag') {
            $name = "$pipeline.$stage"
            if ($pipeline -eq 'post') {
                $source = $stage -eq 'vert' ? $post.Vertex : $post.Fragment
            } else {
                # The scene and sprite stages share their math with desktop GLSL.
                $source = [IO.File]::ReadAllText("$PSScriptRoot/shaders/$name").Replace('#version 330 core','#version 450')
            }
            [IO.File]::WriteAllText("$temp/$name", $source)
            $file = "$temp/$name.spv"
            & $compiler --target-env=vulkan1.0 -O -Werror -DBE_VULKAN=1 "-I$PSScriptRoot/shaders" "$temp/$name" -o $file | Out-Host
            if ($LASTEXITCODE) { throw "Vulkan shader compilation failed for $name" }
            & $validator --target-env vulkan1.0 $file | Out-Host
            if ($LASTEXITCODE) { throw "SPIR-V validation failed for $name" }
            $modules["$name.spv"] = [IO.File]::ReadAllBytes($file)
        }
    }
    return $modules
} finally {
    [IO.Directory]::Delete($temp, $true)
}
