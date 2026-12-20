#requires -Version 7.7
param([switch]$TargetsOnly,[switch]$Export,[switch]$Arcade,[string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$AllowForeground)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/damage-ui-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/Damage QA"
"Damage evidence: $out"
function ProjectSnapshot {
    # Include relative paths as well as content: a stray preference file,
    # renamed asset or a newly created directory must also fail the check.
    Get-ChildItem -LiteralPath $project -Force -Recurse | Sort-Object FullName | ForEach-Object {
        if ([IO.Path]::GetRelativePath($project,$_.FullName).Split([IO.Path]::DirectorySeparatorChar)[0] -eq 'build') { return }
        if ($_.LinkType) { throw "Unexpected project link: $($_.FullName)" }
        $name=[IO.Path]::GetRelativePath($project,$_.FullName)
        if ($name.Replace("\","/") -eq "assets/damage.prefab") {return};if ($_.PSIsContainer) { "D $name" }
        else { "F $name $((Get-FileHash -LiteralPath $_.FullName).Hash)" }
    }
}
$previous=$env:LOCALAPPDATA
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/DamageUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/new-damage-game.ps1" -Project $project -Arcade:$Arcade
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    Copy-Item -LiteralPath "$project/src/BMFontComp233.wang" -Destination "$project/src/Custom.wang"
    $before=@(ProjectSnapshot)
    $mode=if($Export){'export'}else{'ui'}
    $pass='Damage HWND PASS'
    $source='Custom.wang'
    if($TargetsOnly){$mode='targets';$pass='Mini targets PASS';$Export=$true;$source='BMFontComp233.wang'}
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out $mode | Tee-Object -FilePath "$out/ui.log" | Out-Host
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/ui.log" -SimpleMatch $pass)) { throw "Damage probe failed: $out" }
    if (Compare-Object $before @(ProjectSnapshot)) {throw "Unexpected project changes"}
    $binding=& "$Engine/tools/stage-damage-prefab.ps1" -Project $project -SourceDirectory "$project/src"
    if (!$binding.Contains($source)) {throw "Script not staged"}
    Add-Type -AssemblyName System.Drawing
    if (!$binding.Contains('component.configure(pool, 4, 150)')) {throw 'Missing saved wave tween in player binding'}
    $poses=@{}
    foreach($style in 'rise','punch','arc','bounce','wave','shake','burst'){
        $bmp=[Drawing.Bitmap]::new("$out/pose-$style.bmp")
        try {
            if($bmp.Width -ne 1920 -or $bmp.Height -ne 1080){throw 'Expected Full HD readback'}
            $bmp.Save("$out/pose-$style.png",[Drawing.Imaging.ImageFormat]::Png)
            $points=[Collections.Generic.List[int]]::new()
            for($y=720;$y -lt 942;$y++){
                for($x=1590;$x -lt 1905;$x++){
                    $c=$bmp.GetPixel($x,$y)
                    if($c.R -gt 165 -and $c.G -gt 120 -and $c.B -lt 130){$points.Add($y*1920+$x)}
                }
            }
            if ($points.Count -lt 55) {throw "Missing gold preview: $style ($($points.Count))"}
            $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::ASCII.GetBytes(($points -join ','))))
            if ($poses.ContainsKey($digest)) {throw "Identical preview: $style, $($poses[$digest])"}
            $poses[$digest]=$style
        } finally {$bmp.Dispose()}
    }
    $poses | ConvertTo-Json | Set-Content "$out/poses.json"
    foreach($name in 'damage','wechat','douyin'){
        $bmp=[Drawing.Bitmap]::new("$out/$name.bmp")
        try {
            if($bmp.Width -ne 1920 -or $bmp.Height -ne 1080){throw 'Expected Full HD readback'}
            $bmp.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
        } finally {$bmp.Dispose()}
        if($Export -and $name -ne 'damage'){
            $folder=@(Get-ChildItem "$project/build" -Directory -Filter "$name-*")
            if($folder.Count -ne 1){throw "Missing $name package"}
            $probe=& node "$Engine/minigame/package.mjs" --inspect $folder[0].FullName $name
            if($LASTEXITCODE -or ($probe | ConvertFrom-Json).backend -cne 'webgpu'){throw "Expected $name WebGPU export"}
            foreach($file in 'game.js','game.json','project.config.json','webgpu.js','assets/sprites.bin'){
                if(!(Test-Path -LiteralPath (Join-Path $folder[0].FullName $file))){throw "Missing $file"}
            }
        }
    }
} finally {Pop-Location; $env:LOCALAPPDATA=$previous}
