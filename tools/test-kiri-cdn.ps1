#requires -Version 7.7
# A successful receipt is local to this checkout. Unchanged inputs never
# launch a container, fetch dependencies or contact Docker.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
$files=@(
    'tools/test-kiri-cdn.ps1','editor/tests/kiri-cdn.ps1','editor/tests/cdn-sftp.ps1',
    'editor/tests/build-config.ps1','editor/tests/cdn-upload.ps1','editor/examples/cdn/cdn.json',
    'editor/tools/build-config.ps1','editor/tools/build-helpers.ps1','editor/tools/build-nodes.ps1',
    'editor/tools/cdn-upload.ps1','editor/tools/cdn-rclone.ps1','editor/tools/cdn-ssh.ps1',
    'editor/tools/cdn-aliyun-cache.ps1','editor/tools/cdn-local.ps1',
    'tools/hot-server.mjs','tools/hot-server.ps1','tools/assetbundle.mjs','web/assetbundle.mjs',
    'tools/mini-game.ps1','tools/publish-bundle.ps1','tools/texture-import.mjs','web/audio.mjs','web/logger.mjs',
    'minigame/package.mjs','minigame/asset-bundle.mjs','minigame/asset-plan.mjs','minigame/settings.mjs',
    'minigame/runtime/asset-bundle.js','minigame/runtime/sha256.js','minigame/runtime/post.js','minigame/runtime/package.json'
)
function Get-InputKey {
    $lines=foreach ($file in $files) {
        $item=Get-Item -LiteralPath "$root/$file" -Force
        if ($item.LinkType -or $item.PSIsContainer) {throw "Invalid Kiri input: $file"}
        "$file $((Get-FileHash -LiteralPath $item.FullName).Hash)"
    }
    [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($lines -join "`n")))
}
$key=Get-InputKey
$cache=[IO.Directory]::CreateDirectory("$root/build/kiri-cdn-tools")
if ($cache.LinkTarget -or $cache.Parent.LinkTarget) {throw 'Linked Kiri cache'}
$receipt="$($cache.FullName)/$key.json"
if ([IO.File]::Exists($receipt)) {
    try {
        $result=[IO.File]::ReadAllText($receipt) | ConvertFrom-Json -AsHashtable
        if ($result.ok -is [bool] -and $result.ok -and $result.key -ceq $key -and
            $result.target -ceq 'kiri-linux-x64' -and $result.readback -cmatch '^[A-F0-9]{64}$') {
            $result.cached=$true
            $result | ConvertTo-Json -Compress
            return
        }
    } catch {Write-Verbose 'Ignoring invalid CDN receipt'}
}
function Get-Archive([string]$Url,[string]$Hash) {
    $file=Join-Path $cache.FullName ([IO.Path]::GetFileName($Url))
    if (![IO.File]::Exists($file)) {
        $tmp="$file.$([guid]::NewGuid()).tmp"
        try {
            Invoke-WebRequest -Uri $Url -OutFile $tmp -ConnectionTimeoutSeconds 30 -OperationTimeoutSeconds 180
            if ((Get-FileHash $tmp).Hash -ne $Hash) {throw 'Archive download failed checksum verification'}
            [IO.File]::Move($tmp,$file)
        } finally {[IO.File]::Delete($tmp)}
    }
    if ((Get-Item -LiteralPath $file).LinkType -or (Get-FileHash -LiteralPath $file).Hash -ne $Hash) {
        throw "Unexpected archive checksum: $file"
    }
    return $file
}
function Invoke-KiriDocker([string[]]$Parameters) {
    & docker --context kiri @Parameters
    if ($LASTEXITCODE) {throw "Kiri docker $($Parameters[0]) failed"}
}
$image=Invoke-KiriDocker @('image','inspect','--format','{{.Id}}','blackengine-kiri-linux:local')
if ($image -cnotmatch '^sha256:[0-9a-f]{64}$') {throw 'Missing Kiri Linux image'}
$node=Get-Archive 'https://nodejs.org/dist/v22.22.0/node-v22.22.0-linux-x64.tar.xz' '9aa8e9d2298ab68c600bd6fb86a6c13bce11a4eca1ba9b39d79fa021755d7c37'
$rclone=Get-Archive 'https://downloads.rclone.org/v1.76.1/rclone-v1.76.1-linux-amd64.zip' '76e009a1d5d9325eeec3f9e0f6140c48f7b06a8cc66cec4d8ce8f1024ffa6c31'
$job='be-cdn-'+[guid]::NewGuid().ToString('N')
$stage=[IO.Directory]::CreateDirectory("$root/build/$job").FullName
$created=$false
try {
    foreach ($file in $files) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$stage/$file"))
        [IO.File]::Copy("$root/$file","$stage/$file")
    }
    [void][IO.Directory]::CreateDirectory("$stage/bin")
    & tar -xf $node -C "$stage/bin" --strip-components=2 node-v22.22.0-linux-x64/bin/node
    if ($LASTEXITCODE) {throw 'Node extraction failed'}
    $zip=[IO.Compression.ZipFile]::OpenRead($rclone)
    try {[IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry('rclone-v1.76.1-linux-amd64/rclone'),"$stage/bin/rclone")}
    finally {$zip.Dispose()}
    $command='mkdir /tmp/cdn && cp -R /work/. /tmp/cdn/ && cd /tmp/cdn && chmod +x bin/node bin/rclone && exec pwsh -NoProfile -NonInteractive -File editor/tests/kiri-cdn.ps1'
    $null=Invoke-KiriDocker @('create','--name',$job,'--network','none','--cap-drop','ALL',
        '--security-opt','no-new-privileges','-e','BE_CDN_KIRI=1','--workdir','/work',$image,'sh','-c',$command)
    $created=$true
    $null=Invoke-KiriDocker @('cp',"$stage/.",($job+':/work'))
    $output=@(Invoke-KiriDocker @('start','-a',$job) | ForEach-Object {Write-Verbose $_;$_})
    if (($output -join "`n") -cnotmatch '(?m)^BE_CDN_OK ([A-F0-9]{64})\s*$') {throw 'No matching S3 / HTTP readback'}
    $digest=$Matches[1]
    if ((Get-InputKey) -cne $key) {throw 'CDN inputs changed during verification'}
    $result=[ordered]@{ok=$true;target='kiri-linux-x64';key=$key;image=$image;cached=$false
        checkedAt=[DateTime]::UtcNow.ToString('o');readback=$digest;checks=@($output | Where-Object { $_ -clike 'PASS *' })}
    $json=$result | ConvertTo-Json -Depth 4 -Compress
    [IO.File]::WriteAllText("$stage/receipt.json",$json)
    [IO.File]::Move("$stage/receipt.json",$receipt,$true)
    $json
} finally {
    if ($created) {$null=Invoke-KiriDocker @('rm','-f',$job)}
    [IO.Directory]::Delete($stage,$true)
}
