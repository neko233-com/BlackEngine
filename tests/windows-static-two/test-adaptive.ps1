# Recompile an instrumented copy of the emitted host and run it on an owned,
# never-switched private desktop. This is not a release build or GUI acceptance.
#requires -Version 7.5
param([Parameter(Mandatory)][string]$RunDirectory,[Parameter(Mandatory)][string]$TemplateRun,[switch]$InjectDeviceLoss)
$ErrorActionPreference='Stop'; $PSNativeCommandUseErrorActionPreference=$false
. "$PSScriptRoot/paths.ps1"
$engine=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$parent=(Get-BeStaticPlainPath (Join-Path $engine 'build/static-two-gpu')).FullName
$run=Get-BeStaticPlainPath $RunDirectory; $template=Get-BeStaticPlainPath $TemplateRun
if($run.Parent.FullName -ine $parent -or $run.Name -cnotmatch '^run-[a-f0-9]{32}$'){throw 'Invalid run'}
foreach($file in @("$run/.owned","$run/evidence.json","$run/emitted-player.cpp","$run/dual4/player.res", "$run/dual4/wang_embed.dll", "$template/sdk/wang_embed.dll.lib", "$template/engine/tools/ios/WangEmbed.h")) { $null=Get-BeStaticPlainPath $file }
if((Get-Content -Raw -LiteralPath "$run/.owned") -cne 'static-two-layer-gpu/1'){throw 'Invalid marker'}
$e=Get-Content -Raw -LiteralPath "$run/evidence.json" | ConvertFrom-Json
if($e.schema -cne 'static-two-layer-gpu/1' -or
   (Get-FileHash "$run/emitted-player.cpp").Hash -cne $e.emitted_source -or
   (Get-FileHash "$run/dual4/player.res").Hash -cne $e.program_resources.dual4 -or
   (Get-FileHash "$run/dual4/wang_embed.dll").Hash -cne 'A2C5E72E73FC6E70BAB8B730C0A81244AA8E62AD3F65D6416482F7E02639059E' -or
   (Get-FileHash "$template/sdk/wang_embed.dll.lib").Hash -cne '25067B457C3A449CFB186D2D9262D9383C70B5798A0EE56FB3E7D3FBAE798F68' -or
   (Get-FileHash "$template/engine/tools/ios/WangEmbed.h").Hash -cne 'CE1B54769201B4B2951E7BB287C717580CDD2F24E49252A1A76C8BD0B4F2C8AC') {throw 'Changed test inputs'}
function Replace-One([string]$text,[string]$old,[string]$new) {
    if(($text.Split(@($old),[StringSplitOptions]::None).Count-1) -ne 1){throw 'Unexpected source anchor'}
    return $text.Replace($old,$new)
}
$source=[IO.File]::ReadAllText("$run/emitted-player.cpp")
$pattern='(?m)^#define BE_BASE_SCENE_SHA256 "[A-F0-9]{64}"\r?$'
if([regex]::Matches($source,$pattern).Count -ne 1){throw 'Unexpected scene hash anchor'}
$source=[regex]::Replace($source,$pattern,('#define BE_BASE_SCENE_SHA256 "'+$e.dual_scene+'"'))
$source=Replace-One $source '    void play(DWORD cue) {' '    void play(DWORD cue) { return; // test-only: no audio playback'
$source=Replace-One $source '        width=w; height=h;' '        width=w; height=h; std::cerr<<"ADAPT gpu="<<width<<"x"<<height<<"\n";'
$marker="#ifdef BE_D3D12`n        if (gpu.takeRecovered()) last=Clock::now();"
$source=Replace-One $source $marker (([IO.File]::ReadAllText("$PSScriptRoot/adaptive-check.inc"))+"`n"+$marker)
$source=Replace-One $source '    if (!*args || wcscmp(args,L"--preview")==0) MessageBoxA(nullptr, e.what(), "BlackEngine Player", MB_ICONERROR);' '    if (!*args || wcscmp(args,L"--preview")==0) std::cerr << e.what() << std::endl;'
$source=Replace-One $source '        if (verifying) std::cerr<<"D3D12 recovery="<<recoveries<<" stage="<<stage' '        std::cerr<<"D3D12 recovery="<<recoveries<<" stage="<<stage'
# The stock recovery-injection build normally requires the hidden verifier.
# This diagnostic's normal-display path is permitted only on the private
# desktop created by our runner; it is not copied into the release emitter.
$oldGuard="#ifdef BE_RECOVERY_PROBE`n    if (!probe) return 15;`n#endif"
$newGuard=@'
#ifdef BE_RECOVERY_PROBE
    if (!probe) {
        wchar_t desktopName[128]{}; DWORD needed=0;
        if (!GetUserObjectInformationW(GetThreadDesktop(GetCurrentThreadId()),UOI_NAME,desktopName,sizeof(desktopName),&needed) ||
            wcsncmp(desktopName,L"StaticTwoAdaptive-",18)!=0) return 15;
    }
#endif
'@
$source=Replace-One $source $oldGuard $newGuard
$old='            throw std::runtime_error("Static two-layer texture unavailable");'
$new=$old+"`n"+'        static bool testTextureLogged=false; if (!testTextureLogged) { auto a=tex.gpu->GetDesc(); auto b=tex.extraGpu->GetDesc(); std::cerr<<"ADAPT textures="<<a.Width<<"x"<<a.Height<<","<<b.Width<<"x"<<b.Height<<" layers="<<tex.layers<<"\n"; testTextureLogged=true; }'
$source=Replace-One $source $old $new
$out=Join-Path $run.FullName ('adaptive-'+[guid]::NewGuid().ToString('N'))
if([IO.Path]::Exists($out)){throw 'Output exists'}
[IO.Directory]::CreateDirectory($out) | Out-Null
[IO.File]::WriteAllText("$out/player.cpp",$source,[Text.UTF8Encoding]::new($false))
[IO.File]::Copy("$run/dual4/player.res","$out/player.res",$false)
[IO.File]::Copy("$run/dual4/wang_embed.dll","$out/wang_embed.dll",$false)
[IO.Directory]::CreateDirectory("$out/localappdata") | Out-Null
. "$engine/tools/windows/msvc.ps1"
$cl="$vc/bin/Hostx64/x64/cl.exe"
$includes=@("/I$vc/include","/I$include/ucrt","/I$include/shared","/I$include/um","/I$include/winrt")
$libs=@("/LIBPATH:$vc/lib/x64","/LIBPATH:$lib/ucrt/x64","/LIBPATH:$lib/um/x64")
& $cl /nologo /std:c++17 /O2 /DNDEBUG /MT /utf-8 /EHsc /guard:cf /DBE_WIDTH=3840 /DBE_HEIGHT=2160 /DBE_HAS_BASE_TEXTURE /DBE_HAS_BASE_AUDIO /DBE_STATIC_TWO_TEXTURES=1 /DBE_MSAA4=1 /DBE_ADAPTIVE_DISPLAY=1 /DBE_TEST_MSAA_TELEMETRY=1 /DBE_RECOVERY_PROBE=1 @includes "/I$template/engine/tools/ios" "/Fo$out/player.obj" "/Fe$out/player.exe" "$out/player.cpp" "$template/sdk/wang_embed.dll.lib" "$out/player.res" /link /MANIFEST:NO /SUBSYSTEM:WINDOWS /MACHINE:X64 /OPT:REF /OPT:ICF /DYNAMICBASE /NXCOMPAT /HIGHENTROPYVA /GUARD:CF @libs user32.lib gdi32.lib
if($LASTEXITCODE -ne 0){throw 'Diagnostic Player compile failed'}
& $cl /nologo /std:c++17 /O2 /MT /utf-8 /EHsc @includes "/Fo$out/runner.obj" "/Fe$out/runner.exe" "$PSScriptRoot/desktop-runner.cpp" /link @libs user32.lib
if($LASTEXITCODE -ne 0){throw 'Desktop runner compile failed'}
$start=[Diagnostics.ProcessStartInfo]::new("$out/runner.exe")
$start.ArgumentList.Add("$out/player.exe"); $start.ArgumentList.Add($out)
$start.UseShellExecute=$false; $start.CreateNoWindow=$true; $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
$start.Environment['LOCALAPPDATA']="$out/localappdata"
[void]$start.Environment.Remove('BE_TEST_DX_LOSS')
if($InjectDeviceLoss){$start.Environment['BE_TEST_DX_LOSS']='draw:2'}
$p=[Diagnostics.Process]::new(); $p.StartInfo=$start; $started=$false
try {
    $started=$p.Start(); if(!$started){throw 'Private desktop runner failed to start'}
    $stdout=$p.StandardOutput.ReadToEndAsync(); $stderr=$p.StandardError.ReadToEndAsync()
    if(!$p.WaitForExit(70000)){$p.Kill($true);$p.WaitForExit();throw 'Runner timed out'}
    $o=$stdout.GetAwaiter().GetResult(); $log=$stderr.GetAwaiter().GetResult()
    [IO.File]::WriteAllText("$out/stdout.txt",$o); [IO.File]::WriteAllText("$out/stderr.txt",$log)
    if($p.ExitCode -ne 0){throw "Private desktop test failed exit=$($p.ExitCode): $out; $log"}
    foreach($pattern in @('ADAPT initial=\d+x\d+ triangles=2 presented=0','ADAPT manual=\d+x\d+ presented=0',
        'ADAPT synthetic-dpi=\d+x\d+ presented=0','ADAPT fullscreen=\d+x\d+ presented=0',
        'ADAPT restored=\d+x\d+ presented=0','ADAPT textures=\d+x\d+,\d+x\d+ layers=2','ADAPT display-mode-unchanged')) {
        if($log -notmatch $pattern){throw "Missing diagnostic $pattern; $out"}
    }
    if(([regex]::Matches($log,'(?m)^TEST_MSAA_COLOR samples=4\r?$')).Count -lt 5 -or
       ([regex]::Matches($log,'(?m)^TEST_MSAA_DEPTH samples=4\r?$')).Count -lt 5){throw 'Missing 4x resources on resize'}
    if($InjectDeviceLoss -and $log -notmatch '(?m)^D3D12 recovery=1 stage=draw resources=[1-9]') {throw 'Missing device recovery evidence'}
    foreach($name in 'initial','manual','synthetic-dpi','fullscreen','restored') {
        if($log -notmatch "ADAPT $name=(\d+x\d+)"){throw "Missing $name"}
        if($log -notmatch "ADAPT gpu=$($Matches[1])\b"){throw "GPU did not resize to $name client"}
    }
    "PASS private-desktop adaptive + two static textures + 4x resource resize; output=$out"
} finally {if($started -and !$p.HasExited){$p.Kill($true);$p.WaitForExit()};$p.Dispose()}
