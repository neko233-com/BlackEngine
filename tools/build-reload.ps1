#requires -Version 7.5
# Build one trusted gameplay generation. No game binary comes from the asset feed.
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$NativeDir,
    [Parameter(Mandatory)][ValidateRange(1,2147483647)][int]$Generation,
    [string]$ExpectedDigest
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows) { throw 'Native gameplay reload currently requires Windows x64' }
. "$PSScriptRoot/wang.ps1"
$root=Split-Path -Parent $PSScriptRoot
$native=Get-Item -Force -LiteralPath $NativeDir
$NativeDir=$native.FullName
$relative=[IO.Path]::GetRelativePath($root,$NativeDir).Replace('\','/')
if ($relative -cnotmatch '\Abuild/(graph-preview|preview)/[a-f0-9]{32}/native\z') { throw 'Expected private native preview directory' }
$dir=$root
foreach ($segment in $relative.Split('/')) {
    $dir=Join-Path $dir $segment
    if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked preview directory' }
}
function Read-Private([string]$Name,[int]$Limit) {
    $f=Get-Item -Force -LiteralPath "$NativeDir/$Name"
    if ($f.PSIsContainer -or $f.LinkType -or $f.Length -gt $Limit) { throw "Invalid preview file: $Name" }
    [IO.File]::ReadAllText($f.FullName)
}
$session=Read-Private 'source.json' 2048 | ConvertFrom-Json -AsHashtable
$Project=(Get-Item -LiteralPath $Project).FullName
function Check-Project {
    $pad=& "$PSScriptRoot/gamepad-map.ps1" -Project $Project
    if ($session['gamepad'] -cne ((& "$PSScriptRoot/gamepad-map.ps1" -Map $pad) -join ',')) {
        throw 'Gamepad bindings changed; restart preview'
    }
    $identity=& "$PSScriptRoot/player-identity.ps1" -Project $Project -RequireGraph
    $meta=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable
    if ($identity.applicationId -cne $session.applicationId -or $meta['gameplay'] -cnotin @('src/gameplay.wang','src/GamePlay.wang') -or
        $meta.template -cnotin 'demo2d','demo3d' -or $session.sprites -isnot [bool] -or
        ($meta.template -ceq 'demo2d') -ne $session.sprites -or $session.speed -notin 1..4) {
        throw 'Preview project or presentation changed; start a new session'
    }
    $bindings=& "$PSScriptRoot/keyboard-map.ps1" -Project $Project -Sprites:$session.sprites
    if ($session['keyboard'] -cne ($bindings -join ',')) {
        throw 'Keyboard bindings changed; restart preview'
    }
}
Check-Project
$layout=& "$PSScriptRoot/reload-schema.ps1" -Source "$Project/src" -PackageRoot $Project
if ($layout.Schema -cne $session.schema) { throw 'State schema changed; restart preview' }
if ($ExpectedDigest -and $ExpectedDigest -cne $layout.Digest) { throw 'Gameplay changed before compilation' }
$ready="$NativeDir/code.ready"
$target="$NativeDir/game-$Generation.dll"
function Check-Generation {
    if ([IO.Path]::Exists($target)) { throw 'Generation already exists' }
    if ([IO.Path]::Exists($ready)) {
        $old=Read-Private 'code.ready' 96
        if ($old -cnotmatch '\ABEC1:([1-9][0-9]{0,9}):[0-9a-f]{64}\z' -or [long]$Matches[1] -ge $Generation) {
            throw 'Invalid or stale code generation'
        }
    }
}
Check-Generation
. "$PSScriptRoot/windows/msvc.ps1"
$wang=Get-Wang -CppEmitter
$temp=[IO.Directory]::CreateTempSubdirectory('be-code-')
$stage=$temp.FullName
$timer=[Diagnostics.Stopwatch]::StartNew()
try {
    [void][IO.Directory]::CreateDirectory("$stage/src")
    # The plugin has no host renderer or project hooks. The adapter imports
    # gameplay first in both this unit and the initial preview executable.
    $entry="$stage/src/WindowsPlayer.wang"
    [IO.File]::WriteAllText($entry,'@version("1")'+[char]10+'fn main() {}'+[char]10)
    & "$PSScriptRoot/stage-game.ps1" -Stage $stage -Entry $entry -Speed $session.speed -Project $Project -GameplayOnly
    $copy=& "$PSScriptRoot/reload-schema.ps1" -Source "$stage/src/project" -PackageRoot $stage
    if ($copy.Digest -cne $layout.Digest -or $copy.Schema -cne $layout.Schema) { throw 'Gameplay changed during staging' }
    try { Invoke-BeProcess $wang @('build',$entry,'--no-plugins','--emit-cpp','--mode','app','-o',$stage) 600 }
    catch { throw "Gameplay Wang compilation failed: $_" }
    $units=@(Get-ChildItem -LiteralPath $stage -File -Filter '*.cpp')
    if ($units.Count -ne 1) { throw 'Expected one gameplay translation unit' }
    $unit=$units[0].FullName
    $editorPlay=$session['editorPlay'] -is [bool] -and $session['editorPlay']
    if ($editorPlay) {
        $saveSchema=& "$PSScriptRoot/windows/profile-schema.ps1" -Source "$stage/src/project"
        Add-Content -LiteralPath $unit -Encoding ascii -Value ('#define BE_PROFILE_SCHEMA "'+$saveSchema+'"')
    }
    & "$PSScriptRoot/emit-game.ps1" -Unit $unit -HotSchema $copy.Schema
    Add-Content -LiteralPath $unit -Encoding utf8NoBOM -Value @'
extern "C" int32_t BEGameInit(void) {
    try {
        w_register_interfaces();
        w_register_readonly_fields();
        w_init_globals();
        return 1;
    } catch (...) { return 0; }
}
'@
    $exports='BEGameInit','BEGameCreate','BEGameDestroy','BEGameFrame','BEGameSpeed','BEGameSnapshot','BEGameRestore'
    if ($session.sprites) { $exports+='BEGameSprites' }
    if ($editorPlay) { $exports+='BEGameProfileSnapshot' }
    $argsCl=@(
        '/nologo','/std:c++17','/O2','/LD','/MT','/EHsc','/utf-8','/guard:cf','/DNDEBUG','/DWANG_MODE_APP'
        "/I$vc/include","/I$include/ucrt","/I$include/shared","/I$include/um"
        "/Fo$stage/game.obj","/Fe$stage/game.dll",$unit
        '/link','/MACHINE:X64','/OPT:REF','/OPT:ICF','/DYNAMICBASE','/NXCOMPAT','/HIGHENTROPYVA','/GUARD:CF'
        "/LIBPATH:$vc/lib/x64","/LIBPATH:$lib/ucrt/x64","/LIBPATH:$lib/um/x64","/IMPLIB:$stage/game.lib"
        foreach ($symbol in $exports) { "/EXPORT:$symbol" }
    )
    & "$vc/bin/Hostx64/x64/cl.exe" @argsCl
    if ($LASTEXITCODE) { throw 'Native gameplay compilation failed' }
    $dll=Get-Item -LiteralPath "$stage/game.dll"
    if ($dll.Length -gt 67108864) { throw 'Oversize game module' }
    $sha=(Get-FileHash -LiteralPath $dll.FullName).Hash.ToLowerInvariant()
    Check-Project
    $lock=[IO.File]::Open("$NativeDir/compile.lock",'OpenOrCreate','Write','None')
    $tmp="$NativeDir/$([IO.Path]::GetRandomFileName())"
    try {
        Check-Generation
        $now=& "$PSScriptRoot/reload-schema.ps1" -Source "$Project/src" -PackageRoot $Project -DigestOnly
        if ($now.Digest -cne $layout.Digest) { throw 'Gameplay changed during compilation' }
        [IO.File]::Copy($dll.FullName,$target,$false)
        [IO.File]::WriteAllText($tmp,('BEC1:'+$Generation+':'+$sha))
        [IO.File]::Move($tmp,$ready,$true)
    } finally {
        $lock.Dispose()
        [IO.File]::Delete($tmp)
    }
    "code-ready=$Generation elapsedMs=$($timer.ElapsedMilliseconds) digest=$($layout.Digest)"
} finally {
    $temp.Delete($true)
}
