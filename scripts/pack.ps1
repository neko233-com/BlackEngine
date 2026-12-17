# BlackEngine pack: native binaries + manifest -> versioned zip. No CI.
# Each entry carries its own script:
#   blackengine.exe         hub: platform matrix + deterministic 3D frame
#   BlackEngine-Editor.exe  integrated native desktop editor
#   pm/blackengine-PM.exe   independent production planner with offline HTML
#   blackengine-studio.exe  interactive Windows editor (VM, Win32 FFI)
#   blackengine-mario.exe   3D platformer sample
param(
    [string]$Version = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $Version) {
    $toml = Get-Content -LiteralPath (Join-Path $root "wang.toml") -Raw
    $m = [regex]::Match($toml, 'version\s*=\s*"([^"]+)"')
    if (-not $m.Success) { throw "version not found in wang.toml" }
    $Version = $m.Groups[1].Value
}

. (Join-Path $root 'tools/wang.ps1')
$wang = Get-Wang
if ($Version -notmatch '\A[0-9]+(\.[0-9]+){2}(-[a-zA-Z0-9.-]+)?\z') { throw "Invalid version: $Version" }

$dist = Join-Path $root "dist"
$pkgName = "blackengine-$Version-windows-x64"
$entries = @(
    @{ Src = "src\main.wang";              Out = "build\pack-main";   Exe = "blackengine.exe" },
    @{ Src = "src\editor\desktop.wang";    Out = "build\pack-studio"; Exe = "blackengine-studio.exe"; Backend = "vm" }
)
$mario = Join-Path $root "src\game\run_mario.wang"
if (Test-Path -LiteralPath $mario) {
    $entries += @{ Src = "src\game\run_mario.wang"; Out = "build\pack-mario"; Exe = "blackengine-mario.exe" }
}

$run = New-BeRunCache
Push-Location $root
try {
    "pack: $pkgName"
    # Each invocation packages only freshly produced files, never an older stage.
    if ((Get-Item -LiteralPath $dist -ErrorAction SilentlyContinue).LinkType) { throw "Unsafe dist directory" }
    $stage = Join-Path $run.FullName $pkgName
    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    if ((Get-Item -LiteralPath (Join-Path $root "build") -ErrorAction SilentlyContinue).LinkType) { throw "Unsafe build directory" }
    New-Item -ItemType Directory -Force -Path $stage | Out-Null

    foreach ($e in $entries) {
        $src = Join-Path $root $e.Src
        $out = Join-Path $run.FullName $e.Out
        # Only the interactive studio explicitly requests VM for its Win32 FFI.
        # A native build error must never cause another entry to change backend.
        $backend = $e.Backend ?? 'native'
        "  $($e.Src) backend=$backend"
        Invoke-BeProcess $wang @('build-bin', $src, '--backend', $backend, '--no-plugins', '-o', $out) 600 |
            ForEach-Object { "  $_" }
        $exe = Get-ChildItem -LiteralPath $out -Filter *.exe | Select-Object -First 1
        if (-not $exe) { throw "no exe produced for $($e.Src)" }
        Copy-Item -LiteralPath $exe.FullName -Destination (Join-Path $stage $e.Exe)
        "  built $($e.Exe)"
    }

    # Bundle the editor that actually opens and builds 2D/3D projects. Only
    # ship tracked engine inputs. Never harvest project folders or local builds.
    & "$root/editor/build.ps1" -Wang $wang
    Copy-Item -LiteralPath "$root/editor/dist/BlackEngine-Editor.exe" -Destination $stage
    # PM ships with the authoring tools. Keep project reports, local workspaces
    # and untracked skills out of the distribution.
    & "$root/pm/build.ps1"
    [void][IO.Directory]::CreateDirectory("$stage/pm")
    foreach($leaf in 'blackengine-PM.exe','pm.html'){
        $built=Get-Item -LiteralPath "$root/build/pm/$leaf"
        if($built.PSIsContainer -or $built.LinkType){throw "Unexpected PM output $leaf"}
        [IO.File]::Copy($built.FullName,"$stage/pm/$leaf")
    }
    $fonts=[IO.Directory]::CreateDirectory("$stage/fonts")
    foreach ($family in 'Sans','Serif') {
        foreach ($leaf in "Noto${family}SC-Regular.ttf","OFL-Noto${family}SC.txt") {
            Copy-Item -LiteralPath "$root/editor/dist/fonts/$leaf" -Destination $fonts.FullName
        }
    }
    $git=(Get-Command git.exe -All | Select-Object -Last 1).Source
    $inputs = & $git -c core.quotePath=false ls-files -- README.md wang.toml docs scripts tools assets packages src templates web minigame examples/preview editor/examples editor/docs pm/README.md pm/docs pm/skills
    if ($LASTEXITCODE -or !$inputs) { throw 'Cannot enumerate engine source inputs' }
    foreach ($rel in $inputs) {
        $src=Get-Item -LiteralPath "$root/$rel"
        if ($src.PSIsContainer -or $src.LinkType) { throw "Unexpected package input $rel" }
        $target=Join-Path $stage $rel
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        [IO.File]::Copy($src.FullName,$target)
    }
    Copy-Item -LiteralPath "$PSScriptRoot/studio.ps1" -Destination $stage

    $zip = Join-Path $dist "$pkgName.zip"
    $archive = Join-Path $run.FullName "$pkgName.zip"
    Compress-Archive -Path $stage -DestinationPath $archive
    # Validate build metadata directly without installing or launching the package.
    $hub=Invoke-BeProcess "$stage/blackengine.exe" @('--mode','version') 60
    if ("$hub".Trim() -cne "blackengine $Version") { throw "Version mismatch: expected $Version, got $hub" }

    Copy-Item -LiteralPath $archive -Destination $zip -Force
    # MSI consumes the expanded directory. Only publish this build's files,
    # keeping other distribution versions and user files out of the archive.
    Copy-Item -LiteralPath $stage -Destination $dist -Recurse -Force

    foreach ($f in Get-ChildItem -LiteralPath $stage -Filter *.exe) {
        $mb = [math]::Round($f.Length / 1MB, 2); if ($mb -lt 0.01) { $mb = 0.01 }
        "  $($f.Name)  $mb MB"
    }
    $zipMb = [math]::Round((Get-Item -LiteralPath $zip).Length / 1MB, 2)
    if ($zipMb -lt 0.01) { $zipMb = 0.01 }
    $sha = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
    "$sha  $pkgName.zip" | Set-Content -LiteralPath (Join-Path $dist "SHA256SUMS.txt") -Encoding ascii
    "  zip    $zipMb MB"
    "  path   $zip"
    "  sha    $sha"
}
finally {
    Pop-Location
    Close-BeRunCache $run
}
