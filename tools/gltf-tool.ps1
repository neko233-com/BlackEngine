#requires -Version 7.5
# Shared cached native model inspectors for PowerShell asset tooling.
. "$PSScriptRoot/wang.ps1"

function Get-GltfInspectTool([switch]$Mmd) {
    $engine = Split-Path -Parent $PSScriptRoot
    $kind = if ($Mmd) { 'Mmd' } else { 'Gltf' }
    if ((Get-BeInstalledBundle) -or [IO.File]::Exists("$engine/distribution.json")) {
        $app=Get-BeInstalledApp ($kind.ToLowerInvariant()+'-inspect')
        if (!$app) {throw "Missing $($kind)Inspect. Use a desktop package with this model inspector."}
        return $app.path
    }
    $binDir = [IO.Path]::Combine($engine, 'build', ($kind.ToLowerInvariant() + '-inspect'))
    $entry = if ($Mmd) { Join-Path $engine "src/tools/MmdInspect.wang" } else { Join-Path $engine "src/tools/gltf-inspect/Main.wang" }
    $built = Invoke-BeBuildBin -Wang (Get-Wang) -Entry $entry -OutDir $binDir `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds 300 -Root $engine -SlotWaitSeconds 30 -RequireOwnership
    return $built.Exe.FullName
}

function Get-MmdInputFile([string]$Path,[long]$Limit,[string]$ExactUnder,[switch]$Metadata) {
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        (!$IsWindows -and ($item.UnixStat.ItemType -ne 'File' -or $item.UnixStat.HardlinkCount -ne 1))) {
        throw "Linked or invalid MMD input: $Path"
    }
    if ($item.Length -lt 1 -or $item.Length -gt $Limit) { throw "Empty or oversized MMD input: $Path" }
    $cursor=$item.Directory
    while ($cursor) {
        if ($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked MMD input directory: $Path" }
        $cursor=$cursor.Parent
    }
    if ($ExactUnder) {
        # Get-Item can echo the query's spelling on case-insensitive volumes.
        # Check each project component against the actual directory entry.
        $cursor=$ExactUnder
        $relative=[IO.Path]::GetRelativePath($cursor,$Path)
        foreach ($part in $relative.Split([IO.Path]::DirectorySeparatorChar)) {
            $exact=$false
            foreach ($entry in [IO.Directory]::EnumerateFileSystemEntries($cursor,$part)) {
                if ([IO.Path]::GetFileName($entry).Equals($part,[StringComparison]::Ordinal)) { $exact=$true; break }
            }
            if (!$exact) { throw "MMD input case mismatch: $Path" }
            $cursor=Join-Path $cursor $part
        }
        # A directory occupying a sidecar's destination would otherwise
        # fail partway through the shared per-file GUID writer.
        if (!$Metadata) {
            $meta="$Path.meta"
            if ([IO.Directory]::Exists($meta)) { throw "MMD metadata destination is a directory: $meta" }
            if ([IO.File]::Exists($meta)) { $null=Get-MmdInputFile $meta 1024 $item.DirectoryName -Metadata }
        }
    }
    return $item
}

function Read-MmdInspection([string]$Tool,[string[]]$Arguments) {
    $reason = ''
    try {
        $lines = @(Invoke-BeProcess $tool $arguments 100 -SlotWaitSeconds 30 | ForEach-Object {
            if ($_ -cmatch 'Invalid MMD: .{1,384}') { $reason = $Matches[0] }
            $_
        })
    } catch {
        if ($reason) { throw $reason }
        throw
    }
    if ($lines.Count -ne 1) { throw 'Unexpected MMD inspector output' }
    return $lines[0] | ConvertFrom-Json -DateKind String
}

# Only files in this allowlisted snapshot cross the native filesystem boundary.
# The model can suggest a key. Exact directory entries own the actual paths.
function Copy-BeMmdSnapshot {
    param([string]$Path,[string]$Motion,[string]$Folder,[string]$Tool,[switch]$Textures,[switch]$ReadOnly)
    $origin=Get-MmdInputFile $Path 64MB
    $parent=$origin.DirectoryName
    $ext=$origin.Extension.ToLowerInvariant()
    if ($ext -cnotin '.pmx','.pmd') {throw 'Expected PMX or PMD'}
    $model=[IO.Path]::Combine($Folder,"model$ext")
    [IO.File]::Copy($origin.FullName,$model)
    $motionFile=''
    if ($Motion) {
        $track=Get-MmdInputFile $Motion 64MB
        if ($track.Extension -ine '.vmd') {throw 'Expected VMD'}
        $motionFile=Join-Path $Folder 'motion.vmd'
        [IO.File]::Copy($track.FullName,$motionFile)
    }
    $files=[Collections.Generic.Dictionary[long,string]]::new()
    $sha='';$mode='none'
    if ($Textures) {
        Push-Location -LiteralPath $Folder
        try {$plan=Read-MmdInspection $Tool @($model,'--texture-slots')} finally {Pop-Location}
        if ($plan.sha256 -cnotmatch '^[0-9a-f]{64}$' -or $plan.slots -isnot [array] -or $plan.slots.Count -gt 16 -or
            $plan.keys -isnot [array] -or $plan.keys.Count -ne $plan.slots.Count) {throw 'Invalid MMD diffuse slot plan'}
        $sha=$plan.sha256
        $mode='named'
        foreach ($slot in $plan.slots) {
            if ($slot -isnot [long] -or $slot -lt 0 -or $slot -ge 65536 -or !$files.TryAdd($slot,'')) {
                throw 'Invalid or duplicate MMD texture slot'
            }
            if ([IO.Path]::Exists("$Path.$slot.png")) {$mode='numbered'}
        }
        $inventory=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        if ($mode -ceq 'named' -and $plan.slots.Count) {
            $texturesDir=[IO.Path]::Combine($parent,'textures')
            $dir=Get-Item -LiteralPath $texturesDir -Force
            if (!$dir.PSIsContainer -or $dir.LinkType -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw 'Linked or invalid MMD texture directory'
            }
            $count=0
            foreach ($file in [IO.Directory]::EnumerateFileSystemEntries($texturesDir)) {
                $count++
                if ($count -gt 16384) {throw 'Too many files in MMD texture directory'}
                $key='textures/'+[IO.Path]::GetFileName($file)
                if (!$inventory.TryAdd($key,$file)) {throw 'Ambiguous MMD texture entry'}
            }
        }
        $total=0L
        for($i=0;$i -lt $plan.slots.Count;$i++){
            $slot=$plan.slots[$i]
            $file="$Path.$slot.png"
            if ($mode -ceq 'named') {
                $key=$plan.keys[$i]
                if ($key -isnot [string] -or !$key -or !$inventory.ContainsKey($key)) {
                    throw "MMD diffuse slot $slot missing or invalid in adjacent textures directory"
                }
                $file=$inventory[$key]
            }
            $item=Get-MmdInputFile $file 16MB $parent -Metadata:$ReadOnly
            $total+=$item.Length
            if ($total -gt 32MB) { throw 'MMD diffuse maps exceed 32 MiB' }
            [IO.File]::Copy($item.FullName,"$model.$slot.png")
            $files[$slot]=$item.FullName
        }
    }
    return [pscustomobject]@{path=$model;sha256=$sha;motion=$motionFile;mode=$mode;files=$files}
}

function Invoke-MmdInspect([string]$Path,[string]$Motion,[switch]$Textures) {
    $tool=Get-GltfInspectTool -Mmd
    $run=New-BeRunCache
    try {
        $inputSet=Copy-BeMmdSnapshot -Path $Path -Motion $Motion -Folder $run.FullName -Tool $tool -Textures:$Textures
        $arguments=@($inputSet.path)
        if ($Motion) {$arguments+=@('--motion',$inputSet.motion)}
        if ($Textures) {$arguments+=@('--textures',$inputSet.sha256)}
        Push-Location -LiteralPath $run.FullName
        try {$summary=Read-MmdInspection $tool $arguments} finally {Pop-Location}
    } finally {Close-BeRunCache $run}
    if ($summary.format -cne 'blackengine.mmd-inspect/1' -or !$summary.ok -or !$summary.previewOnly -or
        $summary.container -cnotin 'pmx','pmd' -or (!$Textures -and $summary.loadedTextures -ne 0) -or $summary.drawsAt60Joints -lt 1) {
        throw 'MMD inspector rejected the asset'
    }
    if ($Textures) {
        if ($summary.sha256 -cne $inputSet.sha256 -or $summary.diffuseMaps -isnot [array] -or
            $summary.diffuseMaps.Count -ne $inputSet.files.Count -or $summary.loadedTextures -ne $inputSet.files.Count -or $summary.missingDiffuse -ne 0) {
            throw 'Incomplete MMD diffuse inspection'
        }
        $seen=[Collections.Generic.HashSet[long]]::new()
        $pixels=0L
        foreach ($map in $summary.diffuseMaps) {
            if ($map.slot -isnot [long] -or !$inputSet.files.ContainsKey($map.slot) -or !$seen.Add($map.slot) -or $map.width -lt 1 -or $map.height -lt 1 -or
                $map.sha256 -cnotmatch '^[0-9a-f]{64}$') { throw 'Invalid MMD diffuse inspection' }
            $pixels+=$map.width*$map.height
            if ($pixels -gt 83886080) { throw 'MMD diffuse maps exceed 80 Mi pixels' }
            $file=$inputSet.files[$map.slot]
            $entry=[IO.Path]::GetRelativePath([IO.Path]::GetDirectoryName($Path),$file).Replace('\','/')
            $map | Add-Member -NotePropertyName relative -NotePropertyValue $entry
            $item=Get-MmdInputFile $file 16MB ([IO.Path]::GetDirectoryName($file))
            if ($map.bytes -ne $item.Length -or $map.sha256 -ne (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash) {
                throw "MMD diffuse slot $($map.slot) changed while inspecting the asset"
            }
        }
    }
    if ($Motion -and ($summary.boneTracks -lt 1 -or $summary.poseSamples -ne 3 -or $summary.motionSha256 -cnotmatch '^[0-9a-f]{64}$')) {
        throw 'Incomplete MMD motion inspection'
    }
    return $summary
}

function Invoke-GltfInspect([string]$Path, [switch]$Skinned) {
    $tool = Get-GltfInspectTool
    $arguments = @($Path)
    if ($Skinned) { $arguments += '--skinned' }
    # Keep the importer's reason when the process guard reports a nonzero exit.
    $reason = ''
    try {
        $lines = Invoke-BeProcess $tool $arguments 60 | ForEach-Object {
            if ($Skinned -and $_ -cmatch 'Invalid skinned GLB: .{1,384}') { $reason = $Matches[0] }
            $_
        }
    } catch {
        if ($reason) { throw $reason }
        throw
    }
    $jsonLine = (@($lines) -join "`n")
    $match = [regex]::Match($jsonLine, '(?m)^\{"format":"blackengine\.gltf-inspect/1".*\}\s*$')
    if (!$match.Success) { throw "Unexpected glTF inspector output: $jsonLine" }
    $summary = $match.Value.Trim() | ConvertFrom-Json -DateKind String
    if (!$summary.ok) { throw 'glTF inspector rejected the asset' }
    if ($Skinned -and !$summary.skinned) { throw 'Missing skinned GLB inspection' }
    return $summary
}
