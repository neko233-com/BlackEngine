#requires -Version 7.7
# Test entry guards without compiling or loading a candidate.
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
$lease=New-BeRunCache
$base=$lease.FullName
$bad=0
function Refuse([scriptblock]$Run,[string]$Why) {
    try { $null=& $Run } catch {
        if ($_.Exception.Message -notmatch $Why) { throw }
        $script:bad++
        return
    }
    throw "Expected refusal: $Why"
}
function Scan { & "$PSScriptRoot/reload-schema.ps1" -Source $src -PackageRoot $project }
function Write-Source([string]$Text) { [IO.File]::WriteAllText($file,$Text) }
function Assert-SpatialBoundary([string]$FullProject) {
    # The current 3D preset keeps renderer Maps in Session. Both the source
    # and the actual player stage must reject them at the BES1 boundary.
    $lookup="$FullProject/src/be/graphics/VirtualGeometry.wang"
    if ([IO.File]::ReadAllText($lookup) -cnotmatch '\bindex\s*:\s*Map\s*<') {
        throw 'Review the 3D render state before changing the BES1 expectation'
    }
    $stage="$base/stage-spatial"
    [void][IO.Directory]::CreateDirectory("$stage/src")
    & "$PSScriptRoot/stage-game.ps1" -Project $FullProject -Stage $stage -ModuleSourcesOnly
    $sourceArgs=@{Source="$FullProject/src";PackageRoot=$FullProject}
    $stageArgs=@{Source="$stage/src/project";PackageRoot=$stage}
    $initial=& "$PSScriptRoot/reload-schema.ps1" @sourceArgs -DigestOnly
    $staged=& "$PSScriptRoot/reload-schema.ps1" @stageArgs -DigestOnly
    if ($staged.Digest -cne $initial.Digest -or $staged.Files -ne $initial.Files) {throw '3D preset staging drift'}
    $errorPattern='^Unsupported reload class: be/graphics/VirtualGeometry\.wang$'
    Refuse { & "$PSScriptRoot/reload-schema.ps1" @sourceArgs } $errorPattern
    Refuse { & "$PSScriptRoot/reload-schema.ps1" @stageArgs } $errorPattern
    "demo3d spatial files=$($initial.Files) BES1 rejected renderer Maps in source and player stage"
}
try {
    foreach ($id in 'demo2d','demo3d') {
        $project=Join-Path $base "星海 $id"
        $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project
        $label=$id
        if ($id -eq 'demo3d') {
            Assert-SpatialBoundary $project
            # Exercise every positive layout check in a separate project
            # using the real Demo3D simulation with a data-only session.
            $full=$project
            $label='demo3d data'
            $project=Join-Path $base "星海 $label"
            [void][IO.Directory]::CreateDirectory("$project/src")
            foreach ($leaf in 'project.toml','blackengine.project.json','wang.toml',
                'src/main.wang','src/Logger.wang','src/ImageIo.wang','src/Png.wang',
                'src/Demo3d.wang','src/Anime3d.wang','src/Frame.wang','src/Bits.wang','src/Wmath.wang') {
                [IO.File]::Copy("$full/$leaf","$project/$leaf")
            }
            [IO.File]::WriteAllText("$project/src/gameplay.wang",@'
import "Demo3d.wang" as game;
@Version("1")
pub class Session { state: game.State; speed: int64; poses: List<float64>; }
pub fn start(speed: int64) -> Session {
    const poses: List<float64> = List.New();
    while (poses.Len() < 68) { poses.Push(0.0); }
    return new Session { state: game.InitialState(), speed: speed, poses: poses };
}
'@)
        }
        $src="$project/src"
        $file="$src/gameplay.wang"
        $text=[IO.File]::ReadAllText($file)
        $initial=Scan
        $quick=& "$PSScriptRoot/reload-schema.ps1" -Source $src -PackageRoot $project -DigestOnly
        if ($quick.Digest -cne $initial.Digest -or $quick.Files -ne $initial.Files) { throw 'Inconsistent fast path' }
        $stage="$base/stage-$id"
        [void][IO.Directory]::CreateDirectory("$stage/src")
        & "$PSScriptRoot/stage-game.ps1" -Project $project -Stage $stage -ModuleSourcesOnly
        $staged=& "$PSScriptRoot/reload-schema.ps1" -Source "$stage/src/project" -PackageRoot $stage
        if ($staged.Schema -cne $initial.Schema -or $staged.Digest -cne $initial.Digest) { throw 'Staged layout/digest mismatch' }
        $addition=@'
// var ignored = "unsafe"; class Ignored {}
const TUNE: int64 = 7;
fn probe() {
var local = "class var ptr"; /* import xyz; */
}
'@
        Write-Source ($text+[char]10+$addition)
        $tuned=Scan
        if ($tuned.Schema -cne $initial.Schema -or $tuned.Digest -ceq $initial.Digest) { throw 'Implementation fingerprint' }
        Write-Source ($text.Replace('speed: int64;', 'speed: int32;'))
        if ((Scan).Schema -ceq $initial.Schema) { throw 'Changed layout accepted' }
        Write-Source ('import fs;'+[char]10+$text)
        if ((Scan).Schema -ceq $initial.Schema) { throw 'Import not tracked' }
        foreach ($unsafe in '   var hidden = 1;', 'const a=0; pub var b=1;', 'fn f(p:ptr) {}', 'async fn f() {}', 'fn f(){ task.spawn(f); }', 'class A { x: Thread; }', 'fn broken() {') {
            Write-Source ($text+[char]10+$unsafe)
            Refuse { Scan } 'mutable reload global|unsupported reload construct|unbalanced reload source'
        }
        foreach ($outside in 'import "../other.wang";','import other;') {
            Write-Source ($outside+[char]10+$text)
            Refuse { Scan } 'outside project|unsupported package'
        }
        Write-Source ('import fw;'+[char]10+$text)
        Refuse { Scan } 'Unsupported package for live code: fw.*installed project copy'
        Write-Source ('a'*2097153)
        Refuse { Scan } 'Oversize'
        Write-Source $text
        if ($IsWindows) {
            $link=Join-Path $src 'alias.wang'
            $null=New-Item -ItemType HardLink -Path $link -Target $file
            Refuse { Scan } 'Linked source'
            [IO.File]::Delete($link)
        }
        Refuse { & "$PSScriptRoot/live-graph.ps1" -Project $project -WatchCode } 'requires -Launch'
        Refuse { & "$PSScriptRoot/live-graph.ps1" -Project $project -WatchCode -Launch -Player x } 'never a supplied'
        Refuse { & "$PSScriptRoot/player.ps1" windows -Project $project -WatchCode } 'requires a local'
        Refuse { & "$PSScriptRoot/player.ps1" android -Project $project -WatchCode -PreviewOnly } 'requires a local'
        Refuse { & "$PSScriptRoot/player.ps1" windows -Project $project -WatchCode -PreviewOnly -Bundle } 'requires a local'
        Refuse { & "$PSScriptRoot/emit-game.ps1" -Unit $file -HotSchema ('A'*64) } 'Invalid gameplay reload schema'
        if ($IsWindows) {
            Refuse { & "$PSScriptRoot/build-reload.ps1" -Project $project -NativeDir $src -Generation 1 } 'private native preview'
        }
        if ((Scan).Digest -cne $initial.Digest) { throw 'Guard wrote to sources' }
        "$label files=$($initial.Files) schema=$($initial.Schema)"
    }
    # A method may contain nested blocks, constructors and literal delimiters.
    # Ensure a later member cannot disappear from the field fingerprint.
    $project="$base/Methods"
    $src="$project/src"
    $file="$src/gameplay.wang"
    [void][IO.Directory]::CreateDirectory($src)
    $plain='pub class Session { speed: int64; points: List<int64>; }'
    Write-Source $plain
    $data=Scan
    $body=@'
    pub fn Apply(
        n: int64, values: List<int64>
    ) -> int64 {
        const a = "escaped quote \" } ([ class Drop { ";
        const b = r#"literal } class Fake { fn Break() { unsafe "#;
        /* } class Ignored { import x; */
        const other = new Session { speed: n, points: values };
        var i: int64 = 0;
        while (i < n) {
            if (n > 0) { self.points.Push(values.Get(i as int32)); }
            i += 1;
        }
        return 8;
    }
    fn Clear() { self.points.Clear(); }
'@
    $methods=$plain.Replace('points:', $body+[char]10+'points:')
    Write-Source $methods
    $current=Scan
    if ($current.Schema -cne $data.Schema -or $current.Digest -ceq $data.Digest) { throw 'Instance methods changed stored layout' }
    Write-Source ($methods.Replace('return 8','return 9'))
    $revised=Scan
    if ($revised.Schema -cne $current.Schema -or $revised.Digest -ceq $current.Digest) { throw 'Method edit was not isolated' }
    foreach ($field in 'points: List<int32>;','score: int64; points: List<int64>;','other: List<int64>;','') {
        Write-Source ($methods.Replace('points: List<int64>;',$field))
        if ((Scan).Schema -ceq $current.Schema) { throw "Trailing field change was lost: $field" }
    }
    Write-Source 'pub class Session { points: List<int64>; speed: int64; }'
    if ((Scan).Schema -ceq $current.Schema) { throw 'Field order was lost' }
    foreach ($member in 'fn Empty();','fn Bad(n:) {}','fn Broken() { ([)] }','fn Bad() { class Nested {} }',
        'fn Open() {','fn X() {} static x: int64;', 'var x: int64;', 'thing: int64 = 3;', 'ptrs: List<ptr>;',
        'thing: Map<string,int64>;', 'opaque: bytes;', 'thing: fw.Handle;', 'fn Later() { task.spawn(f); }') {
        Write-Source ($methods.Replace('points: List<int64>;',$member))
        Refuse { Scan } 'Unsupported reload class|Unsupported reload construct|Unbalanced reload source'
    }
    Write-Source ($methods.Replace('return 8;',('{'*130)+('}'*130)))
    Refuse { Scan } 'Excessive reload nesting'
    Write-Source ($methods.Replace('return 8;','f();'*65537))
    Refuse { Scan } 'Excessive reload tokens'
    Write-Source $methods
    if ((Scan).Schema -cne $current.Schema) { throw 'Instance method recovery failed' }
    # Validate both halves of the boundary independently of the framework
    # checkout. In particular, an inert vendor folder cannot opt a game in.
    $project="$base/带副本"
    $src="$project/src"
    $file="$src/gameplay.wang"
    $fw="$project/vendor/Framework233-BlackEngine"
    $dep="$fw/src/input.wang"
    $toml="$project/wang.toml"
    [void][IO.Directory]::CreateDirectory($src)
    [void][IO.Directory]::CreateDirectory("$fw/src")
    function With-Package([switch]$Quick) {
        & "$PSScriptRoot/reload-schema.ps1" -Source $src -PackageRoot $project -DigestOnly:$Quick
    }
    $pkg=@('[package]','name = "Framework233-BlackEngine"','version = "0.1.0"','entry = "src/Lib.wang"')
    $declaration=@('[package]','name = "game"','version = "0.1.0"','entry = "src/gameplay.wang"','[dependencies]')
    $ref='fw = { path = "vendor/Framework233-BlackEngine" }'
    $declaration | Set-Content $toml
    $pkg | Set-Content "$fw/wang.toml"
    'import "input.wang" as controls;' | Set-Content "$fw/src/Lib.wang"
    $body='pub class Input { held: int64; } pub fn threshold() -> int64 { return 9; }'
    $body | Set-Content $dep
    Write-Source 'pub class Session { speed: int64; }'
    $standalone=& "$PSScriptRoot/reload-schema.ps1" -Source $src
    if ((With-Package).Digest -cne $standalone.Digest -or (With-Package).Schema -cne $standalone.Schema) {
        throw 'Unrequested dependency changed the project'
    }
    Write-Source 'import fw;'
    Refuse { With-Package } 'Unsupported package'
    $declaration+$ref | Set-Content $toml
    $known=With-Package
    if ($known.Files -ne 3 -or (With-Package -Quick).Digest -cne $known.Digest) { throw 'Framework missing from scan' }
    $body.Replace('return 9','return 16') | Set-Content $dep
    if ((With-Package).Schema -cne $known.Schema -or (With-Package -Quick).Digest -ceq $known.Digest) {
        throw 'Transitive implementation not tracked'
    }
    $body.Replace('int64','int32') | Set-Content $dep
    if ((With-Package).Schema -ceq $known.Schema) { throw 'Transitive layout not tracked' }
    $body | Set-Content $dep
    $pkg.Replace('0.1.0','0.1.1') | Set-Content "$fw/wang.toml"
    if ((With-Package).Schema -ceq $known.Schema -or (With-Package -Quick).Digest -ceq $known.Digest) {
        throw 'Version change not tracked'
    }
    $pkg | Set-Content "$fw/wang.toml"
    foreach ($badImport in 'import fw;', 'import "gameplay.wang";', 'import "../../../src/gameplay.wang";', 'import other;') {
        $badImport | Set-Content $dep
        Refuse { With-Package } 'Unsupported package|outside framework sources'
    }
    'var shared = 1;' | Set-Content $dep
    Refuse { With-Package } 'Mutable reload global'
    'fn invalid(x: ptr) {}' | Set-Content $dep
    Refuse { With-Package } 'Unsupported reload construct'
    $body | Set-Content $dep
    Write-Source 'import "../vendor/Framework233-BlackEngine/src/Lib.wang";'
    Refuse { With-Package } 'outside project sources'
    Write-Source 'import fw;'
    $declaration+$ref.Replace('vendor/','../') | Set-Content $toml
    Refuse { With-Package -Quick } 'explicit fw dependency'
    $declaration+$ref | Set-Content $toml
    Refuse { & "$PSScriptRoot/reload-schema.ps1" -Source $src -PackageRoot $base } 'does not belong'
    if ((With-Package).Digest -cne $known.Digest -or (With-Package).Schema -cne $known.Schema) { throw 'Recovery failed' }
    "PASS reload schema: $bad refusals"
} finally {
    Close-BeRunCache $lease
}
