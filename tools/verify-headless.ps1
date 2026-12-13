#requires -Version 7.5
# No editor, player, HWND probe, project generation or installation.
param([switch]$Full,[string]$Wang=$env:WANG_EXE)

$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
$out=Join-Path $root "build/headless-$([guid]::NewGuid().ToString('N'))"
$report=[ordered]@{ok=$false;full=[bool]$Full;files=0;interpreter=0;native=0;skipped=0;failed=0;unsupported=0;logs=$out}

# Reviewed test entry points. Adding a test to the directory is not approval
# to execute it unattended. GUI probes are never selected by this command.
$approved=@"
active_geometry active_structure active_view ancestry asset-icons batch_edit branch_clipboard branch_structure
browser component_menu component_values console_interactions console damage_prefab damage_preview desktop_targets
document empty_structure empty_view game_aspects game_frames group_drag group_mask hierarchy-rows identity
inspector_rules inspector-search journal keyboard_bindings layouts lens linked_debug local marquee material_catalog
material_values move_handles network-duo pad_data pad_editor parent_data parent_snap particle_preview particles
perf_stream perspective_lenses play_reload piercing plane_handles post_settings rig_panel rig_stage row_drag row_edits scene
script_ide selection shot_gizmo shot snap_panel snapping_handles snapping structure surface_assets toolbar visibility
"@ -split '\s+'

function Run-Unit([string]$target,[string]$backend) {
    $si=[Diagnostics.ProcessStartInfo]::new($Wang)
    $si.WorkingDirectory=$root
    $si.UseShellExecute=$false
    $si.CreateNoWindow=$true
    $si.WindowStyle='Hidden'
    $si.RedirectStandardOutput=$true
    $si.RedirectStandardError=$true
    $si.Environment['LOCALAPPDATA']="$out/profile"
    foreach($arg in 'test',$target,'--strict','-j','4'){ $si.ArgumentList.Add($arg) }
    if($backend -eq 'native'){ $si.ArgumentList.Add('--native') }
    $proc=[Diagnostics.Process]::Start($si)
    try {
        $stdout=$proc.StandardOutput.ReadToEndAsync()
        $stderr=$proc.StandardError.ReadToEndAsync()
        $proc.WaitForExit()
        $text=$stdout.GetAwaiter().GetResult()
        $log="$out/$backend.log"
        Add-Content -LiteralPath $log -Value "[$target] exit=$($proc.ExitCode)"
        Add-Content -LiteralPath $log -Value $text
        Add-Content -LiteralPath $log -Value $stderr.GetAwaiter().GetResult()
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
        if($proc.ExitCode -or [int]$Matches[1] -eq 0 -or $report.failed -or $report.skipped -or $report.unsupported){
            throw "Incomplete $backend run: $target"
        }
    } finally { $proc.Dispose() }
}

try {
    [void][IO.Directory]::CreateDirectory("$out/profile")
    if(!$Wang){ $Wang="$root/../wang/target/release/wang.exe" }
    $Wang=(Get-Item -LiteralPath $Wang).FullName
    if((Get-Content -LiteralPath "$root/wang.toml" -Raw) -match '(?m)^\s*\[\s*build\b' -or
        (Test-Path -LiteralPath "$root/tests/wang.toml")){throw 'Review package lifecycle hooks before testing'}
    $targets=@('tests/scene.test.wang','tests/perspective_lenses.test.wang','tests/shot.test.wang')
    $expected=1
    if($Full){
        $targets=@('tests')
        $actual=@(Get-ChildItem -LiteralPath "$root/tests" -File -Force -Recurse -Filter '*.test.wang' |
            ForEach-Object { [IO.Path]::GetRelativePath("$root/tests",$_.FullName) })
        $reviewed=@($approved | ForEach-Object { "$_.test.wang" })
        if(Compare-Object $reviewed $actual -CaseSensitive){throw 'Unit file list changed; review before updating the headless allowlist'}
        $expected=$reviewed.Count
        $entries=$reviewed | ForEach-Object { "tests/$_" }
    }else{ $entries=$targets }
    foreach($file in $entries){
        $entry=Get-Item -LiteralPath "$root/$file"
        if($entry.LinkType -or (Get-Content -LiteralPath $entry.FullName -Raw) -match '(?i)\b(window|maximized_window|open_mode|SetForegroundWindow|CreateWindowExW|SendInput|SetCursorPos)\s*\(|\bPtr\s*\.\s*(Resolve|Call\w*)\b|\bextern\s+"|\bimport\s+"(?!\.\./src/)'){
            throw "Review potentially interactive test: $file"
        }
    }
    $report.files=$entries.Count
    foreach($target in $targets){
        Run-Unit $target interpreter
        Run-Unit $target native
        if($report.interpreter -ne $report.native){throw "Different backend counts: $target"}
    }
    $report.ok=$true
} catch { $report.error=$_.Exception.Message }
$report | ConvertTo-Json -Compress
if(!$report.ok){ exit 1 }
