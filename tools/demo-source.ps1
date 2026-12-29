#requires -Version 7.7
# Fetching is explicit. The lock contains data paths only. No checkout, hooks,
# submodules, project code or scripts from the downloaded tree are run.
param([Parameter(Mandatory)][string]$Name,
      [string]$Destination,
      [ValidateSet('Status','Require','Fetch','Stage')][string]$Action='Status',
      [ValidateSet('http','git')][string]$Transport='http',
      [string]$Origin='https://github.com/neko233-com/BlackEngine.git')
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
$lock=Get-Content -LiteralPath "$PSScriptRoot/../templates/demos.lock.json" -Raw | ConvertFrom-Json -AsHashtable
$rev=$lock.revision
if ($rev -cnotmatch '^[a-f0-9]{40}$' -or $Name -cnotmatch '^[a-z0-9-]+$' -or !$lock.demos.Contains($Name)) {
    throw "Select a demo: $($lock.demos.Keys -join ', ')"
}
$files=$lock.demos[$Name]
foreach ($leaf in $files.Keys) {
    if ($leaf -cnotmatch '^(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-][A-Za-z0-9_.-]*$' -or $files[$leaf] -cnotmatch '^[a-f0-9]{64}$') {
        throw "Invalid demo lock entry: $leaf"
    }
}
$base=Join-Path (Get-BeInstalledData) "demos/$rev"
$dest=Join-Path $base $Name
function Test-DemoSource([string]$Directory) {
    Assert-BeRuntimePath $Directory
    if (![IO.Directory]::Exists($Directory)) {return $false}
    foreach ($leaf in $files.Keys) {
        $file=Join-Path $Directory $leaf
        Assert-BeRuntimePath $file
        if (![IO.File]::Exists($file) -or [IO.FileInfo]::new($file).Length -gt 4MB -or
            (Get-BeRuntimeHash $file) -cne $files[$leaf]) {throw "Invalid cached demo file: $file"}
    }
    return $true
}
function Save-DemoFile([string]$Leaf,[byte[]]$Bytes) {
    if ($Bytes.Length -gt 4MB -or [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($Bytes)) -cne $files[$Leaf]) {
        throw "Demo hash mismatch: $Leaf"
    }
    $path=Join-Path $pending $Leaf
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    [IO.File]::WriteAllBytes($path,$Bytes)
}
function Get-DemoHttp {
    $url=if ($Origin -ceq 'https://github.com/neko233-com/BlackEngine.git') {
        'https://raw.githubusercontent.com/neko233-com/BlackEngine'
    }else{$Origin.TrimEnd('/')}
    $client=[Net.Http.HttpClient]::new()
    $client.MaxResponseContentBufferSize=4MB
    $client.Timeout=[TimeSpan]::FromSeconds(35)
    try {
        $names=@($files.Keys)
        for ($i=0;$i -lt $names.Count;$i+=6) {
            $requests=@{}
            foreach ($leaf in $names[$i..[Math]::Min($i+5,$names.Count-1)]) {
                $requests[$leaf]=$client.GetByteArrayAsync("$url/$rev/$leaf")
            }
            foreach ($leaf in $requests.Keys) {
                Save-DemoFile $leaf ($requests[$leaf].GetAwaiter().GetResult())
            }
        }
    } finally { $client.Dispose() }
}
function Get-DemoGit {
    $git=(Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $repo="$work/source.git"
    $zip="$work/files.zip"
    $opts=@('-c',"core.hooksPath=$work/no-hooks",'-c','protocol.allow=never','-c','protocol.https.allow=always','-c','protocol.http.allow=always')
    $PSNativeCommandUseErrorActionPreference=$true
    & $git @opts init --bare --quiet $repo
    & $git @opts -C $repo remote add origin $Origin
    & $git @opts -C $repo fetch --quiet --depth=1 --no-tags --no-recurse-submodules --filter=blob:none origin $rev
    & $git @opts -C $repo archive --format=zip --output=$zip $rev -- @($files.Keys)
    $archive=[IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($leaf in $files.Keys) {
            $entry=$archive.GetEntry($leaf)
            if (!$entry -or $entry.Length -gt 4MB) {throw "Missing or oversized Git entry: $leaf"}
            $bytes=[byte[]]::new($entry.Length)
            $inputStream=$entry.Open()
            try { $inputStream.ReadExactly($bytes) } finally { $inputStream.Dispose() }
            Save-DemoFile $leaf $bytes
        }
    } finally { $archive.Dispose() }
}
$cached=Test-DemoSource $dest
if (!$cached -and $Action -cin 'Require','Stage') {throw "Run be demo fetch $Name to download this demo first."}
if (!$cached -and $Action -ceq 'Fetch') {
    if ($env:BLACKENGINE_OFFLINE -ceq '1') {throw "Offline and no cached demo: $Name"}
    if ($Origin -cnotmatch '^https://[a-zA-Z0-9.-]+(:[0-9]+)?/[a-zA-Z0-9._/-]+$' -and
        $Origin -cnotmatch '^http://127\.0\.0\.1:[0-9]{1,5}(/[a-zA-Z0-9._/-]*)?$') {throw 'Use an HTTPS origin or a loopback HTTP mirror'}
    [void][IO.Directory]::CreateDirectory($base)
    $work=[IO.Directory]::CreateDirectory("$base/.download-$([guid]::NewGuid().ToString('N'))").FullName
    try {
        $pending=[IO.Directory]::CreateDirectory("$work/ready").FullName
        if ($Transport -eq 'git') { Get-DemoGit } else { Get-DemoHttp }
        if (!(Test-DemoSource $pending)) {throw 'Incomplete demo download'}
        try { [IO.Directory]::Move($pending,$dest) }
        catch { if (!(Test-DemoSource $dest)) {throw} }
    } finally { [IO.Directory]::Delete($work,$true) }
}
if ($Action -ceq 'Stage') {
    # Only copy the pinned files. Bind GUI projects to the installed Editor's
    # verified GUI in a disposable build directory, leaving both locks intact.
    if (!$Destination -or [IO.Path]::Exists($Destination)) {throw 'Expected a fresh demo build directory'}
    . "$PSScriptRoot/resolve-gui.ps1"
    $gui=Get-BeBundledGuiRoot -Editor "$PSScriptRoot/../editor" -WangHome $env:WANG_HOME -Bundle (Get-BeInstalledBundle)
    if (!$gui) {throw 'Prepare the installed toolchain before building demos'}
    foreach ($leaf in $files.Keys) {
        $target=Join-Path $Destination $leaf
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        $bytes=[IO.File]::ReadAllBytes("$dest/$leaf")
        if ([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes)) -cne $files[$leaf]) {throw "Changed demo file: $leaf"}
        if ($leaf.EndsWith('/wang.toml')) {
            $text=[Text.Encoding]::UTF8.GetString($bytes)
            if ($text -cmatch '(?m)^gui\s*=') {
                $relative=[IO.Path]::GetRelativePath([IO.Path]::GetDirectoryName($target),"$Destination/gui").Replace('\','/')
                $binding=Read-BeGuiBinding $text
                $body=$text.Replace($binding.Line,('gui = { path = "'+$relative+'" }'))
                $bytes=[Text.Encoding]::UTF8.GetBytes($body)
            }
        }
        [IO.File]::WriteAllBytes($target,$bytes)
    }
    foreach ($leaf in Get-BeGuiRuntimeFiles $gui -SourcesOnly:(![IO.Directory]::Exists("$gui/fonts"))) {
        if ($leaf -ceq 'wang.toml' -or $leaf.EndsWith('.wang')) {
            $target="$Destination/gui/$leaf"
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
            [IO.File]::Copy("$gui/$leaf",$target)
        }
    }
    return
}
[pscustomobject]@{name=$Name;revision=$rev;root=$dest;available=($cached -or $Action -ceq 'Fetch');cacheHit=$cached}
