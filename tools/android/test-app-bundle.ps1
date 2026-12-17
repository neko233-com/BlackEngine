#requires -Version 7.5
# Build trusted local projects with brand-new identities; never update an existing app.
param(
    [Parameter(Mandatory)][switch]$MuMu,
    [string]$Garden="$PSScriptRoot/../../build/garden-v2",
    [string]$Islands="$PSScriptRoot/../../build/islands",
    [ValidateSet('both','demo2d','demo3d')][string]$Template='both',
    [string]$Manager='C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance=0,
    [string]$Adb='adb.exe', [string]$Bundletool
)
$ErrorActionPreference='Stop'
if (!$MuMu) { throw 'Explicit -MuMu required' }
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$PSScriptRoot/build-tooling/bundle.ps1"
if (!$env:WANG_EXE) { $env:WANG_EXE=(Get-Item "$root/../wang/target/release/wang.exe").FullName }
$embedded=Get-ChildItem "$env:ProgramFiles/Unity/Hub/Editor/*/Editor/Data/PlaybackEngines/AndroidPlayer" -Directory -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
$jar=Resolve-Bundletool $Bundletool $embedded
$Sdk=$env:ANDROID_HOME
if (!$Sdk) { $Sdk=$env:ANDROID_SDK_ROOT }
if (!$Sdk -and [IO.Directory]::Exists("$env:LOCALAPPDATA/Android/Sdk/build-tools")) { $Sdk="$env:LOCALAPPDATA/Android/Sdk" }
if (!$Sdk) { $Sdk="$embedded/SDK" }
$Jdk=$embedded ? "$embedded/OpenJDK" : $env:JAVA_HOME
$bt=Get-ChildItem "$Sdk/build-tools" -Directory | Where-Object Name -Match '^\d+\.\d+\.\d+$' |
    Sort-Object {[version]$_.Name} -Descending | Select-Object -First 1 -ExpandProperty FullName
$java="$Jdk/bin/java.exe"
$adbPath=(Get-Command $Adb -CommandType Application).Source
$run=[IO.Directory]::CreateDirectory("$root/build/android-aab/$([guid]::NewGuid().ToString('N'))").FullName
"Output: $run"
function Run([string]$Tool) {
    & $Tool @args
    if ($LASTEXITCODE) { throw "Tool failed: $Tool ($LASTEXITCODE)" }
}
function Get-Serial {
    $info=Run $Manager info -v $Instance | ConvertFrom-Json
    if ($info.error_code -ne 0 -or $info.index -ne $Instance -or !$info.is_android_started -or
        $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port) { throw 'Start the requested local MuMu instance first' }
    "127.0.0.1:$($info.adb_port)"
}
$serial=Get-Serial
function Device { Run $adbPath -s $serial @args }
Run $adbPath connect $serial
if ((Device shell getprop sys.boot_completed) -ne '1') { throw 'MuMu not booted' }
Run $java -jar $jar get-device-spec "--adb=$adbPath" "--device-id=$serial" "--output=$run/device.json"
$deviceSpec=Get-Content "$run/device.json" -Raw | ConvertFrom-Json
if ($deviceSpec.supportedAbis[0] -cne 'x86_64') { throw 'Expected x86_64 MuMu' }
# Synthetic second profile for offline delivery inspection, never a device test.
@{supportedAbis=@('arm64-v8a');sdkVersion=35;screenDensity=480;supportedLocales=@('en-US')} |
    ConvertTo-Json -Compress | Set-Content "$run/arm64-static.json" -Encoding utf8NoBOM

function Entry-Hash($Part) {
    $stream=$Part.Open()
    try { [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
    finally { $stream.Dispose() }
}
function Test-Delivery($Source,$Parts,$Abi) {
    $bundle=[IO.Compression.ZipFile]::OpenRead($Source)
    try {
        $expected=@{}
        foreach ($part in $bundle.Entries) {
            if ($part.FullName -cmatch "^base/(assets/.+|lib/$Abi/.+|dex/classes\.dex|res/mipmap-.+/ic_launcher\.png)$") {
                $expected.Add(($Matches[1] -creplace '^dex/',''),(Entry-Hash $part))
            }
        }
        if (!$expected["lib/$Abi/libblackengine.so"] -or !$expected['assets/player.identity.json'] -or
            !$expected['classes.dex'] -or @($expected.Keys -match 'ic_launcher\.png$').Count -ne 5) { throw 'Incomplete AAB' }
        foreach ($path in $Parts) {
            $zip=[IO.Compression.ZipFile]::OpenRead($path)
            try {
                foreach ($entry in $zip.Entries) {
                    $name=$entry.FullName
                    if ($name -cnotmatch '^(lib/|assets/|res/mipmap-|.*\.dex$)') { continue }
                    if ($expected[$name] -cne (Entry-Hash $entry)) { throw "Unexpected split content: $name" }
                    if ($name.StartsWith('lib/') -and $entry.Length -ne $entry.CompressedLength) { throw 'Compressed native library' }
                    $expected.Remove($name)
                }
            } finally { $zip.Dispose() }
        }
        if ($expected.Count) { throw "Missing delivery payload: $($expected.Keys -join ',')" }
    } finally { $bundle.Dispose() }
}
function New-TestApks($Dir,$Source,$Profile) {
    $tmp=[IO.Directory]::CreateTempSubdirectory('be-split-')
    try {
        # Prevent bundletool from picking up any user debug keystore. Sign all
        # generated APKs with a single one-use test key, never the upload key.
        $private=$tmp.FullName
        $oldHome=$env:ANDROID_USER_HOME
        $oldSdkHome=$env:ANDROID_SDK_HOME
        try {
            $env:ANDROID_USER_HOME=$private
            $env:ANDROID_SDK_HOME=$private
            Run $java "-Duser.home=$private" -jar $jar build-apks "--bundle=$Source" "--output=$Dir/unsigned.apks" "--device-spec=$Profile" | Out-Host
        } finally { $env:ANDROID_USER_HOME=$oldHome; $env:ANDROID_SDK_HOME=$oldSdkHome }
        $rsa=[Security.Cryptography.RSA]::Create(3072)
        try {
            $request=[Security.Cryptography.X509Certificates.CertificateRequest]::new(
                'CN=BlackEngine Split Test',$rsa,[Security.Cryptography.HashAlgorithmName]::SHA256,
                [Security.Cryptography.RSASignaturePadding]::Pkcs1)
            $now=[DateTimeOffset]::UtcNow
            $cert=$request.CreateSelfSigned($now.AddDays(-1),$now.AddDays(2))
            try {
                [IO.File]::WriteAllBytes("$private/test.pk8",$rsa.ExportPkcs8PrivateKey())
                [IO.File]::WriteAllBytes("$private/test.cer",$cert.RawData)
            } finally { $cert.Dispose() }
        } finally { $rsa.Dispose() }
        $zip=[IO.Compression.ZipFile]::OpenRead("$Dir/unsigned.apks")
        try {
            foreach ($entry in $zip.Entries) {
                if ($entry.FullName -ceq 'toc.pb') { continue }
                if ($entry.FullName -cnotmatch '^splits/(base-[a-z0-9_-]+\.apk)$') { throw 'Unexpected APK set entry' }
                $file=$Matches[1]
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,"$private/$file")
                Run "$bt/zipalign.exe" -c -P 16 4 "$private/$file" | Out-Host
                Run $java -jar "$bt/lib/apksigner.jar" sign --key "$private/test.pk8" --cert "$private/test.cer" --out "$Dir/$file" "$private/$file" | Out-Host
                Run $java -jar "$bt/lib/apksigner.jar" verify "$Dir/$file" | Out-Host
                Run "$bt/zipalign.exe" -c -P 16 4 "$Dir/$file" | Out-Host
                "$Dir/$file"
            }
        } finally { $zip.Dispose() }
    } finally {
        $item=Get-Item -LiteralPath $tmp.FullName -Force
        if ($item.Parent.FullName -ne [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -or
            $item.LinkType -or !$item.Name.StartsWith('be-split-')) { throw 'Unexpected split staging path' }
        Remove-Item -LiteralPath $item.FullName -Recurse -Force
    }
}

foreach ($kind in 'demo2d','demo3d') {
    if ($Template -ne 'both' -and $Template -ne $kind) { continue }
    $sprites=$kind -eq 'demo2d'
    $src=$sprites ? $Garden : $Islands
    $dir=[IO.Directory]::CreateDirectory("$run/$kind").FullName
    $project=[IO.Directory]::CreateDirectory("$dir/project").FullName
    foreach ($name in 'src','assets','blackengine.project.json','game.settings.json','wang.toml') {
        Copy-Item -LiteralPath "$src/$name" -Destination $project -Recurse
    }
    $id='com.neko233.splittest.p'+[guid]::NewGuid().ToString('N').Substring(0,24)
    $identity=& "$root/tools/player-identity.ps1" -Project $project -Initialize -ApplicationId $id
    & "$root/tools/player.ps1" android -Project $project -AppBundle -Bundletool $jar -OutDir $dir *> "$dir/build.log"
    $aab="$dir/blackengine-game.aab"
    $arm=[IO.Directory]::CreateDirectory("$dir/arm64-static").FullName
    $armFiles=@(New-TestApks $arm $aab "$run/arm64-static.json")
    Test-Delivery $aab $armFiles 'arm64-v8a'
    $files=@(New-TestApks $dir $aab "$run/device.json")
    $base="$dir/base-master.apk"
    $configs=@($files | Where-Object { $_ -cne $base })
    if ($files -cnotcontains $base -or $files -cnotcontains "$dir/base-x86_64.apk") { throw 'Not an x86_64 split delivery' }
    Test-Delivery $aab $files 'x86_64'
    $badging=Run "$bt/aapt2.exe" dump badging $base
    if (!$badging[0].StartsWith("package: name='$id' ",[StringComparison]::Ordinal)) { throw 'Unexpected package' }
    if ($serial -ne (Get-Serial) -or (Device shell pm list packages -u $id)) { throw 'Wrong device or app already installed' }
    $install=Device install-multiple @files
    if (!($install -match '^Success')) { throw "MuMu install failed: $install" }
    try {
        $check=@{Installed=$true; Apk=$base; SplitApks=$configs; Manager=$Manager; Instance=$Instance; Adb=$adbPath
            Package=$id; Label=$identity.title; VersionCode=$identity.build; VersionName=$identity.version
            Sprites=$sprites; Game=$true; EvidenceDir=$dir}
        $null=& "$PSScriptRoot/verify-mumu.ps1" @check
        $report=Get-Content "$dir/report.json" -Raw | ConvertFrom-Json
        if ($report.device -ne $serial -or $report.abi -cne 'x86_64' -or $report.installedSplitSha256.Count -ne $configs.Count) {
            throw 'Incomplete installed split proof'
        }
        $focus=Device shell dumpsys window | Select-String 'mCurrentFocus='
        if (!($focus -match [regex]::Escape("$id/com.blackengine.player.PlayerActivity"))) { throw 'Player lost focus' }
        Device shell input keyevent KEYCODE_D
        $spawn=$sprites ? 64 : 0
        $deadline=[datetime]::UtcNow.AddSeconds(4)
        do {
            Start-Sleep -Milliseconds 200
            $movement=Device logcat -d "--pid=$($report.processId)" -s 'BlackEngine:I' |
                Where-Object { $_ -match 'Wang game v0 steps=[1-9]\d* buttons=2 x=' } | Select-Object -Last 1
        } while (!$movement -and [datetime]::UtcNow -lt $deadline)
        if ($movement -notmatch ' buttons=2 x=([0-9.]+) ' -or [double]$Matches[1] -le $spawn) { throw 'No rightward game movement' }
        $x=[double]$Matches[1]
        # A readable ZIP with different bytes cannot attest to the installed split.
        $bad="$dir/changed.tmp"
        try {
            [IO.File]::Copy($configs[0],$bad)
            [IO.File]::AppendAllText($bad,'bad')
            $check.SplitApks=@($bad)+@($configs | Select-Object -Skip 1)
            try {
                $null=& "$PSScriptRoot/verify-mumu.ps1" @check
                throw 'Accepted a changed split'
            } catch { if ($_.Exception.Message -ne 'Installed split APK digests differ') { throw } }
        } finally { [IO.File]::Delete($bad) }
        $summary=[ordered]@{applicationId=$id;template=$kind;aabSha256=(Get-FileHash $aab).Hash
            installedBase=$report.installedSha256; installedSplits=$report.installedSplitSha256
            staticArm64Splits=@($armFiles | ForEach-Object { (Get-FileHash $_).Hash })
            rightwardX=$x;changedSplitRejected=$true
            visiblePixels=$report.visiblePixels; readbacks=$report.readbacks; pid=$report.processId}
        $summary | ConvertTo-Json -Compress | Tee-Object -FilePath "$dir/summary.json"
    } finally {
        if ($serial -ne (Get-Serial)) { throw 'MuMu instance changed before cleanup' }
        $removed=Device uninstall $id
        if (!($removed -match '^Success') -or (Device shell pm list packages $id)) { throw 'Could not remove split test package' }
    }
}
