# Only the disposable probe copy gets a new ID. The APK and WBC inventory
# must agree even when the development packager appends ".dev".
function New-AndroidProbe {
    param([string]$Source,[string]$Out,[string]$Id,[int]$Speed=1)
    $tools=(Get-Item "$PSScriptRoot/../..").FullName
    $copy=(New-Item -ItemType Directory -Path "$Out/probe-project").FullName
    foreach ($part in 'blackengine.project.json','src','assets','game.settings.json','game.modules.json','wang.toml','wang.lock') {
        if (Test-Path -LiteralPath "$Source/$part") { Copy-Item -LiteralPath "$Source/$part" -Destination $copy -Recurse }
    }
    $identity=& "$tools/player-identity.ps1" -Project $copy -Initialize -ApplicationId $Id
    $stage=(New-Item -ItemType Directory -Path "$Out/stage").FullName
    . "$tools/player-boundary.ps1"
    Copy-Item -LiteralPath "$tools/../wang.toml" -Destination $stage
    Copy-BePlayerSources "$tools/../src" "$stage/src"
    $entry="$stage/src/PlayerGeometry.wang"
    $modules="$Out/modules"
    $receipt=& "$tools/build-wanglib.ps1" -Source $copy -Action Build -Platform android -Speed $Speed -PlayerEntry $entry -Out $modules |
        ConvertFrom-Json -AsHashtable
    if (!$receipt.wbcComplete -or $receipt.applicationId -cne $Id -or $receipt.platform -cne 'android') {
        throw "Invalid Android WBC probe inventory for $Id"
    }
    return @{Project=$copy;Entry=$entry;ModuleDirectory=$modules;VersionCode=$identity.build;VersionName=$identity.version}
}

# Inspect the finished package, independently of the shader compiler's input list.
# AAB entries live in base/. Android delivers the same bytes in the base APK.
function Assert-VulkanPackage {
    param(
        [Parameter(Mandatory)][IO.Compression.ZipArchive]$Archive,
        [ValidateSet('','base/')][string]$Prefix='',
        [Nullable[bool]]$Sprites,
        [Nullable[bool]]$Particles,
        [Nullable[bool]]$Post
    )
    $dex=$Archive.GetEntry(($Prefix ? 'base/dex/classes.dex' : 'classes.dex'))
    if (!$dex -or $dex.Length -gt 16MB) { throw 'Missing or oversized player DEX' }
    $reader=[IO.StreamReader]::new($dex.Open(),[Text.Encoding]::Latin1,$false)
    try { $code=$reader.ReadToEnd() } finally { $reader.Dispose() }
    if (!$code.Contains('Lcom/blackengine/player/Vulkan;') -or !$code.Contains('VULKAN_READY') -or
        $code -cmatch 'Landroid/opengl/(GLES|EGL|GLSurfaceView)|Landroid/webkit/WebView;') {
        throw 'Expected the native Android Vulkan player in classes.dex'
    }
    $assets=$Prefix+'assets/'
    if ($null -eq $Sprites) { $Sprites=$null -ne $Archive.GetEntry($assets+'sprite.vert.spv') }
    $hasParticles=$code.Contains('Lcom/blackengine/player/ParticleBatch;')
    if ($null -ne $Particles -and $Particles -ne $hasParticles) { throw 'Unexpected particle player inclusion' }
    if ($null -eq $Post) { $Post=$null -ne $Archive.GetEntry($assets+'post.vert.spv') }
    $pipelines=@($Sprites ? 'sprite' : 'player')
    if ($hasParticles) { $pipelines+='particle' }
    if ($Post) { $pipelines+='post' }
    $expected=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($pipeline in $pipelines) {
        foreach ($stage in 'vert','frag') { [void]$expected.Add("$assets$pipeline.$stage.spv") }
    }
    foreach ($entry in $Archive.Entries) {
        $name=$entry.FullName
        if ($name -notmatch '\.(vert|frag|glsl|spv)$') { continue }
        if (!$expected.Remove($name)) { throw "Duplicate, stale or unexpected Android shader: $name" }
        if ($entry.Length -lt 24 -or $entry.Length -gt 1MB -or $entry.Length % 4) { throw "Invalid SPIR-V length: $name" }
        $bytes=[byte[]]::new($entry.Length)
        $stream=$entry.Open()
        try { $stream.ReadExactly($bytes) } finally { $stream.Dispose() }
        if ([BitConverter]::ToUInt32($bytes,0) -ne 0x07230203 -or [BitConverter]::ToUInt32($bytes,4) -ne 0x00010000) {
            throw "Expected Vulkan 1.0 SPIR-V: $name"
        }
        # Verify the execution model on OpEntryPoint so swapped stages fail too.
        $model=$name.EndsWith('.vert.spv') ? 0 : 4
        $found=$false
        for ($offset=20; $offset -lt $bytes.Length; $offset+=$size) {
            $size=4*[BitConverter]::ToUInt16($bytes,$offset+2)
            if (!$size -or $offset+$size -gt $bytes.Length) { throw "Corrupt SPIR-V instruction: $name" }
            if ([BitConverter]::ToUInt16($bytes,$offset) -eq 15) {
                if ($size -lt 16 -or [BitConverter]::ToUInt32($bytes,$offset+4) -ne $model) { throw "Wrong SPIR-V stage: $name" }
                $found=$true
            }
        }
        if (!$found) { throw "Missing SPIR-V entry point: $name" }
    }
    if ($expected.Count) { throw "Missing Android shaders: $($expected -join ', ')" }
}
