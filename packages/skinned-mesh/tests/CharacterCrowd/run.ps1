#requires -Version 7.7
param(
    [ValidateSet('play','bench','build','check','proof','proof-readback','time','stages','readback','lod','atlas','unit','prepare')]
    [string]$Mode = 'play',
    [string]$Art = (Join-Path $HOME 'Downloads/少女前线 AK-74M'),
    [string]$Language = [Globalization.CultureInfo]::CurrentUICulture.Name,
    [ValidateRange(1,86400)][int]$Seconds = 600,
    [switch]$Staged
)
$ErrorActionPreference = 'Stop'
$package = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$engine = (Resolve-Path (Join-Path $package '../..')).Path
$workspace = Split-Path -Parent $engine
$adapter = Join-Path $workspace 'BlackEngine-template-AnimGirl'
$output = Join-Path $PSScriptRoot 'build'
$entryDir = [IO.Path]::GetRelativePath($package,$PSScriptRoot)
if (!(Test-Path -LiteralPath (Join-Path $adapter 'src/Model.wang') -PathType Leaf)) {
    throw "CharacterCrowd requires the sibling art adapter at $adapter"
}
. (Join-Path $engine 'scripts/guard.ps1')
$wang = Get-Wang
if (!$Language) { $Language='en' }

function Copy-CrowdInput([string]$Relative) {
    $source = Join-Path (Join-Path $adapter 'build') $Relative
    $target = Join-Path $output $Relative
    $sha = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
    if ((Test-Path -LiteralPath $target -PathType Leaf) -and
        (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ceq $sha) { return }
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
    Copy-Item -LiteralPath $source -Destination $target
    if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -cne $sha) {
        throw "CharacterCrowd stage changed during copy: $Relative"
    }
}

function Initialize-CrowdArt {
    if (!$Staged) {
        # Only the headless bake. The template never launches this scene.
        pwsh -NoProfile -File (Join-Path $adapter 'run.ps1') -Mode bake -Art $Art
        if ($LASTEXITCODE -ne 0) { throw 'CharacterCrowd art preparation failed' }
    }
    $base = Join-Path $adapter 'build'
    $model = 'art/FBX/ofFISHul.fbx'
    $maps = 'art/FBX/ofFISHul.fbm'
    $stamp = (Get-Content -Raw -LiteralPath (Join-Path $base 'visibility.sha256')).Trim()
    $source = (Get-FileHash -LiteralPath (Join-Path $base $model)).Hash
    $trace = (Get-FileHash -LiteralPath (Join-Path $base 'visibility.bin')).Hash
    if ($stamp -cnotmatch '^[0-9A-F]{192}$' -or !$stamp.StartsWith($source) -or !$stamp.EndsWith($trace)) {
        throw 'Staged visibility data does not match the FBX. Run prepare without -Staged.'
    }
    Copy-CrowdInput $model
    Copy-CrowdInput 'visibility.bin'
    $textures = @(Get-ChildItem -LiteralPath (Join-Path $base $maps) -File -Filter '*.png')
    if (!$textures.Count) { throw 'Missing AK-74M texture maps' }
    foreach ($item in $textures) { Copy-CrowdInput (Join-Path $maps $item.Name) }
    $localMaps = Join-Path $output $maps
    foreach ($prior in Get-ChildItem -LiteralPath $localMaps -File -Filter '*.png') {
        if (!(Test-Path -LiteralPath (Join-Path (Join-Path $base $maps) $prior.Name))) {
            throw "Unmatched staged texture: $($prior.Name)"
        }
    }
    if ((Get-FileHash -LiteralPath (Join-Path $output $model)).Hash -cne $source -or
        (Get-FileHash -LiteralPath (Join-Path $output 'visibility.bin')).Hash -cne $trace) {
        throw 'CharacterCrowd source changed while staging'
    }
}

function Build-CrowdEntry([string]$Name) {
    $options = @{
        Wang=$wang; Entry=(Join-Path $entryDir "$Name.wang"); Root=$workspace
        OutDir=(Join-Path $output $Name); CacheRoot=(Join-Path $output '.be-build-cache')
        ExtraArgs=@('--backend','native','--no-plugins')
        LockedGui=($Name -in 'Formation','CrowdBench')
        RequireOwnership=$true; TimeoutSeconds=240; SlotWaitSeconds=25
    }
    $bin=Invoke-BeBuildBin @options
    Write-Host "entry=$Name cached=$($bin.Cached) build_ms=$($bin.ElapsedMs) bypass=$($bin.CacheBypass)"
    return $bin.Exe.FullName
}

function Invoke-CrowdEntry([string]$Name,[string[]]$Arguments) {
    $exe=Build-CrowdEntry $Name
    Push-Location $PSScriptRoot
    try {
        Invoke-BeProcess $exe $Arguments $Seconds -SlotWaitSeconds 25
    } finally { Pop-Location }
}

if ($Mode -notin 'build','unit','readback','proof-readback') { Initialize-CrowdArt }
if ($Mode -eq 'prepare') { return }
Push-Location $package
try {
    if ($Mode -in 'unit','check') {
        foreach ($file in 'Crowd.test.wang','CrowdSurface.test.wang') {
            $test=Join-Path $entryDir $file
            Invoke-BeProcess $wang @('check',$test,'--ownership') 90 -SlotWaitSeconds 25
            Invoke-BeProcess $wang @('test',$test,'--strict') 90 -SlotWaitSeconds 25
            Invoke-BeProcess $wang @('test',$test,'--strict','--native') 90 -SlotWaitSeconds 25
        }
    }
    if ($Mode -in 'lod','check') { Invoke-CrowdEntry 'DistanceProbe' @() }
    if ($Mode -in 'atlas','check') { Invoke-CrowdEntry 'AtlasProbe' @() }
    if ($Mode -in 'build','check') {
        foreach ($name in 'Formation','CrowdBench','CrowdReadback') { [void](Build-CrowdEntry $name) }
        return
    }
    if ($Mode -eq 'readback') { Invoke-CrowdEntry 'CrowdReadback' @() }
    if ($Mode -eq 'proof-readback') { Invoke-CrowdEntry 'CrowdReadback' @('proof') }
    if ($Mode -eq 'play') { Invoke-CrowdEntry 'Formation' @('formation',$Language) }
    if ($Mode -eq 'proof') { Invoke-CrowdEntry 'Formation' @('formation-proof',$Language) }
    if ($Mode -eq 'bench') { Invoke-CrowdEntry 'CrowdBench' @('crowd',$Language) }
    if ($Mode -in 'time','stages') { Invoke-CrowdEntry 'CrowdBench' @("crowd-$Mode",$Language) }
} finally { Pop-Location }
