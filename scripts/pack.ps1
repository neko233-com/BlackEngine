#requires -Version 7.7
# One fresh payload. Portable ZIP by default, per-user MSI only on request.
# Each entry carries its own script:
#   blackengine.exe         hub: platform matrix + deterministic 3D frame
#   BlackEngine-Editor.exe  integrated native desktop editor
#   pm/blackengine-PM.exe   independent production planner with offline HTML
#   blackengine-studio.exe  interactive Windows editor (VM, Win32 FFI)
#   blackengine-mario.exe   3D platformer sample
[CmdletBinding()]
param(
    [string]$Version = "",
    [switch]$Msi,
    [switch]$Plan
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $Version) {
    $toml = Get-Content -LiteralPath (Join-Path $root "wang.toml") -Raw
    $m = [regex]::Match($toml, 'version\s*=\s*"([^"]+)"')
    if (-not $m.Success) { throw "version not found in wang.toml" }
    $Version = $m.Groups[1].Value
}

. "$PSScriptRoot/windows-release.ps1"
$release=Get-BeWindowsReleasePlan -Version $Version -Msi:$Msi
if ($Plan) { $release | ConvertTo-Json -Depth 5 -Compress; return }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'Windows x64 release tooling requires a Windows x64 host.'
}
. "$root/tools/wang.ps1"
. "$root/tools/resolve-gui.ps1"
$selection=Get-BeWindowsPayload $release $root
$inputs=$selection.inputs
$entries=$selection.entries
$payload=$selection.files
if ($Msi) {
    $candidate = Find-BeWixCompiler $root
    if (!$candidate) { throw 'BlackEngine Tools MSI requires WiX 5 or 7.' }
    $wixVersion = "$(Invoke-BeProcess $candidate @('--version') 30)"
    if ($wixVersion -notmatch '^(5|7)\.') { throw "BlackEngine Tools MSI requires WiX 5 or 7, found $wixVersion." }
    $wix = $candidate
}
$wang = Get-Wang

$dist = Join-Path $root "dist"
$pkgName = $release.name
$run = New-BeRunCache
Push-Location $root
try {
    "pack: $($release.artifact)"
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
    foreach ($rel in $inputs) {
        $src=Get-Item -LiteralPath "$root/$rel" -Force
        if ($src.PSIsContainer -or $src.LinkType) { throw "Unexpected package input $rel" }
        $folder=$src.Directory
        while($folder.FullName -ne $root){
            if ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked input directory: $folder" }
            $folder=$folder.Parent
        }
        $target=Join-Path $stage $rel
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        [IO.File]::Copy($src.FullName,$target)
    }
    Copy-Item -LiteralPath "$PSScriptRoot/studio.ps1" -Destination $stage

    # Smoke only the freshly compiled version command. Neither format installs anything.
    $hub=Invoke-BeProcess "$stage/blackengine.exe" @('--mode','version') 60
    if ("$hub".Trim() -cne "blackengine $Version") { throw "Version mismatch: expected $Version, got $hub" }
    $target=Join-Path $root $release.artifact
    $leaf=Split-Path $target -Leaf
    $archive=Join-Path $run.FullName $leaf
    if ($Msi) {
        Publish-BeWindowsMsi $release $payload $stage $archive $wix
    } else {
        [IO.Compression.ZipFile]::CreateFromDirectory($stage,$archive,[IO.Compression.CompressionLevel]::Optimal,$true)
        $zip=[IO.Compression.ZipFile]::OpenRead($archive)
        try {
            if ($zip.Entries.Count -ne $payload.Count) { throw 'Unexpected portable file count' }
            foreach ($rel in $payload) {
                $entry=$zip.GetEntry("$pkgName/$rel")
                if (!$entry) { throw "Missing portable file: $rel" }
                $stream=$entry.Open()
                try { $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
                finally { $stream.Dispose() }
                if ($hash -ne (Get-FileHash -LiteralPath "$stage/$rel").Hash) { throw "Portable payload mismatch: $rel" }
            }
        } finally { $zip.Dispose() }
    }
    $sha=(Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    $sum=Join-Path $run.FullName 'SHA256SUMS.txt'
    "$sha  $leaf" | Set-Content -LiteralPath $sum -Encoding ascii
    [IO.File]::Move($archive,$target,$true)
    [IO.File]::Move($sum,(Join-Path $root $release.checksum),$true)
    "  path   $target"
    "  sha    $sha"
}
finally {
    Pop-Location
    Close-BeRunCache $run
}
