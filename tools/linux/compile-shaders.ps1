#requires -Version 7.7
param([Parameter(Mandatory)][string]$OutDir,[switch]$Presentation)
$ErrorActionPreference='Stop'
$glsl=(Get-Command glslangValidator -CommandType Application -ErrorAction Stop).Source
$validate=(Get-Command spirv-val -CommandType Application -ErrorAction Stop).Source
$out=[IO.Directory]::CreateDirectory([IO.Path]::GetFullPath($OutDir)).FullName
function Compile-Shader([string]$Name,[string]$Stage,[string]$Source) {
    $file=Join-Path $out "$Name.$Stage.spv"
    & $glsl -V --target-env vulkan1.0 -S $Stage -o $file $Source
    if ($LASTEXITCODE) { throw "Linux Vulkan $Name $Stage shader compilation failed" }
    & $validate --target-env vulkan1.0 $file
    if ($LASTEXITCODE) { throw "Invalid Linux Vulkan $Name $Stage SPIR-V" }
}
foreach ($stage in 'vert','frag') {
    Compile-Shader mesh $stage (Join-Path $PSScriptRoot "mesh.$stage")
}
if($Presentation){
    $shader=& "$PSScriptRoot/../windows/post-shader.ps1" -Backend vulkan-dynamic
    # The shared grade/fade shader owns its numeric ABI. Linux inserts the
    # caption blend before the fade, using a separate std430 coverage buffer.
    $layout='layout(location=0) out vec4 resultColor;'
    $fade='    int rgb=post.values[9];'
    if(!$shader.Fragment.Contains($layout) -or !$shader.Fragment.Contains($fade)){
        throw 'The Vulkan post shader no longer exposes the caption insertion points'
    }
    $captionLayout=@'
layout(set=0, binding=2, std430) readonly buffer Caption {
    ivec4 bounds;
    uint coverage[];
} caption;
'@
    $captionBlend=@'
    ivec2 at=pixel-caption.bounds.zw;
    if(all(greaterThanEqual(at,ivec2(0))) && all(lessThan(at,caption.bounds.xy))) {
        float a=float(caption.coverage[at.y*caption.bounds.x+at.x])/255.0;
        resultColor.rgb=mix(mix(resultColor.rgb,vec3(0.05,0.07,0.10),0.75),vec3(1.0),a);
    }
'@
    $fragment=$shader.Fragment.Replace($layout,$layout+"`n"+$captionLayout).Replace($fade,$captionBlend+"`n"+$fade)
    $scratch=[IO.Directory]::CreateTempSubdirectory('be-linux-vulkan-post-')
    try{
        foreach($stage in 'vert','frag'){
            $source=Join-Path $scratch.FullName "post.$stage"
            $text=if($stage -eq 'vert'){$shader.Vertex}else{$fragment}
            [IO.File]::WriteAllText($source,$text)
            Compile-Shader post $stage $source
        }
    }finally{$scratch.Delete($true)}
}
