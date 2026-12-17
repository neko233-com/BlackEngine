#requires -Version 7.5
# Trusted, already compiled game EXE only. --preview redirects its profile to
# the executable folder, so copy just this PE to an isolated evidence directory.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][ValidateSet('d3d12','wgl')][string]$GraphicsBackend
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or [IntPtr]::Size -ne 8) { throw 'Windows x64 is required' }
$source=Get-Item -LiteralPath $Exe
if ($source.Extension -ine '.exe' -or ($source.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'Expected a regular, trusted game executable'
}
$root=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
$dir=[IO.Directory]::CreateDirectory("$root/build/windows/present/$([guid]::NewGuid().ToString('N'))").FullName
"Presentation proof: $dir"
$copy="$dir/BlackEnginePlayer.exe"
$sha=(Get-FileHash -LiteralPath $source.FullName).Hash
[IO.File]::Copy($source.FullName,$copy)
if ((Get-FileHash -LiteralPath $copy).Hash -cne $sha) {throw 'Input EXE changed during copy'}

# Declare only the user32 entry points used by this test in memory. No DLL
# injection, global input, focus automation or desktop pixel capture.
$assembly=[Reflection.Emit.AssemblyBuilder]::DefineDynamicAssembly(
    [Reflection.AssemblyName]::new('BePresent'+[guid]::NewGuid().ToString('N')),'RunAndCollect')
$type=$assembly.DefineDynamicModule('test').DefineType('PlayerHwnd','Public,Sealed,Abstract')
function Add-WinApi([string]$Name,[type]$Result,[type[]]$Arguments) {
    $method=$type.DefinePInvokeMethod($Name,'user32.dll','Public,Static,PinvokeImpl','Standard',
        $Result,$Arguments,'Winapi','Unicode')
    $method.SetImplementationFlags($method.GetMethodImplementationFlags() -bor [Reflection.MethodImplAttributes]::PreserveSig)
}
Add-WinApi FindWindowExW ([IntPtr]) @([IntPtr],[IntPtr],[string],[IntPtr])
Add-WinApi GetWindowThreadProcessId ([int]) @([IntPtr],[IntPtr])
Add-WinApi GetWindowLongPtrW ([IntPtr]) @([IntPtr],[int])
Add-WinApi SetWindowLongPtrW ([IntPtr]) @([IntPtr],[int],[IntPtr])
Add-WinApi GetSystemMetrics ([int]) @([int])
Add-WinApi GetWindowRect ([int]) @([IntPtr],[IntPtr])
Add-WinApi GetClientRect ([int]) @([IntPtr],[IntPtr])
Add-WinApi IsIconic ([int]) @([IntPtr])
Add-WinApi IsWindowVisible ([int]) @([IntPtr])
Add-WinApi SetWindowPos ([int]) @([IntPtr],[IntPtr],[int],[int],[int],[int],[int])
Add-WinApi ShowWindowAsync ([int]) @([IntPtr],[int])
Add-WinApi SendMessageTimeoutW ([IntPtr]) @([IntPtr],[int],[IntPtr],[IntPtr],[int],[int],[IntPtr])
Add-WinApi PostMessageW ([int]) @([IntPtr],[int],[IntPtr],[IntPtr])
Add-WinApi PrintWindow ([int]) @([IntPtr],[IntPtr],[int])
Add-WinApi SetThreadDpiAwarenessContext ([IntPtr]) @([IntPtr])
$api=$type.CreateType()
$zero=[IntPtr]::Zero
$rect=[Runtime.InteropServices.Marshal]::AllocHGlobal(64)
$records=[Collections.Generic.List[object]]::new()
$report=[ordered]@{format='be.present/1';backend=$GraphicsBackend;sha256=$sha;status='failed';steps=$records}

function Owner([IntPtr]$Window) {
    if ($proc.HasExited -or !$api::GetWindowThreadProcessId($Window,$rect)) {return $false}
    return [Runtime.InteropServices.Marshal]::ReadInt32($rect) -eq $proc.Id
}
function Require-Owned {
    if (!(Owner $win)) {throw 'Our game window vanished or changed ownership'}
}
function Find-Game {
    $deadline=[Diagnostics.Stopwatch]::StartNew()
    while ($deadline.ElapsedMilliseconds -lt 10000) {
        if ($proc.HasExited) {throw "Game exited on launch: $($proc.ExitCode)"}
        $candidate=$zero
        do {
            $candidate=$api::FindWindowExW($zero,$candidate,'BlackEnginePlayer',$zero)
            if ($candidate -ne $zero -and (Owner $candidate)) {return $candidate}
        } while ($candidate -ne $zero)
        Start-Sleep -Milliseconds 30
    }
    throw 'Timed out waiting for the child HWND'
}
function Ping {
    Require-Owned
    if (!$api::SendMessageTimeoutW($win,0,$zero,$zero,3,3000,$rect)) {throw 'Child HWND did not respond to WM_NULL'}
}
function Bounds([switch]$Outer) {
    Require-Owned
    $ok=if ($Outer) {$api::GetWindowRect($win,$rect)} else {$api::GetClientRect($win,$rect)}
    if (!$ok) {throw 'Cannot read game rectangle'}
    $v=foreach ($i in 0,4,8,12) {[Runtime.InteropServices.Marshal]::ReadInt32($rect,$i)}
    return @{x=$v[0];y=$v[1];w=($v[2]-$v[0]);h=($v[3]-$v[1])}
}
function Wait-Size([int]$W,[int]$H,[bool]$Minimized) {
    $deadline=[Diagnostics.Stopwatch]::StartNew()
    do {
        Start-Sleep -Milliseconds 40
        Require-Owned
        $client=Bounds
        $state=[bool]$api::IsIconic($win)
        if ($state -eq $Minimized -and $api::IsWindowVisible($win) -and
            ($Minimized -or ($client.w -eq $W -and $client.h -eq $H))) {
            Start-Sleep -Milliseconds 250
            Ping
            return
        }
    } while ($deadline.ElapsedMilliseconds -lt 5000)
    throw "Did not reach client size $W x $H, minimized=$Minimized"
}
function Measure-Window([string]$Tag,[int]$W,[int]$H) {
    Wait-Size $W $H $false
    $client=Bounds
    if ($client.w -ne $W -or $client.h -ne $H -or $api::IsIconic($win)) {throw 'Window dimensions unstable'}
    $step=[ordered]@{name=$Tag;width=$W;height=$H;responsive=$true;pixels='unavailable'}
    $records.Add($step)
    # PrintWindow may not be supported by every compositor/flip model.
    # Never substitute a screen capture or infer painted pixels from the client size.
    Require-Owned
    $worker=Start-ThreadJob -ArgumentList $api,$win,$W,$H,"$dir/$Tag.png",$proc.Id -ScriptBlock {
        param($Api,$Hwnd,$W,$H,$Path,$Expected)
        $ErrorActionPreference='Stop'
        $bmp=[Drawing.Bitmap]::new($W,$H,[Drawing.Imaging.PixelFormat]::Format32bppRgb)
        $mem=[Runtime.InteropServices.Marshal]::AllocHGlobal(8)
        try {
            $g=[Drawing.Graphics]::FromImage($bmp)
            try {
                $dc=$g.GetHdc()
                try {
                    if (!$Api::GetWindowThreadProcessId($Hwnd,$mem) -or [Runtime.InteropServices.Marshal]::ReadInt32($mem) -ne $Expected) {
                        throw 'Window PID changed before capture'
                    }
                    if (!$Api::PrintWindow($Hwnd,$dc,3)) {return 0}
                } finally {$g.ReleaseHdc($dc)}
            } finally {$g.Dispose()}
            $colors=[Collections.Generic.HashSet[int]]::new()
            for ($y=4;$y -lt $H-4;$y+=5) {
                for ($x=4;$x -lt $W-4;$x+=5) {[void]$colors.Add($bmp.GetPixel($x,$y).ToArgb())}
            }
            if ($colors.Count -ge 8) { $bmp.Save($Path,[Drawing.Imaging.ImageFormat]::Png) }
            return $colors.Count
        } finally { $bmp.Dispose();[Runtime.InteropServices.Marshal]::FreeHGlobal($mem) }
    }
    if (!(Wait-Job $worker -Timeout 6)) {throw 'PrintWindow timed out'}
    try { $step.sampledColors=Receive-Job $worker } finally { Remove-Job $worker }
    if ($step.sampledColors -ge 8) {
        $step.pixels='PrintWindow-client'
        $step.pngSha256=(Get-FileHash "$dir/$Tag.png").Hash
    }
}
function Resize-Player([int]$W,[int]$H) {
    $client=Bounds
    $outer=Bounds -Outer
    $pw=$W+$outer.w-$client.w
    $ph=$H+$outer.h-$client.h
    $x=$api::GetSystemMetrics(76)-$pw-1024
    $y=$api::GetSystemMetrics(77)-$ph-1024
    Require-Owned
    # Keep the test window outside the virtual desktop; no activation or z-order change.
    if (!$api::SetWindowPos($win,$zero,$x,$y,$pw,$ph,0x4054)) {throw 'Offscreen resize failed'}
}
$proc=$null
$win=$zero
$dpi=$api::SetThreadDpiAwarenessContext([IntPtr](-2))
try {
    $start=[Diagnostics.ProcessStartInfo]::new($copy)
    $start.WorkingDirectory=$dir
    $start.UseShellExecute=$false
    $start.WindowStyle='Hidden'
    $start.CreateNoWindow=$true
    $start.Environment['LOCALAPPDATA']=$dir
    $start.ArgumentList.Add('--preview')
    $proc=[Diagnostics.Process]::Start($start)
    $report.pid=$proc.Id
    $win=Find-Game
    Ping
    if ($api::IsWindowVisible($win)) {throw 'Expected a hidden launch'}
    $ex=[long]$api::GetWindowLongPtrW($win,-20)
    Require-Owned
    [void]$api::SetWindowLongPtrW($win,-20,[IntPtr]($ex -bor 0x08000080))
    Resize-Player 721 421
    Measure-Window 'landscape' 721 421
    Resize-Player 425 731
    Measure-Window 'portrait' 425 731
    Require-Owned
    [void]$api::ShowWindowAsync($win,7)
    Wait-Size 0 0 $true
    $records.Add([ordered]@{name='minimized';iconic=$true;responsive=$true})
    Require-Owned
    [void]$api::ShowWindowAsync($win,4)
    Measure-Window 'restored' 425 731
    Resize-Player 815 515
    Measure-Window 'final' 815 515
    $proc.Refresh()
    $names=@($proc.Modules | ForEach-Object {$_.ModuleName.ToLowerInvariant()})
    $report.graphicsModules=@($names | Where-Object {$_ -in 'dxgi.dll','d3d12.dll','d3d12core.dll','opengl32.dll','d3dcompiler_47.dll'})
    if ($GraphicsBackend -eq 'd3d12') {
        if ('d3d12.dll' -notin $names -or 'dxgi.dll' -notin $names -or 'opengl32.dll' -in $names) {
            throw "Unexpected D3D12 modules: $($report.graphicsModules)"
        }
    } elseif ('opengl32.dll' -notin $names) {throw 'WGL runtime missing'}
    Ping
    if (!$api::PostMessageW($win,16,$zero,$zero)) {throw 'WM_CLOSE failed'}
    if (!$proc.WaitForExit(10000)) {throw 'Close timed out'}
    $report.exitCode=$proc.ExitCode
    if ($proc.ExitCode) {throw "Unexpected process exit $($proc.ExitCode)"}
    $entries=@(Get-ChildItem -LiteralPath $dir -Recurse -File -Filter 'player.log' |
        ForEach-Object {Get-Content -LiteralPath $_.FullName} |
        Where-Object {$_ -match " pid=$($proc.Id) event="})
    if ($GraphicsBackend -eq 'd3d12') {
        $sizes=@(foreach ($entry in $entries) {
            if ($entry -match ' event=d3d12-present value=(\d+)$') {
                $n=[int]$Matches[1]
                "$($n -shr 16)x$($n -band 65535)"
            }
        })
        $report.presentedSizes=$sizes
        $expected=@('721x421','425x731','815x515')
        if ($sizes.Count) {
            $i=0
            foreach ($size in $sizes) {
                if ($i -lt $expected.Length -and $size -eq $expected[$i]) {++$i}
            }
            if ($i -ne $expected.Length) {throw "Missing DXGI Present sizes: $sizes"}
        } elseif (@($records | Where-Object { $_.name -ne 'minimized' -and $_.pixels -eq 'unavailable' }).Count) {
            throw 'No per-size D3D12 Present log or full client pixel proof'
        }
    }
    $report.status='pass'
} catch {
    $report.error=$_.Exception.Message
    throw
} finally {
    if ($proc) {
        if (!$proc.HasExited) {
            if ($win -ne $zero -and (Owner $win)) {[void]$api::PostMessageW($win,16,$zero,$zero)}
            if (!$proc.WaitForExit(2000)) {$proc.Kill();[void]$proc.WaitForExit(3000)}
        }
        $proc.Dispose()
    }
    if ($dpi -ne $zero) {[void]$api::SetThreadDpiAwarenessContext($dpi)}
    [Runtime.InteropServices.Marshal]::FreeHGlobal($rect)
    $report|ConvertTo-Json -Depth 6 | Tee-Object -FilePath "$dir/report.json"
}
