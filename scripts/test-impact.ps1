#requires -Version 7.5
# One path convention for planning and staging. Resolve quoted Wang imports
# relative to the module, including tests under nested fixture directories.
function Get-BeImports([string]$Root,[string]$Path) {
    $file=[IO.Path]::Combine($Root,$Path)
    $body=[IO.File]::ReadAllText($file)
    foreach ($hit in [regex]::Matches($body,'(?m)^[ \t]*import\s+"([^"\r\n]+\.wang)"')) {
        $full=[IO.Path]::GetFullPath($hit.Groups[1].Value,[IO.Path]::GetDirectoryName($file))
        $rel=[IO.Path]::GetRelativePath($Root,$full).Replace('\','/')
        # DataCommand and its test share the editor's pure sidecar parser and
        # the parser's path policy. Keep the rest of the editor outside staging.
        if ($rel -cnotmatch '^(src|tests|packages)/' -and
            $rel -cnotin @('editor/src/AssetGuid.wang','editor/src/ProjectPaths.wang')) {
            throw "Import outside engine inputs in $Path"
        }
        $rel
    }
}

function Copy-BeFocusedInputs([string]$Root,[string]$Destination,[string[]]$Tests) {
    $libraries = $Tests -contains 'OfficialLibraries.test.wang' -or $Tests -contains 'SharedLibraries.test.wang'
    $files=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $pending=[Collections.Generic.Queue[string]]::new()
    foreach ($test in $Tests) { $pending.Enqueue("tests/$test") }
    if ($libraries) {
        # Import aliases in the combined suites point at the vendored libraries.
        # Stage their entry modules even when no test imports them by file name.
        foreach ($name in 'bytes','crypto','crc','json','deflate','archive') {
            $pending.Enqueue("packages/wang-$name/wang.toml")
            $pending.Enqueue("packages/wang-$name/src/lib.wang")
        }
    }
    while ($pending.Count) {
        $path=$pending.Dequeue()
        if (!$files.Add($path)) { continue }
        $from=[IO.Path]::Combine($Root,$path)
        $to=[IO.Path]::Combine($Destination,$path)
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
        [IO.File]::Copy($from,$to)
        foreach ($dep in Get-BeImports $Destination $path) { $pending.Enqueue($dep) }
    }
    # Preserve non-Wang fixtures and helper scripts, never follow directory links.
    $opts=[IO.EnumerationOptions]::new()
    $opts.RecurseSubdirectories=$true
    $opts.IgnoreInaccessible=$false
    $opts.AttributesToSkip=[IO.FileAttributes]::ReparsePoint
    foreach ($folder in 'tests','src') {
        foreach ($file in [IO.Directory]::EnumerateFiles("$Root/$folder",'*',$opts)) {
            if ($file.EndsWith('.wang',[StringComparison]::OrdinalIgnoreCase)) { continue }
            if (!$libraries -and $file -eq [IO.Path]::Combine($Root,'tests','wang.toml')) { continue }
            $dest=[IO.Path]::Combine($Destination,[IO.Path]::GetRelativePath($Root,$file))
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Copy($file,$dest)
        }
    }
    if ($Tests -contains 'SharedLibraries.test.wang') {
        # Include only fixture directories for packages already in the import graph.
        $packages = $files | Where-Object { $_ -like 'packages/*' } | ForEach-Object { $_.Split('/')[1] } | Sort-Object -Unique
        foreach ($package in $packages) {
            foreach ($folder in 'tests/resources','src/resources','resources') {
                $source = Join-Path $Root "packages/$package/$folder"
                if (![IO.Directory]::Exists($source)) { continue }
                foreach ($item in [IO.Directory]::EnumerateFiles($source, '*', $opts)) {
                    $dest = Join-Path $Destination ([IO.Path]::GetRelativePath($Root, $item))
                    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
                    if (![IO.File]::Exists($dest)) { [IO.File]::Copy($item, $dest) }
                }
            }
        }
    }
    $extras=@{
        'FontHostWiring.test.wang'=@('assets/fonts/NotoSansSC-Regular.ttf')
    }
    if($Tests -contains 'OptionalPackages.test.wang'){
        # These tests inspect the local catalog. Stage only its manifests,
        # declared entry files and explicit presence checks, never demos' assets.
        $catalog=[IO.File]::ReadAllText("$Root/src/tools/OptionalPackages.wang")
        $inputs=@(
            foreach($folder in 'templates/sources/demo2d','templates/sources/demo3d','examples/ChronoArena',
                'examples/optional-gameplay','packages/asset-library/examples/field-guide'){
                "$folder/wang.toml"
                if([IO.File]::Exists("$Root/$folder/wang.lock")){"$folder/wang.lock"}
            }
            foreach($row in [regex]::Matches($catalog,'c\.Local\("[\w_]+","[\w-]+","([\w-]+)","([\w./-]+\.wang)"')){
                $folder="packages/$($row.Groups[1].Value)"
                "$folder/wang.toml"
                $entry=[IO.Path]::GetFullPath("$Root/$folder/$($row.Groups[2].Value)")
                $rel=[IO.Path]::GetRelativePath($Root,$entry).Replace('\','/')
                if($rel -cnotmatch '^(src|packages)/'){throw 'Unexpected local package entry'}
                $rel
            }
            'packages/wang-gltf/src/SkinPose.wang','src/render/SkinUpload.wang','src/render/SkinBatches.wang',
            'src/render/RealtimeGi.wang','src/render/RealtimeGiMesh.wang','src/render/RealtimeGiScene.wang','src/render/MeshIndex.wang',
            'src/graphics/RealtimeGiGL.wang','src/graphics/DesktopGL.wang','packages/BlackEngine-RenderGraph/src/BackBufferGL.wang',
            'src/core/Image.wang','src/core/Bmath.wang','src/core/Scene.wang'
        )
        $extras['OptionalPackages.test.wang']=@($inputs|Where-Object {$files.Add($_)})
    }
    foreach ($test in $Tests) {
        $leaf=[IO.Path]::GetFileName($test)
        if (!$extras.ContainsKey($leaf)) { continue }
        foreach ($path in $extras[$leaf]) {
            $source=[IO.Path]::Combine($Root,$path)
            $item=Get-Item -LiteralPath $source -Force -ErrorAction Stop
            if ($item.PSIsContainer -or $item.LinkType -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Unsafe focused test input: $path"
            }
            $dest=[IO.Path]::Combine($Destination,$path)
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Copy($source,$dest)
        }
    }
}

function Get-BeEnginePlan([string]$Root,[string[]]$Paths) {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    if (!$Paths.Count) {
        . "$PSScriptRoot/sync-main.ps1"
        $git=Get-BeSyncGit
        Push-Location $Root
        try {
            $Paths=@(foreach ($argsList in @(
                @('diff','--name-only','--no-renames','HEAD','--','src','tests'),
                @('ls-files','--others','--exclude-standard','--','src','tests')
            )) {
                (Invoke-BeSyncTool $git $argsList) -split '\r?\n' | Where-Object { $_ -cmatch '\.wang$' }
            })
        } finally { Pop-Location }
    }
    $changes=@($Paths | ForEach-Object {
        $path=$_.Replace('\','/') -replace '^\./',''
        if ($path -cnotmatch '^(src|tests)/(?:[\w-]+/)*[\w.-]+\.wang\z') { throw "Invalid engine module: $path" }
        $path
    } | Sort-Object -Unique)
    $reverse=@{}
    if ($changes.Count) {
        $opts=[IO.EnumerationOptions]::new()
        $opts.RecurseSubdirectories=$true
        $opts.IgnoreInaccessible=$false
        $opts.AttributesToSkip=[IO.FileAttributes]::ReparsePoint
        foreach ($folder in 'src','tests') {
            foreach ($file in [IO.Directory]::EnumerateFiles("$Root/$folder",'*.wang',$opts)) {
                $path=[IO.Path]::GetRelativePath($Root,$file).Replace('\','/')
                foreach ($dep in Get-BeImports $Root $path) {
                    if (!$reverse.ContainsKey($dep)) { $reverse[$dep]=[Collections.Generic.List[string]]::new() }
                    $reverse[$dep].Add($path)
                }
            }
        }
    }
    $targets=@{}
    $missing=@(foreach ($changed in $changes) {
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $queue=[Collections.Generic.Queue[string]]::new()
        $queue.Enqueue($changed)
        $found=$false
        while ($queue.Count) {
            $path=$queue.Dequeue()
            if (!$seen.Add($path)) { continue }
            if ($path.EndsWith('.test.wang') -and [IO.File]::Exists("$Root/$path")) {
                $found=$true
                # FramePool is the only frame animation consumer of ObjectPool.
                # Any independent change to this suite or its renderer wins.
                if ($changed -eq 'src/core/ObjectPool.wang' -and $path -eq 'tests/FrameAnim.test.wang') {
                    if (!$targets.ContainsKey($path)) { $targets[$path]=':frame_pool' }
                } else { $targets[$path]='' }
            }
            foreach ($caller in $reverse[$path]) { $queue.Enqueue($caller) }
        }
        if (!$found) { $changed }
    })
    $tests=@(foreach ($key in ($targets.Keys|Sort-Object)) { $key+$targets[$key] })
    [ordered]@{scope='engine';changed=$changes;tests=$tests;unmatched=$missing;ms=$timer.ElapsedMilliseconds}
}
