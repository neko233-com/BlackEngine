#requires -Version 7.5
# Resolve the exact editor-pinned GUI package and require the scene APIs used by
# the macOS Player. A filename alone is not enough to satisfy this contract.
. (Join-Path (Split-Path $PSScriptRoot) 'resolve-gui.ps1')

function Get-BeMacMetalHostMissingApi([string]$Source) {
    $missing=[Collections.Generic.List[string]]::new()
    foreach($class in 'MetalHost','MetalScene','MetalMesh','MetalImage'){
        if($Source -cnotmatch ('(?m)^\s*pub\s+class\s+'+[regex]::Escape($class)+'\b')){$missing.Add("class $class")}
    }
    foreach($name in 'new_offscreen','open','valid','poll','close','begin','end','capture',
        'new_scene','scene_valid','close_scene','upload_mesh','mesh_valid','close_mesh',
        'begin_scene','scene_mesh','end_scene','draw_scene','empty_image','region','label','blit','rgba'){
        if($Source -cnotmatch ('(?m)^\s*pub\s+fn\s+'+[regex]::Escape($name)+'\s*\(')){$missing.Add("function $name")}
    }
    foreach($field in 'width:int64','height:int64','closed:bool','code:int64'){
        $parts=$field.Split(':',2)
        if($Source -cnotmatch ('\b'+[regex]::Escape($parts[0])+'\s*:\s*'+[regex]::Escape($parts[1])+'\b')){$missing.Add("field $field")}
    }
    if($Source -cnotmatch 'MTLCreateSystemDefaultDevice' -or $Source -cnotmatch 'Metal\.framework'){$missing.Add('native Metal device setup')}
    if($Source -match '(?m)^\s*import\s+"(?:WebKit|webview)(?:/|")'){$missing.Add('no WebKit import')}
    return ,$missing.ToArray()
}

function Resolve-BeMacMetalHost([string]$Editor) {
    if(!$Editor){$Editor=Join-Path (Split-Path $PSScriptRoot) '../editor'}
    $pin=Read-BeGuiPin ([IO.File]::ReadAllText((Join-Path $Editor 'wang.toml'))) ([IO.File]::ReadAllText((Join-Path $Editor 'wang.lock')))
    $guiRoot=Get-BeGuiRoot -Editor $Editor
    $path=Join-Path $guiRoot 'src/metal_host.wang'
    $file=Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    if(!$file -or $file.PSIsContainer -or $file.LinkType -or
       ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -gt 2MB){
        throw "[blocked] locked wang-gui $($pin.Tag) has no regular src/metal_host.wang; pin a verified Metal scene host before exporting macOS Player."
    }
    $missing=Get-BeMacMetalHostMissingApi ([IO.File]::ReadAllText($file.FullName))
    if($missing.Count){
        throw "[blocked] locked wang-gui $($pin.Tag) Metal host lacks Player APIs: $($missing -join ', ')."
    }
    [pscustomobject]@{Root=$guiRoot;Path=$file.FullName;Tag=$pin.Tag;Commit=$pin.Commit
        Sha256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
}
