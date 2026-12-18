#requires -Version 7.5
# Rebuild a separate template with one project-side code edit. No changes
# to the current project, pinned demos, player installation or engine.
$ErrorActionPreference='Stop'
$tools=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$root=(Get-Item -LiteralPath "$tools/..").FullName
$project="$root/build/windows/gameplay/variant-$([guid]::NewGuid().ToString('N'))/自定义 3D"
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($project))
& "$tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
$source="$project/src/Demo3d.wang"
$original=[IO.File]::ReadAllText($source)
$edited=$original.Replace('x: 2.2, y: 0.55','x: -2.5, y: 0.55')
if ($edited -ceq $original) { throw 'Template no longer has the reference target' }
[IO.File]::WriteAllText($source,$edited)
& "$tools/templates.ps1" -Action Verify -Project $project
$out="$project/build/native-windows"
$game=[IO.Path]::GetFullPath("$project/build/player/Game.exe")
$shortcut=(New-Object -ComObject WScript.Shell).CreateShortcut("$project/build/Play Game.lnk")
if ($shortcut.TargetPath -ne $game -or $shortcut.Arguments -cne '--preview' -or
    (Get-FileHash -LiteralPath $game).Hash -ne (Get-FileHash -LiteralPath "$out/BlackEnginePlayer.exe").Hash) {
    throw 'Preview shortcut, executable or isolation argument mismatch'
}
$proof=Get-Content -Raw -LiteralPath "$out/evidence/game.json" | ConvertFrom-Json
if ($proof.reference -or $proof.start.targetX -ne -2.5 -or $proof.moved.x -ne 1.92 -or
    $proof.pickup.score -ne 0 -or $proof.pickup.targetYaw -eq 100) {
    throw 'Game did not reflect the changed target'
}
"Project edit: target=$($proof.start.targetX) moved=$($proof.moved.x) pickup=$($proof.pickup.score) readbacks=$($proof.readbacks) evidence=$out/evidence"
