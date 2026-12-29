#requires -Version 7.5
<#
.SYNOPSIS
Unity-UPM-style optional SDK macro gate: stage only enabled sibling-repo packages.

.DESCRIPTION
Reads "macros" from blackengine.project.json (array of macro names, or map of bools),
applies optional -Macros CLI override, validates macro/platform compatibility for
native App (app|ios|android|windows|macos|linux) and mini-game (wechat|douyin|taptap) builds,
and stages ONLY enabled package sources from independent sibling Git repositories into
-StageDir. Disabled packages are never copied, never compiled and never packaged.
The feature bitmask is platform-independent: the same macro has the same bit in App and
mini-game builds. Missing sibling repos produce an explicit error; use
`be sdk ensure <MACRO|all>` to clone them on demand from README-listed official URLs.

Override semantics for -Macros (comma-separated entries accepted):
  * all enable entries: authoritative replacement of project macros
  * any disable entry (!NAME or -NAME): starts from project macros, applies entries in order

Prints one-line JSON on success and on failure (exit 1 on failure).
#>
param(
    [string]$Project = 'blackengine.project.json',
    [string[]]$Macros = @(),
    [string]$Platform = 'app',
    [Parameter(Mandatory)][string]$StageDir,
    [string]$SiblingRoot = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Emit-Json([object]$Value) {
    ConvertTo-Json -InputObject $Value -Compress -Depth 6
}
function Assert-RegularItem([string]$Path, [string]$Label) {
    if ($Path.Contains('..')) { throw "path_escape:$Label" }
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -ne $item -and ($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
        throw "symlink_rejected:$Label"
    }
    return $item
}
function Assert-NoDotDot([string]$Path, [string]$Label, [string]$Base = '') {
    foreach ($part in ($Path -split '[\\/]+')) {
        if ($part -ceq '..') { throw "path_escape:$Label" }
    }
    $full = if ($Base) { [IO.Path]::GetFullPath($Path, $Base) } else { [IO.Path]::GetFullPath($Path, $PWD.Path) }
    if ($Base) {
        $prefix = $Base.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
        if (!$full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { throw "path_escape:$Label" }
    }
    return $full
}
function Assert-NoLinkAncestors([string]$Normalized, [string]$Label) {
    $engineRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
    $sep = [IO.Path]::DirectorySeparatorChar
    if (![StringComparer]::Ordinal.Equals($Normalized, $engineRoot) -and
        !$Normalized.StartsWith($engineRoot + $sep, [StringComparison]::Ordinal)) { return }
    $cursor = $engineRoot
    $rel = $Normalized.Substring($engineRoot.Length).TrimEnd($sep, [IO.Path]::AltDirectorySeparatorChar)
    foreach ($part in ($rel -split '[\\/]+')) {
        if ($part -eq '') { continue }
        $cursor = [IO.Path]::Combine($cursor, $part)
        [void](Assert-RegularItem $cursor $Label)
    }
}

$knownPlatforms = @('app', 'ios', 'android', 'windows', 'macos', 'linux', 'wechat', 'douyin', 'taptap')
$miniGamePlatforms = @('wechat', 'douyin', 'taptap')

try {
    if ($knownPlatforms -cnotcontains $Platform) { throw "unknown_platform:$Platform" }
    $buildKind = if ($miniGamePlatforms -ccontains $Platform) { 'minigame' } else { 'app' }

    # Canonical order matches src/tools/SdkMacros.wang and tools/sdk-repos.json.
    $definitions = @(
        @{ Name = 'SDK_ALIPAY';      Repo = 'BlackEngine-SDK-AliPay';      Adapter = 'SdkAliPay.wang';      Platforms = @('android','app','ios') },
        @{ Name = 'SDK_GOOGLE_PLAY'; Repo = 'BlackEngine-SDK-GooglePlay';  Adapter = 'SdkGooglePlay.wang';  Platforms = @('android') },
        @{ Name = 'SDK_IOS';         Repo = 'BlackEngine-SDK-iOS';         Adapter = 'SdkIos.wang';         Platforms = @('ios') },
        @{ Name = 'SDK_MINIGAME_WX'; Repo = 'SDK-MiniGame-WX';             Adapter = 'SdkMiniGameWx.wang';  Platforms = @('wechat') },
        @{ Name = 'SDK_PHONE_LOGIN'; Repo = 'BlackEngine-SDK-PhoneLogin';  Adapter = 'SdkPhoneLogin.wang';  Platforms = @('android','app','ios') },
        @{ Name = 'SDK_TAPTAP';      Repo = 'BlackEngine-SDK-TapTap';      Adapter = 'SdkTapTap.wang';      Platforms = @('app','taptap') },
        @{ Name = 'SDK_TEAMVOICE';   Repo = 'BlackEngine-TeamVoice';       Adapter = 'teamvoice';           Platforms = @('android','app','douyin','ios','macos','taptap','wechat','windows') },
        @{ Name = 'SDK_TENCENT';     Repo = 'BlackEngine-SDK-Tencent';     Adapter = 'SdkTencent.wang';     Platforms = @('android','app','ios','macos','windows') },
        @{ Name = 'SDK_WWISE';       Repo = 'BlackEngine-Wwise';           Adapter = 'wwise';               Platforms = @('android','app','ios','linux','macos','windows') }
    )
    $macroDefs = [System.Collections.Generic.List[object]]::new()
    [int64]$bit = 1
    foreach ($d in $definitions) {
        $macroDefs.Add([pscustomobject]@{
            Name = $d.Name; Repo = $d.Repo; Adapter = $d.Adapter;
            Platforms = $d.Platforms; Bit = $bit
        })
        $bit *= 2
    }
    $fullMask = ($bit - 1)
    $table = @{}
    foreach ($d in $macroDefs) { $table[$d.Name] = $d }
    $canonicalNames = @($macroDefs | ForEach-Object { $_.Name })

    $projectPath = Assert-NoDotDot $Project 'project'
    Assert-NoLinkAncestors $projectPath 'project'
    $projectItem = Assert-RegularItem $projectPath 'project'
    if ($projectItem -isnot [IO.FileInfo]) { throw "project_not_file:$Project" }
    $projectObj = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($projectPath)) -AsHashtable -Depth 20

    $enabled = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if ($projectObj.ContainsKey('macros') -and $null -ne $projectObj['macros']) {
        $raw = $projectObj['macros']
        if ($raw -is [System.Collections.IDictionary]) {
            foreach ($key in $raw.Keys) {
                if ($canonicalNames -cnotcontains $key) { throw "unknown_macro:$key" }
                $val = $raw[$key]
                if ($val -isnot [bool]) { throw "invalid_macro_value:$key" }
                if ($val) { [void]$enabled.Add($key) }
            }
        } elseif ($raw -is [array]) {
            foreach ($entry in $raw) {
                if ($entry -isnot [string]) { throw 'invalid_macro_entry' }
                if ($canonicalNames -cnotcontains $entry) { throw "unknown_macro:$entry" }
                [void]$enabled.Add($entry)
            }
        } else { throw 'invalid_macros_field' }
    }

    $tokens = [System.Collections.Generic.List[string]]::new()
    foreach ($arg in $Macros) {
        if ($null -eq $arg) { throw 'invalid_cli_macro' }
        foreach ($piece in ($arg -split ',')) {
            if ($piece -eq '') { throw 'invalid_cli_macro' }
            $tokens.Add($piece)
        }
    }
    if ($tokens.Count -gt 0) {
        $hasDisable = $false
        foreach ($token in $tokens) {
            if ($token.StartsWith('!') -or $token.StartsWith('-')) { $hasDisable = $true; break }
        }
        if (!$hasDisable) { $enabled.Clear() }
        foreach ($token in $tokens) {
            $disable = $token.StartsWith('!') -or $token.StartsWith('-')
            $name = if ($disable) { $token.Substring(1) } else { $token }
            if ($canonicalNames -cnotcontains $name) { throw "unknown_macro:$name" }
            if ($disable) { [void]$enabled.Remove($name) } else { [void]$enabled.Add($name) }
        }
    }

    $selected = @($enabled | Sort-Object -CaseSensitive)
    [int64]$mask = 0
    foreach ($name in $selected) {
        $def = $table[$name]
        if ($def.Platforms -cnotcontains $Platform) { throw "incompatible_platform:${name}:${Platform}" }
        $mask += $def.Bit
    }

    $repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
    $siblingRoot = if ($SiblingRoot -eq '') {
        [IO.Path]::GetFullPath((Join-Path $repoRoot '..'))
    } else {
        Assert-NoDotDot $SiblingRoot 'siblingRoot'
    }
    $siblingItem = Assert-RegularItem $siblingRoot 'siblingRoot'
    if ($siblingItem -isnot [IO.DirectoryInfo]) { throw 'sibling_root_not_directory' }

    $stage = Assert-NoDotDot $StageDir 'stageDir'
    Assert-NoLinkAncestors $stage 'stageDir'
    if ($stage.StartsWith($siblingRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'path_escape:stageDir'
    }
    $stageItem = Assert-RegularItem $stage 'stageDir'
    if ($null -eq $stageItem) {
        [void][IO.Directory]::CreateDirectory($stage)
        $stageItem = Assert-RegularItem $stage 'stageDir'
    }
    if ($stageItem -isnot [IO.DirectoryInfo]) { throw 'stage_not_directory' }

    $wwiseFiles = @('Lib.wang','Embed.wang')
    # Prune previously staged files so disabling a macro never leaves stale modules.
    foreach ($child in $stageItem.EnumerateFileSystemInfos()) {
        if ($child.LinkType -or ($child.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "symlink_rejected:stageChild:$($child.Name)"
        }
        if ($child -is [IO.FileInfo] -and ($child.Name -like 'Sdk*.wang' -or $child.Name -ceq 'FeatureConfig.wang')) {
            [IO.File]::Delete($child.FullName)
        }
        if ($child -is [IO.DirectoryInfo] -and $child.Name -ceq 'teamvoice') {
            $child.Delete($true)
        }
        if ($child -is [IO.DirectoryInfo] -and $child.Name -ceq 'wwise') {
            $old = @($child.EnumerateFileSystemInfos())
            foreach ($file in $old) {
                if ($file -isnot [IO.FileInfo] -or $file.LinkType -or $file.Name -cnotin $wwiseFiles) {
                    throw "unexpected_stage_child:wwise/$($file.Name)"
                }
            }
            foreach ($file in $old) { $file.Delete() }
            $child.Delete()
        }
    }

    $staged = [System.Collections.Generic.List[string]]::new()
    $repos = @{}
    foreach ($name in $selected) {
        $def = $table[$name]
        $repoDir = Assert-NoDotDot $def.Repo 'repo' $siblingRoot
        Assert-NoLinkAncestors $repoDir 'repo'
        $repoItem = Assert-RegularItem $repoDir "repo:$($def.Repo)"
        if ($null -eq $repoItem -or $repoItem -isnot [IO.DirectoryInfo]) {
            throw "missing_sibling_repo:${name}:$($def.Repo); run 'be sdk ensure $name'"
        }
        $repos[$name] = $def.Repo
        if ($name -ceq 'SDK_WWISE') {
            $src = Join-Path $repoDir 'src'
            if ((Assert-RegularItem $src 'wwise/src') -isnot [IO.DirectoryInfo]) { throw 'wwise_src_not_directory' }
            $dst = Join-Path $stage $def.Adapter
            [void][IO.Directory]::CreateDirectory($dst)
            foreach ($file in $wwiseFiles) {
                $inputFile = Assert-RegularItem (Join-Path $src $file) "wwise/$file"
                if ($inputFile -isnot [IO.FileInfo]) { throw "adapter_not_file:wwise/$file" }
                $target = Join-Path $dst $file
                [IO.File]::Copy($inputFile.FullName, $target, $false)
                if ((Get-FileHash -LiteralPath $inputFile.FullName).Hash -cne (Get-FileHash -LiteralPath $target).Hash) {
                    throw "stage_copy_mismatch:wwise/$file"
                }
                $staged.Add("wwise/$file")
            }
        } elseif ($name -ceq 'SDK_TEAMVOICE') {
            $coreSrc = Join-Path $repoDir 'src'
            $srcItem = Assert-RegularItem $coreSrc 'teamvoice/src'
            if ($srcItem -isnot [IO.DirectoryInfo]) { throw 'teamvoice_src_not_directory' }
            $coreDst = [IO.Path]::Combine($stage, 'teamvoice')
            [void][IO.Directory]::CreateDirectory($coreDst)
            $copied = 0
            foreach ($coreFile in (Get-ChildItem -LiteralPath $coreSrc -Filter '*.wang' -File)) {
                if ($coreFile.LinkType) { throw "symlink_rejected:core:$($coreFile.Name)" }
                $target = [IO.Path]::Combine($coreDst, $coreFile.Name)
                [IO.File]::Copy($coreFile.FullName, $target, $true)
                if ((Get-FileHash -LiteralPath $coreFile.FullName -Algorithm SHA256).Hash -cne (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash) {
                    throw "stage_copy_mismatch:teamvoice/$($coreFile.Name)"
                }
                $staged.Add("teamvoice/$($coreFile.Name)")
                $copied++
            }
            if ($copied -eq 0) { throw 'teamvoice_no_sources' }
        } else {
            $src = Join-Path $repoDir 'src/Lib.wang'
            $srcItem = Assert-RegularItem $src "adapter:$($def.Repo)"
            if ($srcItem -isnot [IO.FileInfo]) { throw "adapter_not_file:$($def.Repo)/src/Lib.wang" }
            $dst = [IO.Path]::Combine($stage, $def.Adapter)
            [IO.File]::Copy($src, $dst, $false)
            if ((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash -cne (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash) {
                throw "stage_copy_mismatch:$($def.Adapter)"
            }
            $staged.Add($def.Adapter)
        }
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('// Generated by tools/sdk-macros.ps1. Frozen feature set; disabled packages are not staged.')
    $lines.Add("// Target: $Platform ($buildKind). Feature bitmask is identical for App and mini-game builds.")
    $lines.Add('')
    $lines.Add('@Version("1")')
    $lines.Add('')
    $lines.Add("pub fn Platform() -> string { return `"$Platform`"; }")
    $lines.Add("pub fn BuildKind() -> string { return `"$buildKind`"; }")
    $lines.Add("pub fn Mask() -> int64 { return $mask; }")
    $lines.Add("pub fn FullMask() -> int64 { return $fullMask; }")
    $canonicalText = $selected -join ','
    $lines.Add("pub fn Canonical() -> string { return `"$canonicalText`"; }")
    $lines.Add('')
    $lines.Add('pub fn Enabled() -> List<string> {')
    $lines.Add('    const names: List<string> = List.New();')
    foreach ($name in $selected) { $lines.Add("    names.Push(`"$name`");") }
    $lines.Add('    return names;')
    $lines.Add('}')
    $lines.Add('')
    $lines.Add('pub fn BitOf(name: string) -> int64 {')
    foreach ($d in $macroDefs) { $lines.Add("    if (name == `"$($d.Name)`") { return $($d.Bit); }") }
    $lines.Add('    return 0;')
    $lines.Add('}')
    $lines.Add('')
    $lines.Add('pub fn Has(name: string) -> bool {')
    $lines.Add('    const bit: int64 = BitOf(name);')
    $lines.Add('    if (bit <= 0) { return false; }')
    $lines.Add('    return (Mask() % (bit * 2)) >= bit;')
    $lines.Add('}')
    $lines.Add('')
    [IO.File]::WriteAllText((Join-Path $stage 'FeatureConfig.wang'), ($lines -join "`n"), [Text.UTF8Encoding]::new($false))

    $official = & "$PSScriptRoot/wang-libraries.ps1" | ConvertFrom-Json -DateKind String
    Emit-Json ([ordered]@{
        ok = $true
        wangLibraries = [string]$official.path
        wangLibrariesResolved = [bool]$official.ok
        platform = $Platform
        buildKind = $buildKind
        mask = $mask
        fullMask = $fullMask
        canonical = ($selected -join ',')
        enabled = @($selected)
        adapters = @($staged)
        repos = $repos
        siblingRoot = $siblingRoot
        stageDir = $stage
        config = 'FeatureConfig.wang'
    })
    exit 0
} catch {
    Emit-Json ([ordered]@{ ok = $false; error = $_.Exception.Message })
    exit 1
}
