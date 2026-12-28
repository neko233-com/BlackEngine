#requires -Version 7.7
# No editor, player, HWND probe, project generation or installation.
param([switch]$Full,[string]$Wang=$env:WANG_EXE,[string]$Only)

$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$timer=[Diagnostics.Stopwatch]::StartNew()
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
$out=Join-Path $root "build/headless-$([guid]::NewGuid().ToString('N'))"
$report=[ordered]@{ok=$false;full=[bool]$Full;files=0;interpreter=0;native=0;skipped=0;failed=0;unsupported=0;logs=$out}

# Reviewed test entry points. Adding a test to the directory is not approval
# to execute it unattended. GUI probes are never selected by this command.
$approved=@"
quick_keys asset_guid asset_index asset_index_stress import_queue library_index active_geometry active_structure active_view agentedit ancestry asset-icons audio_peaks audio_player audio_range audio_snapshot batch_edit branch_clipboard branch_structure
browser canvas_draft canvas_geometry cinematic_panel component_menu component_order component_values console_interactions console console_float damage_prefab damage_preview desktop_targets
docktree dock_options dock_guides tab_strip document project_history empty_structure empty_view fbx_preview_panel game_aspects game_frames git_window group_drag group_mask hierarchy-rows identity
inspector_rules inspector-search installed_startup journal keyboard_bindings layouts layout_history layout_preview lens linked_debug live_preview local marquee material_catalog
material_values mesh_data mesh_motion mesh_obj mesh_raster move_handles network-duo pad_data pad_editor parent_data parent_snap particle_preview particles
perf_stream perspective_lenses play_reload play_session piercing plane_handles post_settings rig_panel rig_stage row_drag row_edits scene
annotated_settings annotated_inspector extension_watch project_extensions preview_commands extension_settings editor_guide inspector_preview play_rate project_preferences recording code_window script_ide selection shot_gizmo shot snap_panel snapping_handles snapping structure stylesheet rounded_box flex grid_layout panel_manifest panel_draft panel_viewport project_board surface_assets toolbar visibility cdn_server
"@ -split '\s+'

function Run-Unit([string]$target,[string]$backend,[string]$nameFilter) {
    $arguments=@('test',$target)
    if($nameFilter){$arguments+=$nameFilter}
    $arguments+=@('--strict','--quiet','-j','4')
    if($backend -eq 'native'){ $arguments+='--native' }
    $previous=$env:LOCALAPPDATA
    Push-Location -LiteralPath $root
    try {
        $env:LOCALAPPDATA="$out/profile"
        $log="$out/$backend.log"
        Add-Content -LiteralPath $log -Value "[$target $nameFilter]"
        $text=(Invoke-BeProcess $Wang $arguments 900 | Tee-Object -FilePath $log -Append) -join [Environment]::NewLine
        if($backend -eq 'native'){
            if($text -notmatch '(?m)^native: (\d+) passed, (\d+) failed, (\d+) unsupported, (\d+) file\(s\)\s*\z'){
                throw "Missing native result: $target"
            }
            $report.native+=[int]$Matches[1]
            $report.failed+=[int]$Matches[2]
            $report.unsupported+=[int]$Matches[3]
            if([int]$Matches[4] -ne $expected){throw "Incomplete native discovery: $target"}
        }else{
            if($text -notmatch '(?m)^result: (\d+) passed, (\d+) skipped, (\d+) failed, (\d+) total\s*\z'){
                throw "Missing interpreter result: $target"
            }
            $report.interpreter+=[int]$Matches[1]
            $report.skipped+=[int]$Matches[2]
            $report.failed+=[int]$Matches[3]
            if($Matches[1] -ne $Matches[4]){throw "Incomplete interpreter result: $target"}
        }
        if([int]$Matches[1] -eq 0 -or $report.failed -or $report.skipped -or $report.unsupported){
            throw "Incomplete $backend run: $target"
        }
    } finally {
        $env:LOCALAPPDATA=$previous
        Pop-Location
    }
}

try {
    $filters=@{}
    # Test files are PascalCase since the engine rename; approved tokens stay
    # lowercase so lookups map to the real file casing instead of guessing.
    function Get-UnitKey([string]$value){return ($value.ToLowerInvariant() -replace '[-_]','')}
    $unitFiles=@{}
    Get-ChildItem -LiteralPath "$root/tests" -File -Force -Recurse -Filter '*.test.wang' | ForEach-Object {
        $unitFiles[(Get-UnitKey ($_.Name -replace '\.test\.wang$',''))]=[IO.Path]::GetRelativePath("$root/tests",$_.FullName)
    }
    $targets=@('tests/Scene.test.wang','tests/PerspectiveLenses.test.wang','tests/Shot.test.wang')
    if($PSBoundParameters.ContainsKey('Only')){
        if($Full){throw 'Choose -Only or -Full'}
        $targets=@(foreach($selector in $Only.Split(',')){
            if($selector -cnotmatch '\A([A-Za-z0-9_-]+)(?::([A-Za-z0-9_]+))?\z'){
                throw "Expected reviewed unit or unit:filter, got '$selector'"
            }
            $token=$Matches[1];$filter=[string]$Matches[2]
            if($token -cnotin $approved){throw "Expected reviewed unit or unit:filter, got '$selector'"}
            $name=Get-UnitKey $token
            if(!$unitFiles.ContainsKey($name)){throw "Missing reviewed unit: $token"}
            $path="tests/$($unitFiles[$name])"
            if($filters.ContainsKey($path)){throw "Duplicate unit: $path"}
            $filters[$path]=$filter
            $path
        })
        if($targets.Count -gt 16){throw 'Choose up to 16 related editor units'}
        $report.only=$Only
        $report.logs=''
    }
    if((Get-Content -LiteralPath "$root/wang.toml" -Raw) -match '(?m)^\s*\[\s*build\b' -or
        (Test-Path -LiteralPath "$root/tests/wang.toml")){throw 'Review package lifecycle hooks before testing'}
    $expected=1
    if($Full){
        $targets=@('tests')
        $actual=@(Get-ChildItem -LiteralPath "$root/tests" -File -Force -Recurse -Filter '*.test.wang' |
            ForEach-Object { [IO.Path]::GetRelativePath("$root/tests",$_.FullName) })
        $reviewed=@($approved | ForEach-Object { Get-UnitKey $_ })
        $actualLower=@($actual | ForEach-Object { Get-UnitKey ($_ -replace '\.test\.wang$','') })
        if(Compare-Object $reviewed $actualLower -CaseSensitive){throw 'Unit file list changed; review before updating the headless allowlist'}
        $expected=$reviewed.Count
        $entries=@($actual | ForEach-Object { "tests/$_" })
    }else{ $entries=$targets }
    foreach($file in $entries){
        $entry=Get-Item -LiteralPath "$root/$file"
        # Shared fixtures and data-only engine modules used by headless editor tests.
        if($entry.LinkType -or (Get-Content -LiteralPath $entry.FullName -Raw) -match '(?i)\b(window|maximized_window|open_mode|SetForegroundWindow|CreateWindowExW|SendInput|SetCursorPos)\s*\(|\bPtr\s*\.\s*(Resolve|Call\w*)\b|\bextern\s+"|\bimport\s+"(?!\.\./src/|\.\./\.\./(?:tests/FbxPreviewFixture|src/core/Image|src/render/(?:PostVolume|CinematicTimeline)|src/game/CinematicDirector)\.wang")'){
            throw "Review potentially interactive test: $file"
        }
    }
    $report.files=$entries.Count
    . "$PSScriptRoot/resolve-compiler.ps1"
    $Wang=Resolve-EditorCompiler $Wang
    if($Only){
        . "$PSScriptRoot/../../scripts/test-focused.ps1"
        $cases=[ordered]@{}
        foreach($target in $targets){$cases[$target.Substring(6)]=$filters[$target]}
        $previous=$env:LOCALAPPDATA
        $run=New-BeRunCache
        try{
            $env:LOCALAPPDATA=$run.FullName
            Push-Location -LiteralPath $root
            try{
                $result=Invoke-BeFocusedSuite $Wang $cases 4 900 $timer | ConvertFrom-Json
                $report.interpreter=$result.vm
                $report.native=$result.native
                $report.prepareMs=$result.prepareMs
                $report.runMs=$result.runMs
            }finally{Pop-Location}
        }finally{
            $env:LOCALAPPDATA=$previous
            Close-BeRunCache $run
        }
    }else{
        [void][IO.Directory]::CreateDirectory("$out/profile")
        foreach($target in $targets){
            Run-Unit $target interpreter ''
            Run-Unit $target native ''
            if($report.interpreter -ne $report.native){throw "Different backend counts: $target"}
        }
    }
    $report.ok=$true
} catch { $report.error=$_.Exception.Message }
$report.ms=$timer.ElapsedMilliseconds
$report | ConvertTo-Json -Compress
if(!$report.ok){ exit 1 }
