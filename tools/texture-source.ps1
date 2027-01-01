#requires -Version 7.5
# Resolve authoring dependencies for the standalone and graph importers.
. "$PSScriptRoot/asset-guid-map.ps1"
. "$PSScriptRoot/player-boundary.ps1"
function Assert-BeTextureScope([string]$Path) {
    if (!$env:WANG_SANDBOX) { return }
    $fence=[IO.Path]::GetFullPath($env:WANG_SANDBOX,$PWD.Path)
    $relative=[IO.Path]::GetRelativePath($fence,$Path).Replace('\','/')
    if ([IO.Path]::IsPathRooted($relative) -or $relative -ceq '..' -or $relative.StartsWith('../')) {
        throw "Texture source, output and private staging must fit inside WANG_SANDBOX. Outside scope: $Path"
    }
}
function Get-BeTextureFile([string]$Path) {
    Assert-BeTextureScope ([IO.Path]::GetFullPath($Path,$PWD.Path))
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        (!$IsWindows -and $item.UnixStat.ItemType -ne 'File') -or $item.Length -lt 1 -or $item.Length -gt 32MB) {
        throw "Expected a regular texture source up to 32 MiB: $Path"
    }
    Assert-BePlayerInput $item.FullName
    return $item
}
function Get-BeTextureSources([string]$Path,[string]$Expected) {
    $source=Get-BeTextureFile $Path
    $files=[Collections.Generic.List[string]]::new()
    if ($source.Extension -notin '.png','.webp','.gif','.jpg','.jpeg','.bmp','.tga') {
        # Inspect the descriptor only to resolve project files. Do not send
        # project paths or metadata to the pixel decoder.
        $opts=[Text.Json.JsonDocumentOptions]::new()
        $opts.MaxDepth=4
        $raw=[IO.File]::ReadAllBytes($source.FullName)
        if ([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($raw)) -cne $Expected) {
            throw "Source changed before resolving layers: $Path"
        }
        $body=[Text.UTF8Encoding]::new($false,$true).GetString($raw)
        if ($body.Length -and $body[0] -eq [char]0xfeff) { $body=$body.Substring(1) }
        $doc=[Text.Json.JsonDocument]::Parse($body,$opts)
        try {
            $obj=$doc.RootElement
            if ($obj.GetProperty('format').GetString() -ceq 'be.layers/1') {
                $layers=$obj.GetProperty('layers')
                if (@($obj.EnumerateObject()).Count -ne 2 -or $layers.GetArrayLength() -notin 2..64) {
                    throw 'Expected 2..64 texture layers'
                }
                foreach ($layer in $layers.EnumerateArray()) {
                    if (@($layer.EnumerateObject()).Count -ne 2 -or $layer.GetProperty('id').GetDouble() -ne $files.Count+1) {
                        throw 'Expected ordered layer IDs 1..N'
                    }
                    $rel=$layer.GetProperty('source').GetString()
                    if ($rel -cmatch '\Aguid:([0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15})\z') {
                        $rel=Resolve-GuidAsset $source.DirectoryName $Matches[1]
                    }
                    if ($rel -notmatch '\.(json|png|webp|gif|jpg|jpeg|bmp|tga)\z' -or $rel.Length -gt 4089) { throw 'Expected relative PNG, WebP or palette JSON' }
                    $file=$source.DirectoryName
                    foreach ($part in $rel.Split('/')) {
                        if ($part -cnotmatch '\A[\p{L}\p{N}_-][\p{L}\p{N}_. -]{0,254}\z' -or $part -match '[. ]\z' -or
                            $part -match '\A(con|prn|aux|nul|(?:com|lpt)[0-9¹²³])\s*(\.|\z)') { throw "Invalid layer path: $rel" }
                        $file=[IO.Path]::Combine($file,$part)
                        if ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint) { throw 'Layer links are forbidden' }
                    }
                    $files.Add((Get-BeTextureFile $file).FullName)
                }
            }
        } finally { $doc.Dispose() }
    }
    if (!$files.Count) { $files.Add($source.FullName) }
    return $files.ToArray()
}
function Get-BeTextureRecipe {
    'texture-wang/1'
    Get-BeSha256File (Get-Wang)
    foreach ($file in 'texture-source.ps1','../src/tools/CookTexture.wang','../src/tools/TextureCook.wang',
        '../src/core/RasterDecode.wang','../src/core/Gif.wang','../src/core/PngPalette.wang','../packages/asset-library/src/Tga.wang','../src/core/WebP.wang','../src/core/PngDecode.wang','../packages/asset-library/src/Gzip.wang','../packages/asset-library/simd-policy/src/SimdPolicy.wang') {
        Get-BeSha256File "$PSScriptRoot/$file"
    }
}
function Write-BeTextureFile([string]$Path,[byte[]]$Data,[ref]$Changed) {
    Assert-BeTextureScope $Path
    $dir=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    if (($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ([IO.File]::Exists($Path) -and ([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReparsePoint))) { throw 'Unexpected texture output link' }
    if ($Changed) { $Changed.Value=$false }
    $existing=[IO.FileInfo]::new($Path)
    if ($existing.Exists -and $existing.Length -eq $Data.Length -and
        (Get-BeSha256File $Path) -ceq [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($Data))) {return}
    $tmp=Join-Path $dir.FullName ('.be-texture-'+[guid]::NewGuid().ToString('N'))
    try {
        [IO.File]::WriteAllBytes($tmp,$Data)
        [IO.File]::Move($tmp,$Path,$true)
        if ($Changed) { $Changed.Value=$true }
    } finally { [IO.File]::Delete($tmp) }
}
function Invoke-BeTextureCook([string[]]$Files,$Hashes,[switch]$WideEmbeddedPng) {
    $root=Split-Path -Parent $PSScriptRoot
    $sandbox=$env:WANG_SANDBOX
    if ($sandbox) {
        $storage=if (Get-BeInstalledBundle) {Get-BeInstalledData} else {$root}
        Assert-BeTextureScope "$storage/.wang-tmp/be-guard"
    }
    $run=New-BeRunCache
    try {
        $work=$run.FullName
        # Resolve GUIDs before snapshotting. The private names contain no
        # user path components, and repeated layers remain repeated.
        $modes=for ($i=0;$i -lt $Files.Count;$i++) {
            $file=Get-BeTextureFile $Files[$i]
            $ext=$file.Extension.TrimStart(".").ToLowerInvariant()
            if ($ext -eq "jpeg") { $ext="jpg" }
            if ($ext -notin "png","webp","gif","jpg","bmp","tga") { $ext="json" }
            $copy="$work/$i.$ext"
            [IO.File]::Copy($file.FullName,$copy)
            if ((Get-BeSha256File $copy) -cne $Hashes[$file.FullName]) { throw "Input changed before cook: $file" }
            $ext
        }
        $wang=Get-Wang
        Push-Location -LiteralPath $root
        try {
            $entry=if($WideEmbeddedPng){'src/tools/CookWidePng.wang'}else{'src/tools/CookTexture.wang'}
            $app=Invoke-BeBuildBin -Wang $wang -Root $root -Entry $entry -OutDir "$work/bin" -RequireOwnership -TimeoutSeconds 180 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
        } finally { Pop-Location }
        $lines=[Collections.Generic.List[string]]::new()
        Push-Location -LiteralPath $work
        try {
            if ($sandbox) { $env:WANG_SANDBOX=$work }
            Invoke-BeProcess $app.Exe.FullName @($modes) 120 -SlotWaitSeconds 30 | ForEach-Object { $lines.Add([string]$_) }
        } catch {
            throw ("Texture import failed: "+$_.Exception.Message+' '+(($lines|Select-Object -Last 8) -join ' '))
        } finally {
            Pop-Location
            if ($sandbox) { $env:WANG_SANDBOX=$sandbox }
        }
        if ($lines.Count -ne 1 -or $lines[0] -cne 'BTX_OK') { throw 'Unexpected texture import result' }
        $bytes=[IO.File]::ReadAllBytes("$work/output.betex")
        $wide=if($WideEmbeddedPng){@{WideEmbeddedPng=$true;EmbeddedPlatform='windows'}}else{@{}}
        & "$PSScriptRoot/update-player.ps1" -Texture -ValidatePayload $bytes @wide
        return ,$bytes
    } finally { Close-BeRunCache $run }
}
