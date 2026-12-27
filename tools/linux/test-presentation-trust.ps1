#requires -Version 7.7
[CmdletBinding()]
param([string]$Libcrypto='libcrypto.so.3')
$ErrorActionPreference='Stop'
$repo=(Get-Item -LiteralPath "$PSScriptRoot/../..").FullName
. "$repo/scripts/guard.ps1"
if(!$IsLinux -and (!$IsMacOS -or ![IO.Path]::IsPathFullyQualified($Libcrypto))){
    throw 'The native Linux check uses libcrypto.so.3. An explicit macOS library can exercise OpenSSL ABI interoperability on Apple Silicon.'
}
$lease=New-BeRunCache
$publisher=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
$other=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP384)
try{
    $pieces=foreach($text in 'timeline','director','post'){
        $data=[Text.Encoding]::ASCII.GetBytes($text)
        '{0}:{1}' -f $data.Length,[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($data))
    }
    $body='BEPRES1:main:7:' + ($pieces -join ':')
    $signed=[Text.Encoding]::ASCII.GetBytes('BEP1:com.blackengine.test:'+$body)
    $raw=$publisher.SignData($signed,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllText((Join-Path $lease.FullName 'presentation.txt'),($body+':'+[Convert]::ToBase64String($raw)))
    [IO.File]::WriteAllBytes((Join-Path $lease.FullName 'publisher.der'),$publisher.ExportSubjectPublicKeyInfo())
    [IO.File]::WriteAllBytes((Join-Path $lease.FullName 'different-curve.der'),$other.ExportSubjectPublicKeyInfo())
    $build=Invoke-BeBuildBin -Wang (Get-Wang) -Root $repo -Entry "$PSScriptRoot/tests/PresentationTrustProbe.wang" `
        -OutDir (Join-Path $lease.FullName 'bin') -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 150 -SlotWaitSeconds 25
    Push-Location -LiteralPath $lease.FullName
    try{
        $result=Invoke-BeProcess $build.Exe.FullName @($Libcrypto) 40 -SlotWaitSeconds 25
        if(($result -join "`n") -notmatch 'LINUX_PRESENTATION_OPENSSL_ABI_OK'){throw 'Native OpenSSL verifier proof did not complete'}
    }finally{Pop-Location}
    [ordered]@{ok=$true;nativeLinux=[bool]$IsLinux;host=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString();checks='cohort, digest, application, channel, revision, curve'}|ConvertTo-Json -Compress
}finally{$publisher.Dispose();$other.Dispose();Close-BeRunCache $lease}
