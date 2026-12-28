#requires -Version 7.7
# Portable metadata and tamper checks only. The Windows packer separately
# links and runs an ABI 2 client against the real archived library.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/bootstrap/runtime.ps1"
. "$PSScriptRoot/windows/embed-sdk.ps1"
function Assert-SdkRejected([scriptblock]$Action){
    try {$null=& $Action} catch {return}
    throw 'Unexpected acceptance of an invalid Windows Embed SDK fixture'
}
$systemLibs=@(ConvertTo-BeWindowsLinkLibraries 'kernel32.lib ntdll.lib userenv.lib ws2_32.lib dbghelp.lib synchronization.lib /defaultlib:libcmt')
if ($systemLibs.Count -ne 7 -or $systemLibs[-1] -cne 'libcmt.lib'){throw 'Expected the MSVC static CRT library'}
if ((ConvertTo-BeWindowsLinkLibraries '-defaultlib:libcmt.lib') -cne 'libcmt.lib') {throw 'MSVC static CRT directive conversion failed'}
foreach ($switch in '/defaultlib:other.lib','/link','/defaultlib:../libcmt','../foo.lib','@file','/out:test.exe',''){
    Assert-SdkRejected {ConvertTo-BeWindowsLinkLibraries $switch}
}
. "$PSScriptRoot/../scripts/guard.ps1"
$folder=New-BeRunCache
try{
    $root=$folder.FullName
    $paths=@('sdk/windows-x64/windows-embed.json','sdk/windows-x64/wang_embed.lib',
        'tools/ios/WangEmbed.h','bootstrap/windows-x64/blackengine-wang-windows-x64.exe')
    foreach($name in $paths){[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$root/$name"))}
    $receipt=Join-Path $root $paths[0]
    $library=Join-Path $root $paths[1]
    $compiler=Join-Path $root $paths[3]
    [IO.File]::Copy("$PSScriptRoot/ios/WangEmbed.h","$root/$($paths[2])")
    [IO.File]::WriteAllText($compiler,'Non-executable compiler fixture')
    [byte[]]$bytes=[byte[]]::new(2048)
    [Convert]::FromHexString('213C617263683E0A').CopyTo($bytes,0)
    [IO.File]::WriteAllBytes($library,$bytes)
    $commit='a'*40
    $version=(Get-Content "$PSScriptRoot/../editor/wang-release.json" -Raw|ConvertFrom-Json).version
    $metadata=New-BeWindowsEmbedMetadata $commit $version (Get-BeRuntimeHash $compiler) (Get-BeRuntimeHash $library) $bytes.Length @('user32.lib','kernel32.lib') -CompilerVersion $version
    function Write-EmbedFixture([string]$Data){
        [IO.File]::WriteAllText($receipt,$Data)
        $manifest=[ordered]@{schema='be.desktop-distribution/1';target='windows-x64';profile='Full';files=[ordered]@{}}
        foreach($name in $paths){$manifest.files[$name]=Get-BeRuntimeHash "$root/$name"}
        [IO.File]::WriteAllText("$root/distribution.json",($manifest | ConvertTo-Json -Compress))
    }
    Write-EmbedFixture $metadata
    $sdk=Read-BeWindowsEmbedSdk $root $compiler $version $commit
    if ($sdk.library -cne $library -or $sdk.abi -ne 2 -or $sdk.nativeLibraries.Count -ne 2 -or $metadata.Contains($root)){
        throw 'Invalid Windows Embed fixture output'
    }
    # Verify the current inventory without shipping or executing a compiler.
    $paths[3]='editor/wang-release.json'
    [void][IO.Directory]::CreateDirectory("$root/editor")
    $release=@{schema='be.editor-wang-release/1';assets=@{'windows-x64'=@{compilerSha256=Get-BeRuntimeHash $compiler}}}
    $release|ConvertTo-Json -Depth 4|Set-Content "$root/$($paths[3])"
    $localCompiler="$root/verified-wang.exe"
    [IO.File]::Move($compiler,$localCompiler)
    Write-EmbedFixture $metadata
    $null=Read-BeWindowsEmbedSdk $root -InventoryOnly
    $null=Read-BeWindowsEmbedSdk $root $localCompiler $version $commit
    Assert-SdkRejected { Read-BeWindowsEmbedSdk $root $receipt }
    [IO.File]::AppendAllText("$root/$($paths[3])",' ')
    Assert-SdkRejected { Read-BeWindowsEmbedSdk $root -InventoryOnly }
    $compiler=$localCompiler
    Write-EmbedFixture $metadata
    Assert-SdkRejected {Read-BeWindowsEmbedSdk $root $compiler '0.0.0'}
    Assert-SdkRejected {Read-BeWindowsEmbedSdk $root $compiler $version ('b'*40)}
    Assert-SdkRejected {New-BeWindowsEmbedMetadata $commit $version (Get-BeRuntimeHash $compiler) (Get-BeRuntimeHash $library) $bytes.Length @('user32.lib','kernel32.lib') -CompilerVersion '0.0.0'}
    Assert-SdkRejected {Read-BeWindowsEmbedSdk $root $compiler -ExpectedCompilerVersion '0.0.0'}
    foreach($bad in $metadata.Replace('user32.lib','../other.lib'),$metadata.Replace('wang_embed.lib','other.lib'),
        $metadata.Replace('"abi":2','"abi":1'),$metadata.Replace('x86_64','aarch64'),$metadata.Replace('"bytes":2048','"bytes":4096'),
        $metadata.Replace('"format":','"extra":"path","format":')){
        Write-EmbedFixture $bad
        Assert-SdkRejected {Read-BeWindowsEmbedSdk $root $compiler}
    }
    Write-EmbedFixture $metadata
    $bytes[100]=9;[IO.File]::WriteAllBytes($library,$bytes)
    Assert-SdkRejected {Read-BeWindowsEmbedSdk $root $compiler}
    Write-EmbedFixture $metadata
    Assert-SdkRejected {Read-BeWindowsEmbedSdk $root $compiler}
    [IO.File]::Delete($library)
    Assert-SdkRejected {Read-BeWindowsEmbedSdk $root $compiler}
    'PASS portable Windows Embed SDK metadata, ABI, dependencies, version, source and tamper checks'
}finally{
    Close-BeRunCache $folder
}
