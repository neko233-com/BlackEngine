#requires -Version 7.7
# Materialize a new project. No project manifest, setup script, or Git hook is executed.
param([string[]]$Tokens)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$engine=Split-Path $PSScriptRoot
. "$PSScriptRoot/bootstrap/runtime.ps1"
$usage='be template init SOURCE NEW_DIRECTORY [--http | --git] [--sha256 ZIP_HASH]'
$pos=@()
$mode=''
$hash=''
for ($i=0;$i -lt $Tokens.Count;$i++) {
    switch -CaseSensitive ($Tokens[$i]) {
        '--demo' { continue }
        '--git'  { if ($mode) {throw $usage}; $mode='git' }
        '--http' { if ($mode) {throw $usage}; $mode='http' }
        '--sha256' {
            $i++
            if ($hash -or $i -ge $Tokens.Count -or $Tokens[$i] -notmatch '\A[0-9a-f]{64}\z') {throw $usage}
            $hash=$Tokens[$i]
        }
        default { if ($Tokens[$i].StartsWith('--')) {throw $usage}; $pos+=$Tokens[$i] }
    }
}
if ($pos.Count -eq 3 -and $pos[0] -in 'git','http','demo') {
    if ($pos[0] -ne 'demo') {if ($mode) {throw $usage}; $mode=$pos[0]}
    $pos=$pos[1..2]
}
if ($pos.Count -ne 2) {throw $usage}
$source=$pos[0]
$dest=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($pos[1]))
$parent=[IO.Path]::GetDirectoryName($dest)
$name=[IO.Path]::GetFileName($dest)
if (!$parent -or ![IO.Directory]::Exists($parent) -or !$name.Trim() -or $name.Length -gt 80 -or
    $name -match '[\x00-\x1f<>:"|?*]|[. ]$|^(con|prn|aux|nul|com[1-9]|lpt[1-9])$') {throw 'Invalid project name or missing parent directory'}
Assert-BeRuntimePath $parent
if ([IO.Path]::Exists($dest)) {throw "Destination already exists: $dest"}
for ($dir=$parent;$dir;$dir=[IO.Path]::GetDirectoryName($dir)) {
    if ([IO.File]::Exists("$dir/blackengine.project.json")) {throw 'Nested projects are not allowed'}
}
$relative=[IO.Path]::GetRelativePath($engine,$dest).Replace('\','/')
if (![IO.Path]::IsPathRooted($relative) -and $relative -cnotmatch '^(?:\.\./|build/|\.wang-tmp/be-guard/run-[0-9a-f]{32}/)') {
    throw 'Create projects outside the engine source tree'
}

# Legacy local render presets remain usable offline in a development checkout.
if ($source -in '2d','3d','hd2d','demo2d','demo3d') {
    if ($hash) {throw 'Catalog entries already carry their own locked file hashes'}
    . "$engine/templates/render-presets.ps1"
    $profile=Get-BeRenderPreset ($source -replace '^demo','')
    $cached=$mode -or $source -like 'demo*' -or [IO.File]::Exists("$engine/distribution.json") -or
        ![IO.File]::Exists("$engine/templates/sources/$($profile.source).sha256")
    if ($cached) {
        if (!$mode) {$mode='http'}
        $null=& "$PSScriptRoot/demo-source.ps1" -Action Fetch -Name $profile.source -Transport $mode
    }
    & "$PSScriptRoot/templates.ps1" -Action Create -Id $profile.source -Project $dest -ScenePreset gameplay -RenderPreset $profile.id -CachedDemo:$cached
    return
}

function Save-TemplateZip([uri]$Uri,[string]$File) {
    $client=[Net.Http.HttpClient]::new()
    $timeout=[Threading.CancellationTokenSource]::new([TimeSpan]::FromMinutes(3))
    try {
        $reply=$client.GetAsync($Uri,[Net.Http.HttpCompletionOption]::ResponseHeadersRead,$timeout.Token).GetAwaiter().GetResult()
        try {
            $null=$reply.EnsureSuccessStatusCode()
            if ($Uri.Scheme -eq 'https' -and $reply.RequestMessage.RequestUri.Scheme -ne 'https') {throw 'Insecure archive redirect'}
            if ($reply.Content.Headers.ContentLength -gt 512MB) {throw 'Oversize template download'}
            $stream=[IO.File]::Open($File,[IO.FileMode]::CreateNew)
            try {
                $body=$reply.Content.ReadAsStream()
                $buffer=[byte[]]::new(65536)
                while (($n=$body.ReadAsync($buffer,0,$buffer.Length,$timeout.Token).GetAwaiter().GetResult()) -gt 0) {
                    if ($stream.Position+$n -gt 512MB) {throw 'Oversize template download'}
                    $stream.Write($buffer,0,$n)
                }
            } finally { $stream.Dispose() }
        } finally { $reply.Dispose() }
    } finally { $timeout.Dispose(); $client.Dispose() }
    if ($hash -and (Get-FileHash -LiteralPath $File).Hash -ine $hash) {throw 'Template archive SHA-256 mismatch'}
}

function Export-TemplateGit([string]$Url,[string]$File,[string]$Revision) {
    $git=(Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $repo="$work/source.git"
    $options=@('-c',"core.hooksPath=$work/no-hooks",'-c','protocol.allow=never','-c','protocol.https.allow=always','-c','protocol.http.allow=always')
    $PSNativeCommandUseErrorActionPreference=$true
    & $git @options init --quiet --bare $repo
    & $git @options -C $repo fetch --quiet --depth=1 --no-tags --no-recurse-submodules $Url $Revision
    & $git @options -C $repo archive --format=zip --output=$File FETCH_HEAD
}

function Expand-Template([string]$Zip,[string]$Directory) {
    $archive=[IO.Compression.ZipFile]::OpenRead($Zip)
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    try {
        if ($archive.Entries.Count -gt 30000) {throw 'Too many template entries'}
        $prefix=''
        if (!$archive.GetEntry('wang.toml')) {
            $roots=@($archive.Entries | Where-Object FullName -CMatch '^[^/]+/wang\.toml$')
            if ($roots.Count -ne 1) {throw 'Expected a single project with wang.toml'}
            $prefix=$roots[0].FullName.Split('/')[0]+'/'
        }
        $size=0L
        foreach ($entry in $archive.Entries) {
            $path=$entry.FullName
            $kind=($entry.ExternalAttributes -shr 16) -band 0xf000
            if ($kind -notin 0,0x4000,0x8000 -or ($entry.ExternalAttributes -band 0x400) -or
                $path -match '(^/|[\\:\x00-\x1f]|//|(^|/)\.{1,2}(/|$)|[. ](/|$))' -or
                !$path.StartsWith($prefix,[StringComparison]::Ordinal)) {throw "Unsafe template path: $path"}
            if (!$entry.Name) {continue}
            $path=$path.Substring($prefix.Length)
            if ($path -match '^(build|dist|target|\.wang-tmp|\.github|\.agents|\.opencode|\.codex)/|(^|/)(\.git|\.env(\..+)?|AGENTS\.md|\.gitmodules)(/|$)|\.(apk|ipa|aab|pem|key|pfx|p12|keystore|jks)$|^player\.settings\.json$') {continue}
            if (!$seen.Add($path.Normalize()) -or $path -match '(^|/)(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|/|$)') {throw "Conflicting template path: $path"}
            $size+=$entry.Length
            if ($size -gt 1GB -or $entry.Length -gt 256MB) {throw 'Oversize template'}
            $target=Join-Path $Directory $path
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$target,$false)
        }
    } finally { $archive.Dispose() }
}

function Copy-StandaloneDemo([string]$Id,[string]$Folder,[string]$To) {
    $demo=& "$PSScriptRoot/demo-source.ps1" -Action Fetch -Name $Id -Transport $mode
    foreach ($file in $catalog.demos[$Id].Keys) {
        $target=Join-Path $To $file
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        [IO.File]::Copy("$($demo.root)/$file",$target)
        if ((Get-BeRuntimeHash $target) -cne $catalog.demos[$Id][$file]) {throw "Changed demo file: $file"}
    }
    if ($Id -eq 'mario') {
        [IO.File]::WriteAllText("$To/wang.toml","[package]`nname = `"platformer`"`nversion = `"0.1.0`"`nentry = `"src/game/RunMario.wang`"`n")
        return
    }
    # The archive stays immutable. Bind the new project's GUI and its local
    # dependencies to one editor revision before publishing the new tree.
    . "$PSScriptRoot/resolve-gui.ps1"
    $editorManifest=[IO.File]::ReadAllText("$engine/editor/wang.toml")
    $pin=Read-BeGuiPin $editorManifest ([IO.File]::ReadAllText("$engine/editor/wang.lock"))
    $line=(Read-BeGuiBinding $editorManifest).Line
    foreach ($file in $catalog.demos[$Id].Keys) {
        if (!$file.EndsWith('/wang.toml')) {continue}
        $target=Join-Path $To $file
        $body=[IO.File]::ReadAllText($target)
        if ($file -cne "$Folder/wang.toml" -and $body -cnotmatch '(?m)^[ \t]*gui[ \t]*=') {continue}
        $old=Read-BeGuiBinding $body
        $updatedManifest=$body.Replace($old.Line,$line)
        $lockFile=[IO.Path]::ChangeExtension($target,'lock')
        if ($file -ceq "$Folder/wang.toml" -or [IO.File]::Exists($lockFile)) {
            $lock=[IO.File]::ReadAllText($lockFile)
            $prior=Read-BeGuiPin $body $lock
            $row=[regex]::Match($lock,'(?m)^name = "gui"\r?\ngit = "[^"]+"\r?\nselector = "tag"\r?\ntag = "[^"]+"\r?\ncommit = "[0-9a-f]{40}"\r?$')
            if (!$row.Success) {throw "Invalid GUI lock in demo $Id"}
            $updated=$row.Value.Replace($prior.Tag,$pin.Tag).Replace($prior.Commit,$pin.Commit)
            $lock=$lock.Replace($row.Value,$updated)
            $resolved=Read-BeGuiPin $updatedManifest $lock
            if ($resolved.Commit -cne $pin.Commit) {throw "GUI lock mismatch in demo $Id"}
            [IO.File]::WriteAllText($lockFile,$lock)
        }
        [IO.File]::WriteAllText($target,$updatedManifest)
    }
    # Retain shared imports in their original relative layout.
    $manifest=[IO.File]::ReadAllText("$To/$Folder/wang.toml")
    $manifest=[regex]::Replace($manifest,'(entry|path)\s*=\s*"([^"]+)"',{
        param($hit)
        $full=[IO.Path]::GetFullPath($hit.Groups[2].Value,"$To/$Folder")
        $hit.Groups[1].Value+' = "'+[IO.Path]::GetRelativePath($To,$full).Replace('\','/')+'"'
    })
    [IO.File]::WriteAllText("$To/wang.toml",$manifest)
    [IO.File]::Copy("$To/$Folder/wang.lock","$To/wang.lock")
}

$standalone=@{mario='src/game';'field-guide'='packages/asset-library/examples/field-guide';pet='packages/DesktopPetFramework/demo';dungeon='packages/BlackEngine-Dungeon2D/demo';reef='examples/TidalGarden'}
$catalog=Get-Content "$engine/templates/demos.lock.json" -Raw | ConvertFrom-Json -AsHashtable
$games=$catalog.projects
$work=Join-Path $parent ('.be-template-'+[guid]::NewGuid().ToString('N'))
$stage=[IO.Directory]::CreateDirectory("$work/project").FullName
try {
    if ($standalone.ContainsKey($source)) {
        if ($hash) {throw 'Catalog entries already carry their own locked file hashes'}
        if (!$mode) {$mode='http'}
        Copy-StandaloneDemo $source $standalone[$source] $stage
    } else {
        if ($env:BLACKENGINE_OFFLINE -eq '1') {throw 'Downloading a remote project requires network access'}
        $revision='HEAD'
        if ($games.ContainsKey($source)) {
            $repo=$games[$source].repo
            $revision=$games[$source].revision
            if ($repo -cnotmatch '\A[\w.-]+\z' -or $revision -cnotmatch '\A[a-f0-9]{40}\z') {throw 'Invalid demo project lock'}
            $source=if ($mode -eq 'http') {"https://codeload.github.com/neko233-com/$repo/zip/$revision"} else {"https://github.com/neko233-com/$repo.git"}
        }
        if (!$mode) {$mode=if ($source -match '\.zip($|\?)|/zip/') {'http'} else {'git'}}
        $uri=$null
        if (![uri]::TryCreate($source,[UriKind]::Absolute,[ref]$uri) -or $uri.Scheme -notin 'http','https' -or
            !$uri.Host -or $uri.UserInfo -or $uri.Fragment) {throw $usage}
        $zip="$work/project.zip"
        if ($mode -eq 'git') {
            if ($hash) {throw '--sha256 applies to HTTP ZIP files'}
            Export-TemplateGit $uri.AbsoluteUri $zip $revision
        } else { Save-TemplateZip $uri $zip }
        Expand-Template $zip $stage
    }
    $manifest="$stage/blackengine.project.json"
    if ([IO.File]::Exists($manifest)) {
        $null=& "$PSScriptRoot/project-graph.ps1" -Project $stage
        $meta=Get-Content $manifest -Raw | ConvertFrom-Json -AsHashtable -DateKind String
        if ($meta.entry -cne 'src/main.wang' -or ![IO.File]::Exists("$stage/src/main.wang") -or
            $meta.template -cnotin 'demo2d','demo3d' -or ($meta.Contains('gameplay') -and
            ($meta.gameplay -cnotin 'src/gameplay.wang','src/GamePlay.wang' -or ![IO.File]::Exists("$stage/$($meta.gameplay)")))) {
            throw 'Unsupported BlackEngine project entry'
        }
        [IO.File]::WriteAllText("$stage/project.toml",'[project]'+[char]10+'manifest = "blackengine.project.json"'+[char]10)
        $meta.name=$name
        $meta | ConvertTo-Json -Depth 64 | Set-Content -LiteralPath $manifest
        $settings=& "$PSScriptRoot/read-game-settings.ps1" -Project $stage
        $settings.format='be.game/1'
        $settings.title=$name
        $settings | ConvertTo-Json | Set-Content -LiteralPath "$stage/game.settings.json"
        $null=& "$PSScriptRoot/player-identity.ps1" -Project $stage -Initialize
        if ($revision -ne 'HEAD' -and $meta.Contains('gameplay') -and ![IO.Path]::Exists("$stage/src/Logger.wang")) {
            # The original locked games predate the Player log export.
            [IO.File]::Copy("$engine/src/core/Logger.wang","$stage/src/Logger.wang")
            $entry="$stage/$($meta.gameplay)"
            $body=[IO.File]::ReadAllText($entry)
            $body='import "Logger.wang" as Logger;'+[char]10+$body.Replace('Io.Println(','Logger.Info(')
            $body+=[char]10+'pub fn PlayerLogs(mask: int64) -> string { return Logger.TakeLogs(mask); }'+[char]10
            [IO.File]::WriteAllText($entry,$body)
        }
        if (![IO.File]::Exists("$stage/logger.settings.json")) {
            (& "$PSScriptRoot/read-logger-settings.ps1").settings | ConvertTo-Json | Set-Content -LiteralPath "$stage/logger.settings.json"
        }
        $null=& "$PSScriptRoot/read-logger-settings.ps1" -Project $stage
        [IO.File]::Copy("$engine/templates/PROJECT-DESKTOP-AGENTS.md","$stage/AGENTS.md")
    } else {
        $toml=Get-Item -LiteralPath "$stage/wang.toml"
        if ($toml.Length -gt 64KB -or [IO.File]::ReadAllText($toml.FullName) -cnotmatch '(?m)^\s*entry\s*=\s*"((?:[\w-]+/)*[\w.-]+\.wang)"\s*$' -or
            ![IO.File]::Exists("$stage/$($Matches[1])")) {throw 'Expected a Wang project with a local entry'}
        $meta=[ordered]@{format='wang';name=$name;entry=$Matches[1]}
    }
    [IO.Directory]::Move($stage,$dest)
    $meta | ConvertTo-Json -Depth 64 -Compress
} finally {
    if ([IO.Directory]::Exists($work)) { [IO.Directory]::Delete($work,$true) }
}
