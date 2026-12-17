#requires -Version 7.5
# Open real workspace HWNDs sequentially. No install, no shared Editor settings,
# no system keyboard injection; tests/ui.wang posts only to its own window.
param([switch]$Baseline,[string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../../BlackEngine")
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
if (!$Wang) { $Wang="$root/../wang/target/release/wang.exe" }
$Wang=(Get-Item -LiteralPath $Wang).FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
$base=[IO.Directory]::CreateDirectory("$root/build/code-live-$([guid]::NewGuid().ToString('N'))").FullName
"Editor Code Live evidence: $base"
$oldWang=$env:WANG_EXE
$oldProfile=$env:LOCALAPPDATA
function Snapshot([string]$Path) {
    Get-ChildItem -LiteralPath $Path -Recurse -Force | Sort-Object FullName | ForEach-Object {
        if ($_.LinkType) { throw "Unexpected link in disposable fixture: $($_.FullName)" }
        $name=[IO.Path]::GetRelativePath($Path,$_.FullName)
        if ($_.PSIsContainer) { "D $name" }
        else { "F $name $((Get-FileHash -LiteralPath $_.FullName).Hash)" }
    }
}
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    & $Wang build-bin tests/ui.wang --backend native --no-plugins -o "$base/bin"
    if ($LASTEXITCODE) { throw 'Failed to build native Editor probe' }
    Copy-Item -LiteralPath "$root/../wang-gui/fonts/private" -Destination "$base/bin/fonts" -Recurse
    Add-Type -AssemblyName System.Drawing
    foreach ($template in 'demo3d','demo2d') {
        $out=[IO.Directory]::CreateDirectory("$base/$template").FullName
        $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
        $project="$out/星海 Game"
        $arguments=@($project,$Engine,$out,'code')
        $images=@('trust','code')
        if ($Baseline) {
            & "$Engine/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project
        } else {
            & "$Engine/tools/new-framework-game.ps1" -Template $template -Project $project
            $arguments+='framework'
            $images+='refusal','recovery'
        }
        if ($LASTEXITCODE) { throw 'Failed to create Code Live project' }
        [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
        $before=@(Snapshot $project)
        $log="$out/events.log"
        & "$base/bin/BlackEngine-Editor.exe" @arguments | Tee-Object -FilePath $log
        if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch 'Editor smoke PASS')) {
            throw "Incomplete Code Live session: $log"
        }
        if (Compare-Object $before @(Snapshot $project) -CaseSensitive) { throw "Project not restored: $project" }
        $receipts=@(Select-String -LiteralPath $log -Pattern '^Console PID (\d+) code-(accepted|failed)=(\d+) ')
        $ids=@($receipts | ForEach-Object { $_.Matches[0].Groups[1].Value } | Select-Object -Unique)
        $changes=($receipts | ForEach-Object { $_.Matches[0].Groups[2].Value + $_.Matches[0].Groups[3].Value }) -join ','
        $expected=$Baseline ? 'accepted1' : 'accepted1,failed2,accepted3'
        if ($ids.Count -ne 1 -or $changes -cne $expected) { throw "Invalid receipts for $template in $log" }
        if (!$Baseline) {
            if (!(Select-String -LiteralPath $log -SimpleMatch "Framework Code Live PASS $template")) { throw "Missing framework test: $log" }
            $digest=(Select-String -LiteralPath $log -Pattern "^code-watch pid=$($ids[0]) digest=([0-9a-f]{64})$" | Select-Object -First 1).Matches[0].Groups[1].Value
            if ($receipts[0].Line.EndsWith($digest) -or !$receipts[-1].Line.EndsWith($digest)) { throw "Unexpected digest: $log" }
        }
        foreach ($image in $images) {
            $bmp=[Drawing.Bitmap]::new("$out/$image.bmp")
            try { $bmp.Save("$out/$image.png",[Drawing.Imaging.ImageFormat]::Png) } finally { $bmp.Dispose() }
        }
        [ordered]@{template=$template;framework=!$Baseline;pid=[int]$ids[0];restored=$true;receipts=$receipts.Line} |
            ConvertTo-Json | Set-Content -LiteralPath "$out/summary.json"
        "PASS $template PID=$($ids[0]) restored all project files; receipts=$changes"
    }
} finally { $env:LOCALAPPDATA=$oldProfile; $env:WANG_EXE=$oldWang; Pop-Location }
