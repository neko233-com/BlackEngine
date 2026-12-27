#requires -Version 7.7
param([Parameter(Mandatory)][string]$OutDir)
$ErrorActionPreference='Stop'
$glsl=(Get-Command glslangValidator -CommandType Application -ErrorAction Stop).Source
$validate=(Get-Command spirv-val -CommandType Application -ErrorAction Stop).Source
$out=[IO.Directory]::CreateDirectory([IO.Path]::GetFullPath($OutDir)).FullName
foreach ($stage in 'vert','frag') {
    $file=Join-Path $out "mesh.$stage.spv"
    & $glsl -V --target-env vulkan1.0 -S $stage -o $file (Join-Path $PSScriptRoot "mesh.$stage")
    if ($LASTEXITCODE) { throw "Linux Vulkan mesh $stage shader compilation failed" }
    & $validate --target-env vulkan1.0 $file
    if ($LASTEXITCODE) { throw "Invalid Linux Vulkan mesh $stage SPIR-V" }
}
