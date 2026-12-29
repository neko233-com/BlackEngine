# Closed inventory shared with the desktop packager. Never resolve paths from project metadata.
function Get-BeRenderPreset([ValidateSet('2d','3d','hd2d')][string]$Name) {
    $world = $Name -ne '2d'
    $sprites = $Name -ne '3d'
    $modules = @('core/Deflate','core/Png','core/Image')
    if ($world) {
        $modules += 'render/PerformanceProfile','render/DynamicGi','render/VirtualShadowMap',
            'graphics/VirtualGeometry','render/RayTracingAccel'
    }
    if ($sprites) { $modules += 'render/SpriteLighting' }
    [pscustomobject]@{
        id=$Name.ToLowerInvariant()
        source=if ($world) { 'demo3d' } else { 'demo2d' }
        spatial=$world
        sprites=$sprites
        dynamicGi=$world
        virtualGeometry=$world
        virtualShadows=$world
        modules=$modules
    }
}

function Install-BeRenderPreset($Preset,[string]$Stage,[bool]$Gameplay,[string]$DemoRoot=(Split-Path $PSScriptRoot)) {
    $root = Split-Path $PSScriptRoot
    $src = "$Stage/src"
    foreach ($module in $Preset.modules) {
        $target = "$src/be/$module.wang"
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        [IO.File]::Copy("$root/src/$module.wang",$target)
    }
    $imports = $fields = $init = $startup = ''
    if ($Preset.spatial) {
        # All three starter scenes begin with a horizontal floor or deck.
        # Derive its conservative Q16 footprint from the staged scene.
        $floor = (Get-Content -LiteralPath "$Stage/assets/main.scene" -Raw | ConvertFrom-Json -AsHashtable).nodes[0]
        if ($floor.mesh -notin 'plane','cube' -or $floor['yaw'] -or $floor['actor']) {
            throw 'Review the starter ground surface for the new scene'
        }
        $worldSource = [IO.File]::ReadAllText("$PSScriptRoot/WorldRender.wang.in")
        foreach ($axis in 0,2) {
            $center = [double]$floor.position[$axis]
            $radius = [double]$floor.scale[$axis] * 0.5
            $lo = [long][Math]::Floor(($center - $radius) * 65536)
            $hi = [long][Math]::Ceiling(($center + $radius) * 65536)
            if ($lo -ge $hi) { throw 'Invalid starter ground bounds' }
            $worldSource = $worldSource.Replace("__LO${axis}__", [string]$lo).Replace("__HI${axis}__", [string]$hi)
        }
        [IO.File]::WriteAllText("$src/WorldRender.wang",$worldSource)
        $imports += 'import "WorldRender.wang" as spatial;' + "`n"
        $fields += "`n    worldRender: spatial.World;"
        $init += 'worldRender: spatial.Open(), '
        $startup += "`n    const worldRender = spatial.Open();"
    }
    if ($Preset.sprites) {
        [IO.File]::Copy("$PSScriptRoot/SpriteRender.wang.in","$src/SpriteRender.wang")
        $imports += 'import "SpriteRender.wang" as spriteRender;' + "`n"
        $imports += 'import "be/render/SpriteLighting.wang" as spriteLights;' + "`n"
        $fields += "`n    spriteScene: spriteLights.SlScene;"
        $init += 'spriteScene: spriteRender.Open(), '
        $startup += "`n    const spriteScene = spriteRender.Open();"
        if ($Preset.spatial) {
            foreach ($file in 'sprites.png','sprites-night.png') {
                [IO.File]::Copy("$DemoRoot/assets/$file","$Stage/assets/$file")
            }
        }
    }
    if ($Gameplay) {
        $entry = "$src/gameplay.wang"
        $code = [IO.File]::ReadAllText($entry)
        if (!$code.Contains('pub class Session {') -or !$code.Contains('return new Session { ')) {
            throw 'Review render bindings for the new gameplay adapter'
        }
        $code = $code.Replace('pub class Session {',"pub class Session {$fields").Replace('return new Session { ',"return new Session { $init")
        if ($Preset.spatial) {
            if (!$code.Contains('const s = session.state;')) { throw 'Missing spatial camera binding' }
            $code = $code.Replace('const s = session.state;', "const s = session.state;`n    session.worldRender.Track(s.px, s.pz);")
        }
    } else {
        $entry = "$src/main.wang"
        $code = [IO.File]::ReadAllText($entry)
        if (!$code.Contains('fn main() {')) { throw 'Missing replay startup' }
        $code = $code.Replace('fn main() {',"fn main() {$startup")
    }
    [IO.File]::WriteAllText($entry, $imports + $code)
}
