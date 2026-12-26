# Build-only functions. Resolve local tooling explicitly; never download code during a build.
function Resolve-Bundletool([string]$Path,[string]$ManagedPath) {
    if (!$Path) { $Path = $env:BUNDLETOOL_JAR }
    if (!$Path -and $ManagedPath -and (Test-Path -LiteralPath $ManagedPath -PathType Leaf)) { $Path=$ManagedPath }
    if (!$Path -or $Path -notlike '*.jar' -or !(Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw 'Missing bundletool. Supply -Bundletool <trusted bundletool-all.jar> or BUNDLETOOL_JAR.'
    }
    (Get-Item -LiteralPath $Path).FullName
}

function New-PlayerBundle {
    param($Work,$BuildTools,$PlatformJar,$Jdk,$Tool,$Keystore,$KeyAlias,$Package,$VersionCode,$VersionName,[switch]$DevelopmentSignature)
    $suffix=if($IsWindows){'.exe'}else{''}
    $java = Join-Path $Jdk "bin/java$suffix"
    $aapt2 = Join-Path $BuildTools "aapt2$suffix"
    $jarsigner = Join-Path $Jdk "bin/jarsigner$suffix"
    "BUNDLETOOL_SHA256=$((Get-FileHash -LiteralPath $Tool).Hash)"
    Invoke-Tool $java @('-jar',$Tool,'version')
    # Re-link the same resources, without re-importing user content or recompiling Wang.
    Invoke-Tool $aapt2 @('link','--proto-format','-I',$PlatformJar,
        '--manifest',"$Work/AndroidManifest.xml",'-o',"$Work/proto.zip","$Work/icons.zip")
    $module = [IO.Compression.ZipFile]::Open("$Work/base.zip",'Create')
    try {
        foreach ($source in 'proto.zip','raw.apk') {
            $zip = [IO.Compression.ZipFile]::OpenRead("$Work/$source")
            try {
                foreach ($part in $zip.Entries) {
                    $name = $part.FullName
                    if ($source -eq 'proto.zip') {
                        if ($name -ceq 'AndroidManifest.xml') { $name = 'manifest/AndroidManifest.xml' }
                        elseif ($name -cnotmatch '^(res/|resources\.pb$)') { throw "Unexpected resource $name" }
                    } elseif ($name -ceq 'classes.dex') { $name = 'dex/classes.dex' }
                    elseif ($name -cnotmatch '^(assets|lib)/') { continue }
                    $inputStream = $part.Open()
                    try {
                        $writer = $module.CreateEntry($name,'NoCompression').Open()
                        try { $inputStream.CopyTo($writer) } finally { $writer.Dispose() }
                    } finally { $inputStream.Dispose() }
                }
            } finally { $zip.Dispose() }
        }
    } finally { $module.Dispose() }
    $config = '{"optimizations":{"uncompressNativeLibraries":{"enabled":true,"alignment":"PAGE_ALIGNMENT_16K"}}}'
    [IO.File]::WriteAllText("$Work/config.json",$config)
    Invoke-Tool $java @('-jar',$Tool,'build-bundle',"--modules=$Work/base.zip","--config=$Work/config.json","--output=$Work/unsigned.aab")
    if (!$Keystore -or !$KeyAlias) { throw 'A signing keystore and alias are required for AAB output' }
    if ($DevelopmentSignature) {
        Invoke-Tool $jarsigner @('-keystore',(Get-Item -LiteralPath $Keystore).FullName,'-storepass','android','-keypass','android',
            '-signedjar',"$Work/signed.aab","$Work/unsigned.aab",$KeyAlias)
    } else {
        # Let the JDK prompt in the user's terminal. Never accept or forward a password.
        if ([Console]::IsInputRedirected) { throw 'Release signing requires an interactive terminal' }
        Invoke-Tool $jarsigner @('-keystore',(Get-Item -LiteralPath $Keystore).FullName,
            '-signedjar',"$Work/signed.aab","$Work/unsigned.aab",$KeyAlias)
    }
    Invoke-Tool $java @("$PSScriptRoot/BundleCheck.java",$Work,'verify')
    Test-BundleManifest "$Work/signed.aab" $java $Tool $Package $VersionCode $VersionName
}

function Test-BundleManifest($File,$Java,$Tool,$Package,$VersionCode,$VersionName) {
    & $Java -jar $Tool validate "--bundle=$File"
    if ($LASTEXITCODE) { throw 'bundletool rejected AAB' }
    $manifest = & $Java -jar $Tool dump manifest "--bundle=$File" --module=base
    if ($LASTEXITCODE) { throw 'Failed to read AAB manifest' }
    $node = ([xml]($manifest -join [char]10)).DocumentElement
    $androidNs = 'http://schemas.android.com/apk/res/android'
    if ($node.GetAttribute('package') -cne $Package -or $node.GetAttribute('versionCode',$androidNs) -cne "$VersionCode" -or
        $node.GetAttribute('versionName',$androidNs) -cne $VersionName -or
        $node.application.activity.GetAttribute('name',$androidNs) -cne 'com.blackengine.player.PlayerActivity') {
        throw 'AAB manifest identity or player differs'
    }
    $dump = & $Java -jar $Tool dump config "--bundle=$File"
    if ($LASTEXITCODE) { throw 'Failed to read delivery configuration' }
    $native = ($dump | ConvertFrom-Json).optimizations.uncompressNativeLibraries
    if (!$native.enabled -or $native.alignment -cne 'PAGE_ALIGNMENT_16K') { throw 'Unexpected AAB native delivery configuration' }
}
