#requires -Version 7.5
# Inspect ordinary player builds (no -DevelopmentFeed, probes or installation).
# The packager verifies the APK signature and validates each signed AAB with
# bundletool. No release credentials: this is not a store submission.
param([string]$Bundletool,[ValidateRange(1,4)][int]$Jobs=2)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/build-tooling/vulkan-package.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$PSScriptRoot/build-tooling/bundle.ps1"
if (!$env:WANG_EXE) { $env:WANG_EXE=(Get-Item "$root/../wang/target/release/wang.exe").FullName }
$embedded=Get-ChildItem "$env:ProgramFiles/Unity/Hub/Editor/*/Editor/Data/PlaybackEngines/AndroidPlayer" -Directory -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
$Sdk=$env:ANDROID_HOME
if (!$Sdk) { $Sdk=$env:ANDROID_SDK_ROOT }
if (!$Sdk -and [IO.Directory]::Exists("$env:LOCALAPPDATA/Android/Sdk/build-tools")) { $Sdk="$env:LOCALAPPDATA/Android/Sdk" }
if (!$Sdk) { $Sdk="$embedded/SDK" }
$bt=Get-ChildItem "$Sdk/build-tools" -Directory | Where-Object Name -Match '^\d+\.\d+\.\d+$' |
    Sort-Object {[version]$_.Name} -Descending | Select-Object -First 1 -ExpandProperty FullName
$ndk=$env:ANDROID_NDK_HOME
if (!$ndk) { $ndk=Get-ChildItem "$Sdk/ndk" -Directory -ErrorAction SilentlyContinue | Sort-Object {[version]$_.Name} -Descending | Select-Object -First 1 -ExpandProperty FullName }
if (!$ndk) { $ndk="$embedded/NDK" }
$nm="$ndk/toolchains/llvm/prebuilt/windows-x86_64/bin/llvm-nm.exe"
$dexdump="$bt/dexdump.exe"
$jar=Resolve-Bundletool $Bundletool $embedded
foreach ($tool in $nm,$dexdump) {
    if (![IO.File]::Exists($tool)) { throw "Android SDK/NDK inspection tool unavailable: $tool" }
}
$run=[IO.Directory]::CreateDirectory("$root/build/particle-packages/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Android package evidence: $run"

function Read-Dex([string]$Path,[bool]$Enabled) {
    $dir=Split-Path -Parent $Path
    & $dexdump -d $Path > "$dir/dexdump.txt"
    if ($LASTEXITCODE) { throw "Invalid DEX: $Path" }
    $code=[IO.File]::ReadAllText("$dir/dexdump.txt")
    if (!$code.Contains("Class descriptor  : 'Lcom/blackengine/player/PlayerActivity;'") -or
        !$code.Contains("Class descriptor  : 'Lcom/blackengine/player/PlayerGame;'") -or
        $code -cmatch 'android/webkit/WebView|be(Live)?Particles|VFX (frame=|live|tuning|update)|ParticleProbe|ParticleBatchProbe|Invalid probe surface') {
        throw "Missing native classes or unexpected web/particle probe in $Path"
    }
    $particle=[regex]::Match($code,"(?ms)^  Class descriptor\s+: 'Lcom/blackengine/player/ParticleBatch;'.+?(?=^Class #|\z)")
    if ($particle.Success -ne $Enabled) { throw "Wrong ParticleBatch inclusion: $Path" }
    if (!$Enabled) {
        if ($code -cmatch 'ParticleBatch|in vec4 centerClip|dot\(corner,corner\)') { throw "Unwanted particle references: $Path" }
        return
    }
    # Existing PlayerActivity.beProbe is a separate renderer verification
    # path. Only a particle readback, debug branch or CRC helper is forbidden.
    if ($particle.Value -cmatch 'CRC32|glReadPixels|ByteBuffer;\.getInt:|VFX |name\s+: .(before|after|crc).' -or
        $code -cmatch 'invoke-[^\n]+PlayerGame;\.probeStep:') { throw "Particle debugging survived release DEX: $Path" }
    if (!$particle.Value.Contains('Vulkan;.particles:')) { throw "Missing native Vulkan particle submission in $Path" }
    foreach ($method in 'create','destroy','mode','draw','snapshot','advance','space','candidate') {
        if (!$code.Contains("ParticleBatch;.$method" + ':')) { throw "Missing native particle call $method in $Path" }
    }
}

function Check-Library([string]$Path,[string]$Abi,[bool]$Enabled) {
    $s=[IO.File]::OpenRead($Path)
    $header=[byte[]]::new(20)
    try { $s.ReadExactly($header) } finally { $s.Dispose() }
    $machine=$Abi -eq 'arm64-v8a' ? 183 : 62
    if ([Convert]::ToHexString($header,0,6) -cne '7F454C460201' -or [BitConverter]::ToUInt16($header,18) -ne $machine) {
        throw "Invalid ELF64 player: $Path"
    }
    $symbols=@(& $nm --dynamic --defined-only $Path)
    if ($LASTEXITCODE -or !($symbols -cmatch ' T Java_com_blackengine_player_PlayerGame_sample$')) { throw "No native gameplay: $Path" }
    $symbols | Set-Content "$Path.symbols" -Encoding utf8NoBOM
    $jni=@($symbols -cmatch ' T Java_com_blackengine_player_ParticleBatch_' -creplace '^.*ParticleBatch_','' | Sort-Object)
    if ($Enabled) {
        if (($jni -join ',') -cne 'advance,candidate,create,destroy,draw,hash,mode,snapshot,space,tick') { throw "Bad particle JNI for $Abi : $jni" }
    } elseif ($jni.Count -or ($symbols -cmatch 'ParticleBatch|BEParticles')) {
        throw "Unexpected particle exports in $Path"
    }
    return [ordered]@{abi=$Abi;sha256=(Get-FileHash $Path).Hash;particleJni=$jni}
}

function Check-Package($job) {
    $dir=$job.out
    $isBundle=$job.format -ceq 'aab'
    $file="$dir/blackengine-game.$($job.format)"
    $prefix=$isBundle ? 'base/' : ''
    $dex=$isBundle ? 'base/dex/classes.dex' : 'classes.dex'
    $zip=[IO.Compression.ZipFile]::OpenRead($file)
    try {
        Assert-VulkanPackage $zip -Prefix $prefix -Sprites ($job.mode.EndsWith('2d')) -Particles $job.enabled -Post $false
        $names=$zip.Entries.FullName
        $classes=@($names -cmatch '\.dex$')
        if ($classes.Count -ne 1 -or $classes[0] -cne $dex -or @($names -cmatch '\.so$').Count -ne 4 -or
            ($names -match '\.(wasm|html?|m?js)$|/particles\.json$')) { throw "Unexpected executable or asset set: $file" }
        $reader=[IO.StreamReader]::new($zip.GetEntry($prefix+'assets/player.identity.json').Open())
        try { $identity=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        if ($identity.applicationId -cne $job.id) { throw "Project identity mismatch: $file" }
        foreach ($asset in 'base.bemesh','base.betex','base.beaudio') {
            if ($zip.GetEntry($prefix+'assets/'+$asset).Length -lt 12) { throw "Missing asset $asset in $file" }
        }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry($dex),"$dir/classes.dex")
        Read-Dex "$dir/classes.dex" $job.enabled
        $libs=foreach ($abi in 'x86_64','arm64-v8a') {
            if (!$zip.GetEntry($prefix+"lib/$abi/libwang_embed.so")) { throw "Missing $abi Wang Embed runtime" }
            $path="$dir/$abi.so"
            [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry($prefix+"lib/$abi/libblackengine.so"),$path)
            Check-Library $path $abi $job.enabled
        }
    } finally { $zip.Dispose() }
    Write-Host "PASS $($job.mode) $($job.format) $($job.id)"
    return [ordered]@{
        mode=$job.mode;format=$job.format;id=$job.id;enabled=$job.enabled;sha256=(Get-FileHash $file).Hash
        dexSha256=(Get-FileHash "$dir/classes.dex").Hash;particleProbe=$false;libraries=$libs
    }
}

$matrix=foreach ($mode in 'world3d','missing2d','canvas2d','disabled3d') {
    $dir=[IO.Directory]::CreateDirectory("$run/$mode").FullName
    $project="$dir/project"
    $template=$mode.EndsWith('2d') ? 'demo2d' : 'demo3d'
    & "$root/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project *> "$dir/create.log"
    $identity=& "$root/tools/player-identity.ps1" -Project $project -RequireGraph
    $enabled=$mode -in 'world3d','canvas2d'
    $path="$project/assets/particles.json"
    if ([IO.Path]::Exists($path)) { throw 'Test expected a clean template' }
    if ($mode -ne 'missing2d') {
        [ordered]@{format='blackengine.particles/1';enabled=$enabled;canvas=($mode -eq 'canvas2d')
            seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'
        } | ConvertTo-Json -Compress | Set-Content -LiteralPath $path -Encoding utf8NoBOM
    }
    foreach ($fmt in 'apk','aab') {
        [pscustomobject]@{mode=$mode;format=$fmt;project=$project;id=$identity.applicationId;enabled=$enabled
            out=[IO.Directory]::CreateDirectory("$dir/$fmt").FullName}
    }
}
# A private output and unique native staging tree per invocation. No adb.
$matrix | ForEach-Object -Parallel {
    $ErrorActionPreference='Stop'
    $option=if ($_.format -eq 'aab') { @('-AppBundle','-Bundletool',$using:jar) } else { @() }
    $log="$($_.out)/build.log"
    & "$PSHOME/pwsh.exe" -NoProfile -File "$using:root/tools/player.ps1" android -Project $_.project -OutDir $_.out @option *> $log
    if ($LASTEXITCODE) { throw "Failed player build: $log" }
    Write-Host "Built $($_.mode) $($_.format)"
} -ThrottleLimit $Jobs
$results=foreach ($job in $matrix) { Check-Package $job }
[ordered]@{mode='offline inspection, ordinary configuration, development certificate';results=$results} |
    ConvertTo-Json -Depth 7 | Set-Content -LiteralPath "$run/summary.json" -Encoding utf8NoBOM
Write-Host "Verified $run/summary.json"
