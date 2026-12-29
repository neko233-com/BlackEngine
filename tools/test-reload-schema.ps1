#requires -Version 7.5
# Test entry guards without compiling or loading a candidate.
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$base=[IO.Directory]::CreateTempSubdirectory('be-shape-')
$bad=0
function Refuse([scriptblock]$Run,[string]$Why) {
    try { $null=& $Run } catch {
        if ($_.Exception.Message -notmatch $Why) { throw }
        $script:bad++
        return
    }
    throw "Expected refusal: $Why"
}
function Scan { & "$PSScriptRoot/reload-schema.ps1" -Source $src }
function Write-Source([string]$Text) { [IO.File]::WriteAllText($file,$Text) }
try {
    foreach ($id in 'demo2d','demo3d') {
        $project=Join-Path $base.FullName "星海 $id"
        $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project
        $src="$project/src"
        $file="$src/gameplay.wang"
        $text=[IO.File]::ReadAllText($file)
        $initial=Scan
        $quick=& "$PSScriptRoot/reload-schema.ps1" -Source $src -DigestOnly
        if ($quick.Digest -cne $initial.Digest -or $quick.Files -ne $initial.Files) { throw 'Inconsistent fast path' }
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
        "$id files=$($initial.Files) schema=$($initial.Schema)"
    }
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
    if ((With-Package).Digest -cne (Scan).Digest -or (With-Package).Schema -cne (Scan).Schema) {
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
    Refuse { & "$PSScriptRoot/reload-schema.ps1" -Source $src -PackageRoot $base.FullName } 'does not belong'
    if ((With-Package).Digest -cne $known.Digest -or (With-Package).Schema -cne $known.Schema) { throw 'Recovery failed' }
    "PASS reload schema: $bad refusals"
} finally {
    $base.Delete($true)
}
