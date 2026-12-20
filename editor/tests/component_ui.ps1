#requires -Version 7.7
# HWND-only component actions. -Players compares all exports against a
# separate world-space reference and never installs anything.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$Players)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/component-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Component evidence: $out"
$app="$out/组件 QA"
$scene="$app/assets/main.scene"
$oldProfile=$env:LOCALAPPDATA
$oldWang=$env:WANG_EXE
function ProtectedFiles {
    (Get-ChildItem -File -Force -Recurse -LiteralPath $app | Sort-Object FullName | ForEach-Object {
        if ($_.LinkType) { throw 'Unexpected link in fixture' }
        if ($_.FullName -ne [IO.Path]::GetFullPath($scene)) {
            $_.FullName+':'+(Get-FileHash -LiteralPath $_.FullName).Hash
        }
    }) -join [Environment]::NewLine
}
function Encode($value) { ConvertTo-Json -InputObject $value -Compress -Depth 16 }
function ReadScene { Get-Content -LiteralPath $scene -Raw | ConvertFrom-Json -AsHashtable -DateKind String }
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/ComponentUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected a plain disposable project' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",'component-ui')
    $protected=ProtectedFiles
    $source=ReadScene
    # Equal local poses must not produce equal world transforms.
    $left=[ordered]@{id=901;name='Left';mesh='empty';position=@(-2,0,0);scale=@(1,1,1)}
    $sample=[ordered]@{id=902;name='Sample';parent=901;mesh='cube';rgb='FF9C63';position=@(0,1,0);scale=@(0.5,0.5,0.5);yaw=0.5}
    $right=[ordered]@{id=903;name='Right';mesh='empty';position=@(2,0,0);scale=@(1,2,1)}
    $target=[ordered]@{id=904;name='Receiver';parent=903;mesh='cube';rgb='89A5FC';position=@(0,0.25,0);scale=@(0.25,0.25,0.25);yaw=0.125;active=$true}
    $third=[ordered]@{id=905;name='Accent';mesh='pyramid';rgb='40DBC4';position=@(1,1.5,0);scale=@(0.5,0.5,0.25)}
    $template=$source.nodes
    $source.nodes=@($left,$sample,$right,$target,$third)+$template
    [IO.File]::WriteAllText($scene,(Encode $source))
    $original=(Get-FileHash -LiteralPath $scene).Hash
    $saved=''
    foreach ($mode in 'edit','reopen') {
        $start=[Diagnostics.ProcessStartInfo]::new("$out/bin/BlackEngine-Editor.exe")
        $start.UseShellExecute=$false
        $start.CreateNoWindow=$true
        $start.WindowStyle='Hidden'
        $start.RedirectStandardOutput=$true
        $start.RedirectStandardError=$true
        foreach ($arg in $app,$Engine,$out,$mode) { $start.ArgumentList.Add($arg) }
        $probe=[Diagnostics.Process]::Start($start)
        try {
            $stdout=$probe.StandardOutput.ReadToEndAsync()
            $stderr=$probe.StandardError.ReadToEndAsync()
            if (!$probe.WaitForExit(90000)) {
                $probe.Kill()
                $probe.WaitForExit()
                throw "Component HWND timeout: $mode"
            }
            $log=$stdout.GetAwaiter().GetResult()+$stderr.GetAwaiter().GetResult()
            $log | Tee-Object -FilePath "$out/$mode.log" | Out-Host
            if ($probe.ExitCode -or !$log.Contains("Component HWND PASS $mode")) {
                throw "Native component probe failed ($($probe.ExitCode)): $out/$mode.log"
            }
        } finally { $probe.Dispose() }
        if ((ProtectedFiles) -cne $protected) { throw "Non-scene project change: $mode" }
        $hash=(Get-FileHash -LiteralPath $scene).Hash
        if ($mode -eq 'edit') {
            if ($hash -ceq $original) { throw 'No edit saved' }
            $saved=$hash
        } elseif ($hash -cne $saved) { throw 'Reopen changed saved scene' }
    }
    $target.position=@(0,1,0);$target.scale=@(0.5,0.5,0.5);$target.yaw=0.5
    $target.rgb='FF9C63';$third.rgb='FF9C63'
    if ((Encode (ReadScene)) -cne (Encode $source)) { throw 'Unexpected edits to source scene' }

    # Compare actual scene pixels at the expected world-space center of the
    # receiver. Avoid center handle glyphs, selection labels and cube edges.
    Add-Type -AssemblyName System.Drawing
    $roi=@(Select-String -LiteralPath "$out/edit.log" -Pattern '^ComponentROI (\d+) (\d+)$')
    if ($roi.Count -ne 1) { throw 'Missing component comparison region' }
    $cx=[int]$roi[0].Matches[0].Groups[1].Value
    $cy=[int]$roi[0].Matches[0].Groups[2].Value
    $samples=[ordered]@{}
    foreach ($label in 'initial','folded','transform','placed','scale-zh','incompatible','mixed','filtered','saved','reopen') {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
            if ($label -in 'initial','placed','saved','reopen') {
                $pixels=foreach ($dx in 2..4) {
                    foreach ($dy in 3..5) { ($bmp.GetPixel($cx+$dx,$cy-$dy).ToArgb() -band 0xffffff).ToString('x6') }
                }
                $samples[$label]=$pixels -join ','
            }
        } finally { $bmp.Dispose() }
    }
    $samples | ConvertTo-Json | Set-Content -LiteralPath "$out/pixels.json"
    if ($samples.initial -ceq $samples.placed -or $samples.placed -ceq $samples.saved -or $samples.saved -cne $samples.reopen) {
        throw 'Expected new geometry, changed material and matching reopen pixels'
    }
    'PASS: local pose, material, independent transforms, GPU changes and source isolation'
    if ($Players) {
        $env:LOCALAPPDATA=$oldProfile
        # Independently flatten the expected scene, never the edited file.
        $sample.Remove('parent');$sample.position=@(-2,1,0)
        $target.Remove('parent');$target.position=@(2,2,0);$target.scale=@(0.5,1,0.5)
        $source.nodes=@($sample,$target,$third)+$template
        Copy-Item -Recurse -LiteralPath "$app/assets/models" -Destination "$out/models"
        [IO.File]::WriteAllText("$out/world.scene",(Encode $source))
        $plan=& "$Engine/tools/project-graph.ps1" -Project $app
        & "$Engine/tools/cook-scene.ps1" -Scene "$out/world.scene" -Tint $plan.MainTint -OutFile "$out/world.bemesh"
        $expected=(Get-FileHash -LiteralPath "$out/world.bemesh").Hash
        $report=& "$PSScriptRoot/authored-players.ps1" -Engine $Engine -Project $app -Evidence $out
        $report|ConvertTo-Json|Set-Content -LiteralPath "$out/players.json"
        if ($report.copies -ne 4 -or $report.format -cne 'BE2' -or $report.sha256 -cne $expected) {
            throw "Player geometry differs from reference $expected"
        }
        if ((ProtectedFiles) -cne $protected -or (Get-FileHash -LiteralPath $scene).Hash -cne $saved) {
            throw 'Packaging modified the source project'
        }
        "PASS: four exports match independent world-space BE2 $expected"
    }
} finally {
    Pop-Location
    $env:LOCALAPPDATA=$oldProfile
    $env:WANG_EXE=$oldWang
}
