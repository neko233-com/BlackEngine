#requires -Version 7.5
# A new gameplay project and isolated editor profile for each native HWND probe.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../../BlackEngine",[switch]$Sprites,[switch]$Keyboard)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
if (!$Wang) { $Wang="$root/../wang/target/release/wang.exe" }
$Wang=(Get-Item -LiteralPath $Wang).FullName
$device=$Keyboard ? 'Keyboard' : 'Gamepad'
$marker=$Keyboard ? 'keyboard-ui' : 'pad-ui'
$out=[IO.Directory]::CreateDirectory("$root/build/$marker-$([guid]::NewGuid().ToString('N'))").FullName
"${device} evidence: $out"
$app=$Keyboard ? "$out/键盘 QA" : "$out/手柄 QA"
$map="$app/$($device.ToLowerInvariant()).settings.json"
$template=if ($Sprites) { "demo2d" } else { "demo3d" }
$oldProfile=$env:LOCALAPPDATA
$oldWang=$env:WANG_EXE
function ProtectedFiles {
    (Get-ChildItem -File -Force -Recurse -LiteralPath $app | Sort-Object FullName | ForEach-Object {
        if ($_.LinkType) { throw 'Unexpected link in fixture' }
        if ($_.FullName -ne [IO.Path]::GetFullPath($map)) {
            $_.FullName+':'+(Get-FileHash -LiteralPath $_.FullName).Hash
        }
    }) -join [Environment]::NewLine
}
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    & $Wang build-bin tests/pad_ui.wang --backend native --no-plugins -o "$out/bin"
    if ($LASTEXITCODE) { throw "Cannot compile native $device UI test" }
    Copy-Item -Recurse -LiteralPath "$root/../wang-gui/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets","$app/player.settings.json") {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected a plain disposable project' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",$marker)
    $protected=ProtectedFiles
    if (Test-Path -LiteralPath $map) { throw 'Fresh project must have no custom bindings' }
    $identity=& "$Engine/tools/player-identity.ps1" -Project $app
    "Project: $app   ID: $($identity.applicationId)    Template: $template"
    $saved=''
    foreach ($mode in 'edit','reopen') {
        & "$out/bin/BlackEngine-Editor.exe" $app $Engine $out $mode |
            Tee-Object -FilePath "$out/$mode.log" | Where-Object { $_ -notmatch '^event ' }
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$mode.log" -SimpleMatch "$device HWND PASS $mode")) {
            Get-Content -LiteralPath "$out/$mode.log" -Tail 5
            throw "Native $device probe failed ($LASTEXITCODE): $out/$mode.log"
        }
        if ((ProtectedFiles) -cne $protected) { throw "Unexpected project change: $mode" }
        if ($Keyboard) {
            $actual=& "$Engine/tools/keyboard-map.ps1" -Project $app -Sprites:$Sprites
            [int[]]$expected=[int[]]::new(50)
            $expected[3]=2; $expected[9]=1; $expected[10]=18; $expected[17]=8; $expected[21]=4
            $expected[45]=1; $expected[46]=2; $expected[47]=4; $expected[48]=8
            if ($Sprites) {
                $expected[26]=16; $expected[27]=32; $expected[28]=64
                $expected[36]=16; $expected[37]=32; $expected[38]=64
            } else { $expected[4]=32; $expected[16]=16; $expected[49]=64 }
            if (($actual -join ',') -cne ($expected -join ',')) { throw "Unexpected keyboard mapping: $actual" }
            if ([IO.File]::ReadAllText($map) -cne '{"format":"be.keyboard/1","KeyA":0,"KeyJ":1,"KeyK":18}') {
                throw 'Expected compact keyboard overrides only'
            }
        } else {
            $actual=& "$Engine/tools/gamepad-map.ps1" -Project $app
            if (($actual -join ',') -cne '1,2,4,8,0,64,16,32,16,32,0,18,0,0,0,0,0,0') {
                throw "Unexpected gamepad mapping: $actual"
            }
            $doc=Get-Content -Raw -LiteralPath $map | ConvertFrom-Json -AsHashtable
            if (($doc.psbase.Keys | Sort-Object) -join ',' -cne 'east,format,rt,south' -or $doc.format -cne 'be.gamepad/1') {
                throw 'Expected overrides only'
            }
        }
        $hash=(Get-FileHash -LiteralPath $map).Hash
        if ($mode -eq 'edit') { $saved=$hash }
        elseif ($hash -cne $saved) { throw 'Reopen mutated settings' }
    }
    Add-Type -AssemblyName System.Drawing
    $labels=@('defaults','search','blocked','conflict','draft','saved','reopen-zh')
    if ($Keyboard) { $labels+='reserved','swap','numpad-zh' } else { $labels+='rt-zh' }
    foreach ($label in $labels) {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            if ($bmp.Width -ne 1920 -or $bmp.Height -ne 1080) { throw "Truncated settings capture: $label" }
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
        } finally { $bmp.Dispose() }
    }
    "PASS: $template $device save + reopen, engine masks $actual; SHA256 $saved"
} finally {
    Pop-Location
    $env:LOCALAPPDATA=$oldProfile
    $env:WANG_EXE=$oldWang
}
