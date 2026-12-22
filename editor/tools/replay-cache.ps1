#requires -Version 7.7
# Layout plans, panels and themes are read at run time. Only the recording
# host's compile inputs belong here. Never run code from a cache directory.
function Copy-BeReplayInputs([string]$Base,[string]$Editor) {
    $root=[IO.Path]::GetDirectoryName($Editor)
    foreach ($relative in 'packages/damage-motion/wang.toml','packages/damage-motion/src/Lib.wang',
        'packages/player-emitter/wang.toml','packages/spine43/wang.toml',
        'src/particles/PlayerEmitter.wang','packages/vfx/src/Vfx.wang','src/lib/Spine43.wang',
        'editor/wang.toml','editor/tools/test-editor-contract.ps1','editor/tools/replay-cache.ps1',
        'editor/tools/resolve-compiler.ps1','editor/tools/stage-canvas.ps1','editor/tools/layout-plan.ps1',
        'scripts/guard.ps1') {
        $source=Get-Item -LiteralPath "$root/$relative" -Force
        if ($source.PSIsContainer -or $source.LinkType) { throw "Expected plain replay input: $relative" }
        $dest=if ($relative -match '^(editor|scripts)/') { "$Base/inputs/$relative" } else { "$Base/$relative" }
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        [IO.File]::Copy($source.FullName,$dest)
    }
}

function New-BeReplayStage([string]$Base) {
    # Keep the original check entry and the substituted replay entry intact
    # so both are covered by the same key before and after compilation.
    $app="$Base/recording"
    [void][IO.Directory]::CreateDirectory("$app/src")
    foreach ($file in [IO.Directory]::EnumerateFiles("$Base/app/src",'*.wang')) {
        [IO.File]::Copy($file,"$app/src/$([IO.Path]::GetFileName($file))")
    }
    $manifest=[IO.File]::ReadAllText("$Base/app/wang.toml")
    [IO.File]::WriteAllText("$app/wang.toml",$manifest.Replace('"BlackEngine-Editor"','"EditorReplay"'))
    foreach ($name in 'Replay','Pointer','ViewProjection','LayoutDialog') {
        $target=if ($name -eq 'Replay') { 'main' } else { $name }
        [IO.File]::Copy("$Base/$name.wang","$app/src/$target.wang",$true)
    }
}

function Get-BeReplayKey([string]$Base,[string]$Wang) {
    $files=[Collections.Generic.List[string]]::new()
    foreach ($dir in 'inputs','app/src','recording/src','gui','packages','src') {
        foreach ($file in [IO.Directory]::EnumerateFiles("$Base/$dir",'*','AllDirectories')) {
            $files.Add([IO.Path]::GetRelativePath($Base,$file))
        }
    }
    $files.Add('app\wang.toml')
    $files.Add('recording\wang.toml')
    $files.Sort([StringComparer]::Ordinal)
    $index=[Text.StringBuilder]::new()
    [void]$index.AppendLine("layout-replay-v1|$([Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture)|$Wang")
    [void]$index.AppendLine((Get-FileHash -LiteralPath $Wang -Algorithm SHA256).Hash)
    $root=[IO.Path]::GetFullPath($Base)+'\'
    foreach ($relative in $files) {
        $path=[IO.Path]::Combine($Base,$relative)
        $bytes=[IO.File]::ReadAllBytes($path)
        # A future import or package path escaping the staged closure must
        # never let unrelated source trees share the same binary.
        if ($relative -cmatch '\.(wang|toml)$' -and !$relative.StartsWith('inputs\')) {
            $content=[Text.Encoding]::UTF8.GetString($bytes)
            if ($relative.EndsWith('.toml') -and $content -match '(?m)^\s*\[build|\b(?:git|registry)\s*=') { return '' }
            $pattern=if ($relative.EndsWith('.toml')) { '\b(?:entry|path)\s*=\s*"([^"]+)"' } else { '(?m)^\s*import\s+"([^"]+)"' }
            foreach ($ref in [regex]::Matches($content,$pattern)) {
                $target=$ref.Groups[1].Value
                if ([IO.Path]::IsPathRooted($target)) { return '' }
                $resolved=[IO.Path]::GetFullPath($target,[IO.Path]::GetDirectoryName($path))
                if (!$resolved.StartsWith($root,[StringComparison]::OrdinalIgnoreCase)) { return '' }
                if ([IO.Directory]::Exists($resolved)) { $resolved=[IO.Path]::Combine($resolved,'wang.toml') }
                if (!$files.Contains([IO.Path]::GetRelativePath($Base,$resolved))) { return '' }
            }
        }
        $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
        [void]$index.AppendLine("$hash $relative")
    }
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($index.ToString())))
}

function Get-BeReplayEntries {
    # Only dedicated leases are eligible for quota eviction. Age-based
    # removal is still handled by the workspace guard.
    foreach ($dir in Get-ChildItem -LiteralPath (Get-BeCacheRoot) -Directory -Filter 'run-*' -Force |
        Sort-Object LastWriteTimeUtc -Descending) {
        if ($dir.Name -cnotmatch '^run-[0-9a-f]{32}$' -or $dir.LinkType) { continue }
        $path=$dir.FullName
        if (![IO.File]::Exists("$path/layout-replay.dpapi") -or ![IO.File]::Exists("$path/EditorReplay.exe") -or
            ![IO.File]::Exists("$path/.be-owner") -or $dir.GetFileSystemInfos().Length -ne 3) { continue }
        $dir
    }
}

function Open-BeReplayCopy([string]$Base,[string]$Key) {
    if (!$IsWindows) { return }
    if (!$Key) { return }
    foreach ($dir in Get-BeReplayEntries) {
        if ($dir.LastWriteTimeUtc -lt [datetime]::UtcNow.AddHours(-24)) { continue }
        $lease=$null
        $reader=$null
        $copy=$null
        $path=$dir.FullName
        try {
            $marker=Get-Item -LiteralPath "$path/.be-owner" -Force
            if ($marker.LinkType) { continue }
            $lease=[IO.File]::Open($marker.FullName,'Open','Read','None')
            if ($lease.Length -ne $dir.Name.Length) { continue }
            $name=[byte[]]::new($lease.Length)
            $lease.ReadExactly($name,0,$name.Length)
            if ([Text.Encoding]::ASCII.GetString($name) -cne $dir.Name) { continue }
            $record=Get-Item -LiteralPath "$path/layout-replay.dpapi" -Force
            $exe=Get-Item -LiteralPath "$path/EditorReplay.exe" -Force
            if ($record.LinkType -or $record.Length -gt 4096 -or $exe.LinkType -or
                $exe.Length -lt 1 -or $exe.Length -gt 128MB) { continue }
            $proof=[Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($record.FullName),
                [Text.Encoding]::UTF8.GetBytes($path),'CurrentUser')
            $value=[Text.Encoding]::ASCII.GetString($proof)
            if ($value -cnotmatch '^([0-9A-F]{64}):([0-9A-F]{64})$' -or $Matches[1] -cne $Key) { continue }
            $digest=$Matches[2]
            [void][IO.Directory]::CreateDirectory("$Base/bin")
            $target="$Base/bin/EditorReplay.exe"
            [IO.File]::Copy($exe.FullName,$target)
            $copy=$target
            # Hash the new copy, keeping a read lease until both runs exit.
            $reader=[IO.File]::Open($copy,'Open','Read','Read')
            if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($reader)) -cne $digest) { continue }
            $result=$reader
            $reader=$null
            $copy=$null
            return $result
        } catch {
            # Busy, expired, damaged or unreadable entries are cache misses.
        } finally {
            if ($reader) { $reader.Dispose() }
            if ($lease) { $lease.Dispose() }
            if ($copy) { [IO.File]::Delete($copy) }
        }
    }
}

function Save-BeReplayCopy([string]$Base,[string]$Key) {
    if (!$IsWindows) { return $false }
    if (!$Key) { return $false }
    $run=New-BeRunCache
    $ready=$false
    try {
        $path=$run.FullName
        $source="$Base/bin/EditorReplay.exe"
        $digest=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
        [IO.File]::Copy($source,"$path/EditorReplay.exe")
        $proof=[Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::ASCII.GetBytes("${Key}:$digest"),
            [Text.Encoding]::UTF8.GetBytes($path),'CurrentUser')
        [IO.File]::WriteAllBytes("$path/layout-replay.dpapi",$proof)
        $ready=$true
    } finally {
        if ($ready) { $run.Lease.Dispose() }
        else { Close-BeRunCache $run }
    }
    foreach ($old in @(Get-BeReplayEntries | Select-Object -Skip 2)) {
        [void](Remove-BeRunCache $old.FullName)
    }
    return $true
}
