#requires -Version 7.5
# Clone/pull and verify all public BlackEngine demo repositories.
# Pull is idempotent; existing non-git directories are rejected, never overwritten.
[CmdletBinding()]
param(
    [ValidateSet('List','Pull','Check','Export')][string]$Action='Pull',
    [string]$Root,
    [string[]]$Repos,
    [string[]]$Platforms=@('wechat','douyin','android','ios'),
    [string]$Wang,
    [switch]$Test,
    [switch]$Native
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest

# `pwsh -File ... -Platforms wechat,douyin` passes one comma-joined string;
# normalize both that form and PowerShell array binding.
$validPlatforms = @('wechat','douyin','android','ios')
$platformList = @($Platforms | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if (!$platformList.Count) { $platformList = $validPlatforms }
foreach ($platform in $platformList) {
    if ($platform -notin $validPlatforms) {
        throw "Unknown platform '$platform'; expected one or more of: $($validPlatforms -join ', ')"
    }
}

$engine = Split-Path $PSScriptRoot -Parent
if ([string]::IsNullOrWhiteSpace($Root)) { $Root = Split-Path $engine -Parent }
$Root = [IO.Path]::GetFullPath($Root)

$definitions = @(
    [pscustomobject]@{ Name='BlackEngine-Demo2D'; Kind='wang'; Platforms=@('offline-2d'); Url='https://github.com/neko233-com/BlackEngine-Demo2D.git' }
    [pscustomobject]@{ Name='BlackEngine-Demo3D'; Kind='wang'; Platforms=@('offline-3d'); Url='https://github.com/neko233-com/BlackEngine-Demo3D.git' }
    [pscustomobject]@{ Name='BlackEngine-demo-NetSync'; Kind='wang'; Platforms=@('netsync'); Url='https://github.com/neko233-com/BlackEngine-demo-NetSync.git' }
    [pscustomobject]@{ Name='BlackEngine-demo-MiniGame-WX'; Kind='wang'; Platforms=@('wechat-legacy'); Url='https://github.com/neko233-com/BlackEngine-demo-MiniGame-WX.git' }
    [pscustomobject]@{ Name='BlackEngine-demo-ios'; Kind='player'; Platforms=@('wechat','douyin','android','ios'); Url='https://github.com/neko233-com/BlackEngine-demo-ios.git' }
)

$selected = @($definitions | Where-Object { !$Repos -or @($Repos) -contains $_.Name })
if ($Repos) {
    foreach ($wanted in $Repos) {
        if (!($definitions | Where-Object { $_.Name -eq $wanted })) { throw "Unknown demo repository: $wanted" }
    }
    if (!$selected.Count) { throw 'No demo repositories selected' }
}

function Resolve-WangPath {
    if ($Wang) {
        if (!(Test-Path -LiteralPath $Wang -PathType Leaf)) { throw "Wang CLI not found: $Wang" }
        return (Get-Item -LiteralPath $Wang).FullName
    }
    if ($env:WANG_EXE -and (Test-Path -LiteralPath $env:WANG_EXE -PathType Leaf)) {
        return (Get-Item -LiteralPath $env:WANG_EXE).FullName
    }
    $sibling = Join-Path (Split-Path $engine -Parent) 'wang'
    $suffix = if ($IsWindows) { '.exe' } else { '' }
    foreach ($relative in @("target/release/wang$suffix", "target/debug/wang$suffix")) {
        $candidate = Join-Path $sibling $relative
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return (Get-Item -LiteralPath $candidate).FullName }
    }
    $command = Get-Command wang -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    throw 'Missing Wang CLI: pass -Wang <path>, set WANG_EXE, or build ../wang'
}

function Invoke-Git([string[]]$GitArgs, [string]$WorkingLabel) {
    & git @GitArgs
    if ($LASTEXITCODE -ne 0) { throw "git failed for $WorkingLabel (exit $LASTEXITCODE)" }
}

function Get-PlannedDir([string]$Name) { return (Join-Path $Root $Name) }

if ($Action -eq 'List') {
    foreach ($repo in $selected) {
        $dir = Get-PlannedDir $repo.Name
        [pscustomobject]@{
            Repo = $repo.Name
            Kind = $repo.Kind
            Platforms = ($repo.Platforms -join ',')
            Present = (Test-Path -LiteralPath $dir -PathType Container)
            Path = $dir
            Url = $repo.Url
        }
    }
    return
}

if (!(Test-Path -LiteralPath $Root -PathType Container)) {
    throw "Demo root does not exist: $Root"
}

if ($Action -eq 'Pull') {
    $summary = @()
    foreach ($repo in $selected) {
        $dir = Get-PlannedDir $repo.Name
        if (!(Test-Path -LiteralPath $dir)) {
            Invoke-Git @('clone', $repo.Url, $dir) $repo.Name
            $status = 'cloned'
        } elseif (!(Test-Path -LiteralPath (Join-Path $dir '.git'))) {
            throw "Path exists but is not a Git repository: $dir"
        } else {
            Invoke-Git @('-C', $dir, 'pull', '--ff-only', '--prune') $repo.Name
            $status = 'pulled'
        }
        $head = (& git -C $dir rev-parse --short HEAD 2>$null | Out-String).Trim()
        $branch = (& git -C $dir rev-parse --abbrev-ref HEAD 2>$null | Out-String).Trim()
        $summary += [pscustomobject]@{ Repo = $repo.Name; Status = $status; Branch = $branch; Head = $head; Path = $dir }
    }
    $summary
    return
}

if ($Action -eq 'Check') {
    $wangPath = Resolve-WangPath
    $summary = @()
    $failed = 0
    foreach ($repo in $selected) {
        $dir = Get-PlannedDir $repo.Name
        if (!(Test-Path -LiteralPath $dir -PathType Container)) {
            $summary += [pscustomobject]@{ Repo = $repo.Name; Check = 'missing'; Status = 'skipped'; Detail = 'run Pull first' }
            continue
        }
        try {
            if ($repo.Kind -eq 'player') {
                & "$PSScriptRoot/templates.ps1" -Action Check -Project $dir | Out-Host
                $summary += [pscustomobject]@{ Repo = $repo.Name; Check = 'templates Check'; Status = 'ok'; Detail = 'project sources' }
            } else {
                Push-Location -LiteralPath $dir
                try {
                    & $wangPath check src/main.wang | Out-Host
                    if ($LASTEXITCODE -ne 0) { throw "wang check failed (exit $LASTEXITCODE)" }
                    $checked = 1
                    if ($Test) {
                        foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $dir 'tests') -Filter '*.test.wang' -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
                            $testArgs = @('test', "tests/$($file.Name)", '-j', '1')
                            if ($Native) { $testArgs += '--native' }
                            & $wangPath @testArgs | Out-Host
                            if ($LASTEXITCODE -ne 0) { throw "wang test failed: $($file.Name) (exit $LASTEXITCODE)" }
                            $checked += 1
                        }
                    }
                    $summary += [pscustomobject]@{ Repo = $repo.Name; Check = if ($Test) { 'wang check+test' } else { 'wang check' }; Status = 'ok'; Detail = "$checked step(s)" }
                } finally {
                    Pop-Location
                }
            }
        } catch {
            $failed += 1
            $summary += [pscustomobject]@{ Repo = $repo.Name; Check = if ($repo.Kind -eq 'player') { 'templates Check' } else { 'wang check' }; Status = 'failed'; Detail = $_.Exception.Message }
        }
    }
    $summary
    if ($failed) { throw "Demo check failed: $failed repository(ies)" }
    return
}

if ($Action -eq 'Export') {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $summary = @()
    $failed = 0
    $targets = @($selected | Where-Object { $_.Kind -eq 'player' })
    if (!$targets.Count) { throw 'Export requires a player project repository (BlackEngine-demo-ios)' }
    foreach ($repo in $targets) {
        $dir = Get-PlannedDir $repo.Name
        if (!(Test-Path -LiteralPath (Join-Path $dir 'blackengine.project.json') -PathType Leaf)) {
            throw "Missing project (run Pull first): $dir"
        }
        $exportRoot = Join-Path $dir 'build/export'
        [void][IO.Directory]::CreateDirectory($exportRoot)
        foreach ($platform in $platformList) {
            if ($repo.Platforms -notcontains $platform) { continue }
            $out = Join-Path $exportRoot "$platform-$stamp"
            try {
                if ($platform -in 'wechat', 'douyin') {
                    & "$PSScriptRoot/mini-game.ps1" -Project $dir -Platform $platform -OutDir $out | Out-Host
                } else {
                    & "$PSScriptRoot/player.ps1" $platform -Project $dir -OutDir $out | Out-Host
                }
                if (!(Test-Path -LiteralPath $out)) { throw "Export produced no output: $out" }
                $bytes = (Get-ChildItem -LiteralPath $out -Recurse -File | Measure-Object -Property Length -Sum).Sum
                if ($null -eq $bytes) { $bytes = 0 }
                $sizeMB = [Math]::Round([double]$bytes / 1MB, 2)
                if ($sizeMB -lt 0.01) { $sizeMB = 0.01 }
                $summary += [pscustomobject]@{ Repo = $repo.Name; Platform = $platform; Status = 'ok'; SizeMB = $sizeMB; Output = $out }
            } catch {
                $failed += 1
                $summary += [pscustomobject]@{ Repo = $repo.Name; Platform = $platform; Status = 'failed'; SizeMB = 0; Output = $_.Exception.Message }
            }
        }
    }
    $summary
    if ($failed) { throw "Demo export failed: $failed platform(s)" }
    return
}
