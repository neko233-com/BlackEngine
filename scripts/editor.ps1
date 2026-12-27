#requires -Version 7.5
param([Parameter(Position=0)][string]$Project=$env:BLACKENGINE_PROJECT,[string[]]$HeadlessArgs=@())
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
if ($Project -ceq 'log') {
    # No project, compiler, Editor process or remote build service needed.
    $limits=@{'--tail'=200;'--skip'=10000;'--archive'=7}
    $opts=@{'--tail'=20;'--skip'=0;'--archive'=0}
    $usage='Usage: be editor log [--tail 1..200] [--skip 0..10000] [--archive 1..7]'
    for ($i=0;$i -lt $HeadlessArgs.Count;$i+=2) {
        $key=$HeadlessArgs[$i]
        if ($key -cnotin $limits.Keys -or $i+1 -ge $HeadlessArgs.Count -or
            $HeadlessArgs[$i+1] -cnotmatch '\A[0-9]{1,5}\z') {throw $usage}
        $value=[int]$HeadlessArgs[$i+1]
        if ($value -gt $limits[$key] -or (!$value -and $key -cne '--skip')) {throw $usage}
        $opts[$key]=$value
        $limits.Remove($key)
    }
    $tail=$opts['--tail'];$skip=$opts['--skip'];$number=$opts['--archive']
    $leaf=if ($number) {"editor.$number.log"} else {'editor.log'}
    $base=$env:LOCALAPPDATA
    if (!$base -and $IsLinux) {
        $base=if ($env:XDG_STATE_HOME) {$env:XDG_STATE_HOME} else {Join-Path $HOME '.local/state'}
    }
    if (!$base -and !$IsWindows) { $base=Join-Path $HOME 'Library/Application Support' }
    if (!$base -or ![IO.Path]::IsPathFullyQualified($base)) {throw 'Missing local Editor profile root'}
    $path=$base
    foreach ($part in '','BlackEngine','Editor','logs',$leaf) {
        if ($part) { $path=Join-Path $path $part }
        $item=Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        if (!$item) {break}
        if ($item.LinkType -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint -or
            ($part -ceq $leaf -and ($item.PSIsContainer -or (!$IsWindows -and $item.UnixStat.ItemType -ne 'File')))) {
            throw 'Unsafe Editor journal path'
        }
    }
    $rows=@()
    if ($item) {
        # Fixed event lines fit in 96 bytes. Read an extra line to detect
        # older pages and discard a possible partial line at the left edge.
        $file=[IO.File]::Open($path,'Open','Read','ReadWrite, Delete')
        try {
            $size=$file.Length
            $n=[int][Math]::Min($size,[long](96*($tail+$skip+2)))
            $file.Position=$size-$n
            $bytes=[byte[]]::new($n)
            $file.ReadExactly($bytes)
        } finally { $file.Dispose() }
        $text=[Text.Encoding]::ASCII.GetString($bytes)
        if ($size -gt $n) { $text=$text.Substring($text.IndexOf([char]10)+1) }
        $pattern='^(?:\d{4}-\d\d-\d\d \d\d:\d\d:\d\d pid=\d+ )?event=(?:open|close|save|build|play|live|stop|reload|duo|toolbar|import|info|warning|error)$'
        $rows=@($text -split '\r?\n' | Where-Object {$_ -cmatch $pattern})
    }
    $end=[Math]::Max(0,$rows.Count-$skip)
    $start=[Math]::Max(0,$end-$tail)
    $lines=if ($end -gt $start) { $rows[$start..($end-1)] }
    [ordered]@{file=$leaf;lines=@($lines | Where-Object {$_});hasOlder=($start -gt 0)} | ConvertTo-Json -Compress
    return
}
$beRemoteProc=$null
function Stop-BeRemoteBuild {
    if (!$script:beRemoteProc) { return }
    try {
        if (!$script:beRemoteProc.HasExited) {
            $script:beRemoteProc.Kill($true)
            [void]$script:beRemoteProc.WaitForExit(5000)
        }
    } catch {} finally {
        $script:beRemoteProc.Dispose()
        $script:beRemoteProc=$null
    }
}
function Start-BeRemoteBuild {
    if ($script:beRemoteProc) { return }
    $launcher=Join-Path $root 'tools/remote-build.ps1'
    if (!(Test-Path -LiteralPath $launcher -PathType Leaf)) { return }
    $pwsh=Join-Path $PSHOME $(if ($IsWindows) {'pwsh.exe'} else {'pwsh'})
    $logs=Join-Path $root '.wang-tmp'
    [void][IO.Directory]::CreateDirectory($logs)
    $psi=[Diagnostics.ProcessStartInfo]::new($pwsh)
    foreach ($a in '-NoProfile','-NonInteractive','-File',$launcher,'-Mode','serve','-OwnerPid',"$PID") {
        $psi.ArgumentList.Add($a)
    }
    $psi.WorkingDirectory=$root
    $psi.RedirectStandardOutput=$true
    $psi.RedirectStandardError=$true
    $psi.UseShellExecute=$false
    if ($IsWindows) { $psi.CreateNoWindow=$true }
    try {
        $proc=[Diagnostics.Process]::Start($psi)
        $script:beRemoteProc=$proc
        $ready=$proc.StandardOutput.ReadLineAsync()
        $deadline=[DateTime]::UtcNow.AddSeconds(12)
        while ([DateTime]::UtcNow -lt $deadline -and $ready -and !$ready.IsCompleted -and !$proc.HasExited) {
            Start-Sleep -Milliseconds 100
        }
        if ($ready -and $ready.IsCompleted -and $ready.GetAwaiter().GetResult() -like 'Remote build ready:*') {
            # Remote build service is active for this editor session.
        }
    } catch {
        [Console]::Error.WriteLine("Remote build service did not start: $($_.Exception.Message)")
        Stop-BeRemoteBuild
    }
}
function Invoke-BeEditorProc([string]$Exe,[string[]]$CliArgs,[int]$Timeout,[bool]$EditorShell) {
    Start-BeRemoteBuild
    try {
        if ($EditorShell) { Invoke-BeProcess -FilePath $Exe -ArgumentList $CliArgs -TimeoutSeconds $Timeout -SlotWaitSeconds 30 -EditorShell }
        else { Invoke-BeProcess -FilePath $Exe -ArgumentList $CliArgs -TimeoutSeconds $Timeout -SlotWaitSeconds 30 }
    } finally { Stop-BeRemoteBuild }
}
$installed=Get-BeInstalledApp 'editor'
if ($installed -and (!$Project -or $Project -ceq 'startup-check')) {
    $launch=if ($Project) {@('--startup-check')} else {@()}
    $timeout=if ($Project) {90} else {28800}
    Invoke-BeEditorProc $installed.path @($launch) $timeout $true
    return
}
if ($installed -and $Project -ceq 'smoke') {
    # Use the verified, prebuilt editor. The installed tree is read-only.
    . "$PSScriptRoot/bmp.ps1"
    $data=Get-BeInstalledData
    $run=New-BeRunCache
    $prior=$env:LOCALAPPDATA
    try {
        $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$($run.FullName)/profile").FullName
        $folder=Join-Path $run.FullName 'demo3d'
        & "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $folder | Out-Null
        $capture=[IO.Directory]::CreateDirectory("$($run.FullName)/capture").FullName
        Push-Location -LiteralPath $folder
        try { Invoke-BeEditorProc $installed.path @('--engine',$root,'--project',$folder,'--smoke',$capture) 90 $true }
        finally { Pop-Location }
        $frame=Read-BeBmpInfo "$capture/scene.bmp"
        $colors=Get-BeBmpSampleColors $frame 11
        if ($colors -lt 12 -or $frame.Width -lt 1280 -or $frame.Height -lt 720) {throw 'Incomplete installed editor capture'}
        if (!(Convert-BeBmpToPng "$capture/scene.bmp" "$capture/scene.png")) {throw 'Cannot convert editor capture'}
        $target=Join-Path ([IO.Directory]::CreateDirectory("$data/shots").FullName) "editor-$([guid]::NewGuid().ToString('N')).png"
        [IO.File]::Move("$capture/scene.png",$target)
        "Installed Editor $($frame.Width)x$($frame.Height) sampleColors=$colors $target"
    } finally { $env:LOCALAPPDATA=$prior; Close-BeRunCache $run }
    return
}
function Copy-BeSourceEditorFonts([string]$GuiRoot,[string]$Bin) {
    # Both native POSIX backends search next to the executable first.
    $fonts=[IO.Directory]::CreateDirectory((Join-Path $Bin 'fonts'))
    foreach ($name in 'NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf') {
        $source=Resolve-BeRegularFile "fonts/private/$name" $GuiRoot
        if (!$source) {throw "Missing private editor font in locked wang-gui: $name"}
        [IO.File]::Copy($source,(Join-Path $fonts.FullName $name))
    }
}
$sourceWindow=!$installed -and ($IsMacOS -or $IsLinux) -and
    $Project -cnotin 'inspect','preview','patch','check','smoke','build','startup-check'
if ($sourceWindow -or $Project -cin 'inspect','preview','patch','check') {
    $editor=Join-Path $root 'editor'
    if ($Project -ceq 'check') {
        if ($HeadlessArgs.Count) {throw 'Usage: be editor check'}
        if (!(Resolve-BeRegularFile 'src/main.wang' $editor)) {throw 'Checking editor source requires the development sources. Use editor startup-check to check this installation.'}
        $wang=Get-Wang
        . "$root/tools/resolve-gui.ps1"
        $gui=Get-BeGuiRoot -Editor $editor
        $overlay=$null
        $folder=$editor
        if (Get-BeInstalledBundle) {
            . "$root/tools/bootstrap/overlay.ps1"
            $overlay=New-BeGuiOverlay -Root $editor -Project $editor -Entry "$editor/src/main.wang" -Gui $gui
            $folder=$overlay.Project
        }
        try {
            Push-Location -LiteralPath $folder
            try { Invoke-BeProcess $wang @('check','src/main.wang','--ownership') 180 -SlotWaitSeconds 30 }
            finally {Pop-Location}
            if ($overlay) {Assert-BeGuiOverlay $overlay}
        } finally {if ($overlay) {Close-BeGuiOverlay $overlay}}
        return
    }
    if ($sourceWindow) {
        if (!$PSBoundParameters.ContainsKey('Project') -or !$Project -or $HeadlessArgs.Count) {
            throw 'The source editor requires an explicit project directory. Use be editor PROJECT.'
        }
        $folder=Get-Item -LiteralPath $Project
    } else {
        if ($HeadlessArgs.Count -lt 2 -or $HeadlessArgs.Count%2 -ne 0 -or
            $HeadlessArgs[1] -cnotin 'game','scene','player','library','production','agent','studio' -or
            ($Project -ceq 'preview' -and $HeadlessArgs[1] -cnotin 'game','scene','studio') -or
            ($Project -ceq 'patch' -and $HeadlessArgs[1] -cnotin 'game','scene','production','studio')) {
            throw "Usage: be editor $Project PROJECT SECTION [--key value ...]"
        }
        $folder=Get-Item -LiteralPath $HeadlessArgs[0]
    }
    if (!$folder.PSIsContainer -or $folder.LinkType -or
        !(Resolve-BeRegularFile 'blackengine.project.json' $folder.FullName)) {
        throw 'A regular BlackEngine project is required'
    }
    $nativeArgs=@('--engine',$root,'--project',$folder.FullName)
    $timeout=60
    if ($sourceWindow) {
        if ($IsLinux -and (![BitConverter]::IsLittleEndian -or
            [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString() -cnotin 'X64','Arm64')) {
            throw 'The Linux editor requires little-endian x86_64 or arm64 with glibc statx.'
        }
        if ($IsLinux -and !$env:DISPLAY) {
            throw 'platform: backend "X11/GLX" not available in this session: DISPLAY is unset. Use be editor inspect PROJECT game for a headless check.'
        }
        $timeout=28800
    } else {
        $nativeArgs+=@("--$Project",$HeadlessArgs[1])
    }
    for ($i=2;$i -lt $HeadlessArgs.Count;$i+=2) {
        if ($HeadlessArgs[$i] -cnotmatch '^--[a-zA-Z][a-zA-Z0-9_-]*$' -or
            $HeadlessArgs[$i] -in '--engine','--project','--inspect','--preview','--patch','--smoke') {throw 'Unexpected editor argument'}
        $nativeArgs+=@($HeadlessArgs[$i],$HeadlessArgs[$i+1])
    }
    $run=New-BeRunCache
    try {
        if ($installed) {$program=$installed.path}
        else {
            if (!$IsWindows) {
                for ($ancestor=$folder.Parent; $ancestor; $ancestor=$ancestor.Parent) {
                    if ($ancestor.LinkType) {throw 'A regular BlackEngine project is required. Linked ancestors are unsupported.'}
                }
            }
            $wang=Get-Wang
            Push-Location -LiteralPath $editor
            try {
                $build=Invoke-BeBuildBin -Wang $wang -Entry 'src/main.wang' -Root $editor -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
                $program=$build.Exe.FullName
                if ($sourceWindow) {
                    . "$root/tools/resolve-gui.ps1"
                    Copy-BeSourceEditorFonts (Get-BeGuiRoot -Editor $editor) $build.Exe.DirectoryName
                }
            } finally { Pop-Location }
        }
        # A project launch narrows the working directory before Wang opens it.
        # Any externally configured WANG_SANDBOX still applies.
        Push-Location -LiteralPath $folder.FullName
        try { Invoke-BeEditorProc $program $nativeArgs $timeout $true }
        finally { Pop-Location }
    } finally { Close-BeRunCache $run }
    return
}
if ($IsMacOS -and $Project -ceq 'smoke') {
    . "$root/tools/resolve-gui.ps1"
    . "$PSScriptRoot/bmp.ps1"
    $editor=Join-Path $root 'editor'
    $wang=Get-Wang
    $gui=Get-BeGuiRoot -Editor $editor
    $run=New-BeRunCache
    $previous=$env:LOCALAPPDATA
    try {
        $profileRoot=[IO.Directory]::CreateDirectory("$($run.FullName)/profile").FullName
        $env:LOCALAPPDATA=$profileRoot
        $folder=Join-Path $run.FullName 'demo3d'
        & "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $folder | Out-Null
        Push-Location -LiteralPath $editor
        try {
            Invoke-BeProcess $wang @('check','src/main.wang','--ownership') 180 -SlotWaitSeconds 30
            $build=Invoke-BeBuildBin -Wang $wang -Entry 'src/main.wang' -Root $editor -LockedEditor -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
        } finally { Pop-Location }
        Copy-BeSourceEditorFonts $gui $build.Exe.DirectoryName
        $capture=[IO.Directory]::CreateDirectory("$($run.FullName)/capture").FullName
        Push-Location -LiteralPath $folder
        try {
            Invoke-BeEditorProc $build.Exe.FullName @('--engine',$root,'--project',$folder,'--smoke',$capture) 60 $true
        } finally { Pop-Location }
        $frame=Read-BeBmpInfo "$capture/scene.bmp"
        if ($frame.Width -ne 1280 -or $frame.Height -ne 720) { throw 'Expected a native 1280x720 Editor capture' }
        $colors=Get-BeBmpSampleColors $frame 11
        if ($colors -lt 12) { throw 'Blank or incomplete Editor capture' }
        if (!(Convert-BeBmpToPng "$capture/scene.bmp" "$capture/scene.png")) { throw 'Editor PNG conversion failed' }
        $shots=[IO.Directory]::CreateDirectory("$root/build/shots")
        $target=Join-Path $shots.FullName 'editor-macos-demo3d.png'
        [IO.File]::Move("$capture/scene.png",$target,$true)
        "demo3d macOS 1280x720 sampleColors=$colors cacheHit=$($build.Cached) $target"
    } finally { $env:LOCALAPPDATA=$previous; Close-BeRunCache $run }
    return
}
if ($installed -and $Project -cnotin 'build','smoke','check') {
    $folder=Get-Item -LiteralPath $Project -Force
    if (!$folder.PSIsContainer -or $folder.LinkType -or !(Resolve-BeRegularFile 'blackengine.project.json' $folder.FullName)) {
        throw 'A regular BlackEngine project is required'
    }
    Push-Location -LiteralPath $folder.FullName
    try { Invoke-BeEditorProc $installed.path @('--engine',$root,'--project',$folder.FullName) 28800 $true }
    finally { Pop-Location }
    return
}
if (!$IsWindows) { throw 'Use be editor PROJECT or be editor check. Source smoke is available on macOS.' }
$exe="$root/editor/dist/BlackEngine-Editor.exe"
if ([IO.File]::Exists("$root/BlackEngine-Editor.exe")) { $exe="$root/BlackEngine-Editor.exe" }
if ($Project -eq 'build') { & "$root/editor/build.ps1"; return }
if ($Project -eq 'smoke') {
    & "$root/editor/build.ps1"
    Add-Type -AssemblyName System.Drawing
    $run=New-BeRunCache
    try {
        foreach ($id in 'demo2d','demo3d') {
            $path=Join-Path $run.FullName $id
            & "$root/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $path | Out-Null
            $capture=[IO.Directory]::CreateDirectory("$($run.FullName)/capture-$id").FullName
            Invoke-BeEditorProc $exe @('--engine',$root,'--project',$path,'--smoke',$capture) 90 $true
            $bmp=[Drawing.Bitmap]::new("$capture/scene.bmp")
            try {
                if ($bmp.Width -lt 1920 -or $bmp.Height -lt 1080) {
                    throw "Editor capture $($bmp.Width)x$($bmp.Height) below Full HD. Use a larger desktop for visual checks."
                }
                $colors=[Collections.Generic.HashSet[int]]::new()
                for ($x=7; $x -lt $bmp.Width; $x+=23) {
                    for ($y=7; $y -lt $bmp.Height; $y+=23) { [void]$colors.Add($bmp.GetPixel($x,$y).ToArgb()) }
                }
                if ($colors.Count -lt 12) { throw "Blank or incomplete editor frame for $id" }
                $shots=[IO.Directory]::CreateDirectory("$root/build/shots")
                $bmp.Save("$shots/editor-$id.png",[Drawing.Imaging.ImageFormat]::Png)
                "$id smoke passed ($($bmp.Width)x$($bmp.Height)) $shots/editor-$id.png"
            } finally { $bmp.Dispose() }
        }
    } finally { Close-BeRunCache $run }
    return
}
if (!$Project) {
    Add-Type -AssemblyName System.Windows.Forms
    $picker=[Windows.Forms.FolderBrowserDialog]::new()
    try {
        $picker.Description='选择包含 blackengine.project.json 的 2D 或 3D 工程'
        $picker.ShowNewFolderButton=$false
        if ($picker.ShowDialog() -ne 'OK') { return }
        $Project=$picker.SelectedPath
    } finally { $picker.Dispose() }
}
$folder=Get-Item -LiteralPath $Project
if (!$folder.PSIsContainer -or ![IO.File]::Exists("$($folder.FullName)/blackengine.project.json")) {
    throw "Missing blackengine.project.json under $Project"
}
if (![IO.File]::Exists($exe)) { & "$root/editor/build.ps1" }
Invoke-BeEditorProc $exe @('--engine',$root,'--project',$folder.FullName) 28800 $true
