#requires -Version 7.7
# Exercise fresh identities, archive boundaries and offline reuse in private directories.
param([string]$Engine=(Split-Path $PSScriptRoot))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/tests/DemoFixture.ps1"
$be="$Engine/tools/be.ps1"
function Invoke-FixtureZip([string]$Path,[string]$Name,[string]$Digest) {
    $server=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $server.Start()
    $job=Start-ThreadJob -ArgumentList $server,$Path -ScriptBlock {
        param($server,$file)
        $client=$server.AcceptTcpClientAsync().WaitAsync([timespan]::FromSeconds(15)).GetAwaiter().GetResult()
        try {
            $stream=$client.GetStream()
            $reader=[IO.StreamReader]::new($stream)
            while ($reader.ReadLine()) {}
            $zip=[IO.File]::ReadAllBytes($file)
            $headers=[Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nConnection: close`r`nContent-Length: $($zip.Length)`r`n`r`n")
            $stream.Write($headers)
            $stream.Write($zip)
        } finally { $client.Dispose() }
    }
    try {
        & $be template init --http "http://127.0.0.1:$($server.LocalEndpoint.Port)/game.zip" "$base/$Name" --sha256 $Digest
    } finally {
        $server.Stop()
        Remove-Job $job -Force
    }
}
function Reject-Template([scriptblock]$Attempt,[string]$Message) {
    try { $null=& $Attempt } catch { if ($_.Exception.Message -notlike "$Message*") {throw}; return }
    throw "Expected rejection: $Message"
}
$run=New-BeRunCache
$old=@($env:BLACKENGINE_RUNTIME_ROOT,$env:BLACKENGINE_OFFLINE)
try {
    $base=$run.FullName
    $env:BLACKENGINE_RUNTIME_ROOT="$base/private"
    $env:BLACKENGINE_OFFLINE='1'
    Reject-Template { & $be demo init demo2d "$base/absent" } 'Offline and no cached demo'
    Copy-BeDemoFixture (Split-Path $PSScriptRoot) $Engine demo2d
    $project="$base/original"
    $null=& $be demo init demo2d $project
    Reject-Template { & $be template init demo2d $project } 'Destination already exists'
    $before=& "$Engine/tools/player-identity.ps1" -Project $project
    [void][IO.Directory]::CreateDirectory("$project/dist")
    [IO.File]::WriteAllText("$project/dist/game.apk",'excluded')
    [IO.File]::WriteAllText("$project/.env",'excluded')
    $zip="$base/fixture.zip"
    [IO.Compression.ZipFile]::CreateFromDirectory($project,$zip,[IO.Compression.CompressionLevel]::Fastest,$true)
    $env:BLACKENGINE_OFFLINE=$null
    Reject-Template { Invoke-FixtureZip $zip 'bad-hash' ('0'*64) } 'Template archive SHA-256 mismatch'
    $new=Invoke-FixtureZip $zip '我的项目' (Get-FileHash $zip).Hash | ConvertFrom-Json
    $after=& "$Engine/tools/player-identity.ps1" -Project "$base/我的项目" -RequireGraph
    if ($before.applicationId -eq $after.applicationId -or $new.name -cne '我的项目' -or $after.title -cne $new.name -or
        [IO.Path]::Exists("$base/我的项目/.env") -or [IO.Path]::Exists("$base/我的项目/dist") -or
        (Get-FileHash "$project/assets/main.scene").Hash -cne (Get-FileHash "$base/我的项目/assets/main.scene").Hash) {
        throw 'Incorrect identity, scene bytes or imported files'
    }
    $bad=[IO.Compression.ZipFile]::Open($zip,[IO.Compression.ZipArchiveMode]::Update)
    try { $null=$bad.CreateEntry('original/../escape') } finally { $bad.Dispose() }
    Reject-Template { Invoke-FixtureZip $zip 'unsafe' (Get-FileHash $zip).Hash } 'Unsafe template path'
    foreach ($leaf in 'absent','unsafe','escape','bad-hash') {
        if ([IO.Path]::Exists("$base/$leaf")) {throw "Partial output: $leaf"}
    }
    if (Get-ChildItem $base -Filter '.be-template-*' -Force) {throw 'Leaked template staging'}
    'PASS template init, offline cache, ZIP, checksum, identity, filtering, traversal and cleanup'
} finally {
    $env:BLACKENGINE_RUNTIME_ROOT,$env:BLACKENGINE_OFFLINE=$old
    Close-BeRunCache $run
}
