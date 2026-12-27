#requires -Version 7.5
param([Parameter(Mandatory)][string]$Project,[switch]$NoLaunch,
      [switch]$ReportPlayer,
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='d3d12',
      [ValidateSet('default','disabled','low','medium','high')][string]$StripLevel='default')
$ErrorActionPreference='Stop'
$moduleOptions=@{}
if ($PSBoundParameters.ContainsKey('StripLevel')) {
    if (!$NoLaunch) { throw 'StripLevel requires a build without launching the preview' }
    $moduleOptions.StripLevel=$StripLevel
}
$GraphicsBackend=$GraphicsBackend.ToLowerInvariant()
. "$PSScriptRoot/preview-backend.ps1"
$folder=Get-Item -LiteralPath $Project -Force
if (!$IsWindows -or !$folder.PSIsContainer -or $folder.LinkType) { throw 'Expected a local Windows project directory' }
$Project=$folder.FullName
$build="$Project/build"
foreach ($path in $build,"$build/player","$build/native-windows","$build/native-windows/evidence") {
    if ([IO.Path]::Exists($path) -and ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing linked preview folder: $path"
    }
    [void][IO.Directory]::CreateDirectory($path)
}
$temp=[IO.Directory]::CreateDirectory("$build/preview-$([guid]::NewGuid().ToString('N'))").FullName
$game=[IO.Path]::GetFullPath("$build/player/Game.exe")
$link=[IO.Path]::GetFullPath("$build/Play Game.lnk")
try {
    $id=(& "$PSScriptRoot/../player-identity.ps1" -Project $Project -RequireGraph).applicationId
    "graphics=$GraphicsBackend"
    # Never follow old output links when writing an EXE, installer or LNK.
    & "$PSScriptRoot/../player.ps1" windows -Project $Project -OutDir $temp -GraphicsBackend $GraphicsBackend @moduleOptions
    if ($LASTEXITCODE -or ![IO.File]::Exists("$temp/evidence/game.json")) { throw 'Windows game verification failed' }
    $shell=New-Object -ComObject WScript.Shell
    $shortcut=$shell.CreateShortcut("$temp/Play Game.lnk")
    $shortcut.TargetPath=$game
    $shortcut.WorkingDirectory=[IO.Path]::GetDirectoryName($game)
    $shortcut.Arguments='--preview'
    $shortcut.IconLocation="$game,0"
    $shortcut.Save()
    $check=$shell.CreateShortcut("$temp/Play Game.lnk")
    if ($check.TargetPath -ne $game -or $check.Arguments -cne '--preview') { throw 'Preview shortcut verification failed' }
    [IO.File]::Copy("$temp/BlackEnginePlayer.exe","$temp/Game.exe")
    $stream=[IO.File]::OpenRead("$temp/Game.exe")
    try { Assert-PreviewBackend -Stream $stream -GraphicsBackend $GraphicsBackend }
    finally { $stream.Dispose() }
    $proof='BEPROFILES1:'+(Get-FileHash -LiteralPath "$temp/Game.exe").Hash.ToLowerInvariant()+':'+$id
    [IO.File]::WriteAllText("$temp/Game.profiles",$proof)
    # One writer for the fixed shortcut path and all companion evidence.
    $guard="$build/player/preview.lock"
    if ([IO.Path]::Exists($guard) -and ([IO.File]::GetAttributes($guard) -band [IO.FileAttributes]::ReparsePoint)) { throw 'Linked preview lock' }
    $writer=[IO.File]::Open($guard,'OpenOrCreate','ReadWrite','None')
    try {
        [IO.File]::Move("$temp/Game.exe",$game,$true)
        [IO.File]::Move("$temp/Game.profiles","$build/player/Game.profiles",$true)
        if ((& "$PSScriptRoot/check-profiles.ps1" -Project $Project -GraphicsBackend $GraphicsBackend) -cne $id) { throw 'Unexpected player identity' }
        [IO.File]::Move("$temp/Play Game.lnk",$link,$true)
        foreach ($file in Get-ChildItem -LiteralPath $temp -File) {
            [IO.File]::Move($file.FullName,"$build/native-windows/$($file.Name)",$true)
        }
        foreach ($file in Get-ChildItem -LiteralPath "$temp/evidence" -File) {
            [IO.File]::Move($file.FullName,"$build/native-windows/evidence/$($file.Name)",$true)
        }
        "Game=$game shortcut=$link evidence=$build/native-windows/evidence/game.json"
        if (!$NoLaunch) {
            $start=[Diagnostics.ProcessStartInfo]::new($game,'--preview')
            $start.WorkingDirectory=[IO.Path]::GetDirectoryName($game)
            $start.UseShellExecute=$false
            $process=[Diagnostics.Process]::Start($start)
            if ($ReportPlayer) { "editor-play-pid=$($process.Id)" }
        }
    } finally { $writer.Dispose() }
} finally {
    $actual=Get-Item -LiteralPath $temp -Force
    if (!$actual.LinkType -and $actual.Name -cmatch '^preview-[0-9a-f]{32}$' -and
        $actual.Parent.FullName -eq [IO.Path]::GetFullPath($build)) {
        Remove-Item -LiteralPath $actual.FullName -Recurse -Force
    }
}
if (!$NoLaunch) {
    try {
        $process.WaitForExit()
        if ($process.ExitCode) { throw "Game exited with status $($process.ExitCode)" }
    } finally { $process.Dispose() }
}
