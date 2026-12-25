#requires -Version 7.7
# Canonical github.com URL -> multi-channel mirror translation, speed probing and failover.
# HTTPS only, no credentials, no silent fallback outside the declared channel set.
[CmdletBinding()]
param(
    [ValidateSet('Probe', 'Translate', 'Resolve', 'GitClone', 'Download')][string]$Action = 'Probe',
    [string]$Url = 'https://github.com/neko233-com/vbuilder.git',
    [string]$OutFile = '',
    [string]$Branch = 'main',
    [int]$TimeoutSeconds = 6,
    [int]$CloneTimeoutSeconds = 600,
    [switch]$Offline,
    [string[]]$Channels = @(),
    [string]$ProbeUrl = 'https://github.com/neko233-com/vbuilder/raw/main/README.md',
    [hashtable]$ProbeTimings = @{},
    [string]$MirrorEnv = '',
    [switch]$AllowLocalTestChannels
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if (-not (Test-Path 'variable:global:BE_GITHUB_MIRROR_CACHE')) { $global:BE_GITHUB_MIRROR_CACHE = @{} }
$script:BeMirrorCache = $global:BE_GITHUB_MIRROR_CACHE
$script:MirrorSchema = 'blackengine.github-mirror/1'
$script:CanonicalBase = 'https://github.com/'
$script:DefaultTemplates = @(
    [ordered]@{ name = 'direct'; template = '{url}' }
    [ordered]@{ name = 'ghfast.top'; template = 'https://ghfast.top/{url}' }
    [ordered]@{ name = 'gh-proxy.com'; template = 'https://gh-proxy.com/{url}' }
    [ordered]@{ name = 'ghproxy.net'; template = 'https://ghproxy.net/{url}' }
)

function Remove-BeMirrorSecret([string]$Text) {
    if (!$Text) { return '' }
    $s = [string]$Text
    $s = [regex]::Replace($s, '(?i)(https?://)[^\s/@]+@', '$1[redacted]@')
    $s = [regex]::Replace($s, '(?i)(gh[pousr]_[A-Za-z0-9]{12,}|github_pat_[A-Za-z0-9_]{12,})', '[redacted-token]')
    $s = [regex]::Replace($s, '(?i)([?&](token|access_token|key|sig|password)=)[^&\s]+', '$1[redacted]')
    return $s
}

function Assert-BeMirrorHttps([string]$Value, [string]$Label) {
    if ([string]::IsNullOrWhiteSpace($Value)) { throw "$Label is empty" }
    if ($Value -match '[\s?#@]') { throw "$Label must not contain whitespace, query, fragment or credentials: $(Remove-BeMirrorSecret $Value)" }
    if ($Value -imatch '(gh[pousr]_[A-Za-z0-9]{12,}|github_pat_[A-Za-z0-9_]{12,})') {
        throw "$Label must not contain credentials"
    }
    $u = $null
    if (![Uri]::TryCreate($Value, [UriKind]::Absolute, [ref]$u)) { throw "$Label is not an absolute URL: $Value" }
    if ($u.Scheme -cne 'https' -or $u.Port -ne 443 -or $u.UserInfo) {
        throw "$Label must be plain HTTPS without credentials: $Value"
    }
    return $u
}

function Get-BeMirrorCanonical([string]$Value, [switch]$StrictRepo) {
    $v = $Value.Trim()
    if (!$v) { throw 'Empty GitHub URL' }
    if ($v -inotmatch '^https://github\.com/') {
        throw "Only canonical https://github.com/ URLs are supported: $(Remove-BeMirrorSecret $v)"
    }
    $null = Assert-BeMirrorHttps $v 'Canonical URL'
    $u = [Uri]$v
    if ($u.Host -ine 'github.com') { throw "Canonical host must be github.com: $($u.Host)" }
    $path = $u.AbsolutePath.TrimEnd('/')
    $m = [regex]::Match($path, '^/([A-Za-z0-9][A-Za-z0-9._-]*)/([A-Za-z0-9][A-Za-z0-9._-]*?)(\.git)?(/[A-Za-z0-9._~+/%:-]+)?$')
    if (!$m.Success) { throw "Invalid canonical GitHub path: $path" }
    $owner = $m.Groups[1].Value
    $repo = $m.Groups[2].Value
    $gitSuffix = $m.Groups[3].Value
    $rest = $m.Groups[4].Value
    if ($StrictRepo -and $rest) { throw "Expected a repository URL (OWNER/REPO.git), got: $path" }
    return ($script:CanonicalBase + $owner + '/' + $repo + $gitSuffix + $rest)
}

function Test-BeMirrorLocalTemplate([string]$Template) {
    return ($Template -notmatch '\{url\}' -and [IO.Path]::IsPathRooted($Template) -and $Template -notmatch '[\s?#@]')
}

function Get-BeMirrorTemplateList([string[]]$Injected = @(), [string]$EnvTemplates = '', [switch]$AllowLocalTestChannels) {
    $list = [Collections.Generic.List[object]]::new()
    if ($Injected.Count -gt 0) {
        $idx = 0
        foreach ($entry in $Injected) {
            $idx++
            $parts = $entry.Split('|')
            if ($parts.Count -lt 2 -or $parts.Count -gt 3) {
                throw "Invalid -Channels entry (expected name|template[|probeMs]): $entry"
            }
            $name = $parts[0].Trim()
            $template = $parts[1].Trim()
            if (!$name -or !$template) { throw "Invalid -Channels entry: $entry" }
            $probeSpec = if ($parts.Count -eq 3) { $parts[2].Trim() } else { '' }
            if ($probeSpec -and $probeSpec -inotmatch '^(-?\d+|fail|error)$') {
                throw "Invalid probe spec in -Channels entry: $entry"
            }
            $list.Add([ordered]@{ name = $name; template = $template; probeSpec = $probeSpec })
        }
    } else {
        foreach ($def in $script:DefaultTemplates) {
            $list.Add([ordered]@{ name = [string]$def.name; template = [string]$def.template; probeSpec = '' })
        }
        $extra = if ($EnvTemplates) { $EnvTemplates } else { [Environment]::GetEnvironmentVariable('BE_GITHUB_MIRRORS') }
        if ($extra) {
            $n = 0
            foreach ($raw in ($extra -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
                $n++
                $u = $null
                if (![Uri]::TryCreate($raw.Replace('{url}', 'https://github.com/a/b.git'), [UriKind]::Absolute, [ref]$u)) {
                    throw "Invalid BE_GITHUB_MIRRORS template: $raw"
                }
                $name = "extra-$n-$($u.Host)"
                $list.Add([ordered]@{ name = $name; template = $raw; probeSpec = '' })
            }
        }
    }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $unique = [Collections.Generic.List[object]]::new()
    foreach ($item in $list) {
        $template = [string]$item.template
        if ($AllowLocalTestChannels -and (Test-BeMirrorLocalTemplate $template)) {
            if ($Injected.Count -eq 0) { throw 'Local channel templates require -Channels injection.' }
        } else {
            if (!$template.Contains('{url}')) { throw "Mirror template must contain {url}: $template" }
            if (([regex]::Matches($template, '\{url\}')).Count -ne 1) { throw "Mirror template must contain {url} exactly once: $template" }
            $sample = ConvertTo-BeMirrorUrl 'https://github.com/neko233-com/vbuilder.git' $template
            $null = Assert-BeMirrorHttps $sample 'Mirror channel URL'
        }
        if ($seen.Add([string]$item.name)) { $unique.Add($item) }
    }
    if ($unique.Count -lt 3) { throw "Mirror channel set must contain at least 3 channels (got $($unique.Count))" }
    return @($unique)
}

function ConvertTo-BeMirrorUrl([string]$CanonicalUrl, [string]$Template, [switch]$AllowLocalTestChannels) {
    if ($AllowLocalTestChannels -and (Test-BeMirrorLocalTemplate $Template)) { return $Template }
    $url = $Template.Replace('{url}', $CanonicalUrl)
    $null = Assert-BeMirrorHttps $url 'Translated URL'
    return $url
}

function Get-BeMirrorChannels([string]$CanonicalUrl, [string[]]$Injected = @(), [string]$EnvTemplates = '', [switch]$AllowLocalTestChannels) {
    $channels = [Collections.Generic.List[object]]::new()
    foreach ($tpl in (Get-BeMirrorTemplateList -Injected $Injected -EnvTemplates $EnvTemplates -AllowLocalTestChannels:$AllowLocalTestChannels)) {
        $channels.Add([ordered]@{
            name = [string]$tpl.name
            template = [string]$tpl.template
            url = ConvertTo-BeMirrorUrl $CanonicalUrl ([string]$tpl.template) -AllowLocalTestChannels:$AllowLocalTestChannels
            probeSpec = [string]$tpl.probeSpec
        })
    }
    return @($channels)
}

function Sort-BeMirrorChannels([object[]]$Channels) {
    $ok = @($Channels | Where-Object { $_.probeOk -eq $true } | Sort-Object -Property @{ Expression = { [int]$_.probeMs } }, @{ Expression = { [string]$_.name } })
    $other = @($Channels | Where-Object { $_.probeOk -ne $true })
    return @($ok + $other)
}

function Get-BeMirrorGit {
    foreach ($name in @('git', 'git-next')) {
        foreach ($cmd in (Get-Command $name -All -CommandType Application -ErrorAction SilentlyContinue)) {
            $version = "$(& $cmd.Source --version 2>$null)"
            if ($version -clike 'git version *' -or $version -clike 'git-next version *') { return $cmd.Source }
        }
    }
    throw 'Git is required for -Action GitClone.'
}

function Invoke-BeMirrorGit([string]$Git, [string[]]$GitArgs, [int]$TimeoutSeconds) {
    $psi = [Diagnostics.ProcessStartInfo]::new($Git)
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    foreach ($a in $GitArgs) { $psi.ArgumentList.Add($a) }
    $proc = [Diagnostics.Process]::Start($psi)
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    if (!$proc.WaitForExit($TimeoutSeconds * 1000)) {
        try { $proc.Kill($true) } catch {}
        throw "git $($GitArgs[0]) timed out after ${TimeoutSeconds}s"
    }
    $text = (($outTask.GetAwaiter().GetResult()) + "`n" + ($errTask.GetAwaiter().GetResult())).Trim()
    return [ordered]@{ exit = $proc.ExitCode; text = Remove-BeMirrorSecret $text }
}

function Invoke-BeMirrorProbe([object[]]$Channels, [string]$ProbeTarget, [int]$TimeoutSeconds, [hashtable]$ProbeTimings, [switch]$Offline, [switch]$AllowLocalTestChannels) {
    $results = [Collections.Generic.List[object]]::new()
    foreach ($ch in $Channels) {
        $target = ConvertTo-BeMirrorUrl $ProbeTarget ([string]$ch.template) -AllowLocalTestChannels:$AllowLocalTestChannels
        $ok = $null
        $ms = 0
        $err = ''
        if ($Offline) {
            $ok = $null
            $ms = 0
            $err = 'offline-unmeasured'
        } elseif ([string]$ch.probeSpec -ieq 'fail' -or [string]$ch.probeSpec -ieq 'error') {
            $ok = $false
            $err = 'injected-probe-failure'
        } elseif ([string]$ch.probeSpec) {
            $ms = [int]$ch.probeSpec
            $ok = $true
        } elseif ($ProbeTimings.ContainsKey([string]$ch.name)) {
            $spec = "$($ProbeTimings[[string]$ch.name])".Trim()
            if ($spec -inotmatch '^(-?\d+|fail|error)$') { throw "Invalid ProbeTimings value for $($ch.name): $spec" }
            if ($spec -inotmatch '^-?\d+$' -or [int]$spec -lt 0) { $ok = $false; $err = 'injected-probe-failure' }
            else { $ok = $true; $ms = [int]$spec }
        } else {
            $sw = [Diagnostics.Stopwatch]::StartNew()
            try {
                $resp = Invoke-WebRequest -Uri $target -Method Get -TimeoutSec $TimeoutSeconds -MaximumRedirection 5 `
                    -Headers @{ Range = 'bytes=0-255'; 'User-Agent' = 'BlackEngine-MirrorProbe/1' } -UseBasicParsing -ErrorAction Stop
                $sw.Stop()
                $code = [int]$resp.StatusCode
                $ok = ($code -ge 200 -and $code -lt 400)
                $ms = [int]$sw.ElapsedMilliseconds
                if (!$ok) { $err = "HTTP $code" }
            } catch {
                $sw.Stop()
                $ok = $false
                $ms = [int]$sw.ElapsedMilliseconds
                $err = Remove-BeMirrorSecret $_.Exception.Message
            }
        }
        $results.Add([ordered]@{
            name = [string]$ch.name
            template = [string]$ch.template
            url = [string]$ch.url
            probeUrl = $target
            probeOk = $ok
            probeMs = $ms
            error = $err
        })
    }
    return Sort-BeMirrorChannels @($results)
}

function Get-BeMirrorProbedChannels([string]$CanonicalUrl, [string]$ProbeTarget, [int]$TimeoutSeconds, [switch]$Offline, [switch]$AllowLocalTestChannels) {
    $channelSignature = ($injectedChannels -join '|')
    $probeSignature = (($ProbeTimings.GetEnumerator() | Sort-Object Key | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join '|')
    $cacheKey = "$CanonicalUrl|$ProbeTarget|$TimeoutSeconds|$channelSignature|$probeSignature|$MirrorEnv|$([int][bool]$Offline)|$([int][bool]$AllowLocalTestChannels)"
    if ($script:BeMirrorCache.ContainsKey($cacheKey)) { return @($script:BeMirrorCache[$cacheKey]) }
    $base = Get-BeMirrorChannels $CanonicalUrl -Injected $injectedChannels -EnvTemplates $MirrorEnv -AllowLocalTestChannels:$AllowLocalTestChannels
    $probed = Invoke-BeMirrorProbe $base $ProbeTarget $TimeoutSeconds $ProbeTimings -Offline:$Offline -AllowLocalTestChannels:$AllowLocalTestChannels
    $script:BeMirrorCache[$cacheKey] = $probed
    return @($probed)
}

function New-BeMirrorResult([string]$Act, [object]$Body) {
    $o = [ordered]@{ schema = $script:MirrorSchema; action = $Act }
    foreach ($k in $Body.Keys) { $o[$k] = $Body[$k] }
    return $o
}

function Select-BeMirrorCloneSource([object[]]$Probed, [string]$CanonicalUrl) {
    foreach ($ch in $Probed) {
        if ($ch.probeOk -ne $false) { return [string]$ch.url }
    }
    return $CanonicalUrl
}

function Invoke-BeMirrorClone([string]$CanonicalUrl, [object[]]$Probed, [string]$Dest, [string]$Branch, [int]$TimeoutSeconds) {
    if ([string]::IsNullOrWhiteSpace($Dest)) { throw '-Action GitClone requires -OutFile (destination directory).' }
    if (Test-Path -LiteralPath $Dest) { throw "Clone destination already exists: $Dest" }
    $destFull = [IO.Path]::GetFullPath($Dest)
    $parent = Split-Path -Parent $destFull
    if ($parent -and !(Test-Path -LiteralPath $parent -PathType Container)) { [void][IO.Directory]::CreateDirectory($parent) }
    $git = Get-BeMirrorGit
    $attempts = [Collections.Generic.List[object]]::new()
    foreach ($ch in $Probed) {
        $candidate = [string]$ch.url
        $res = Invoke-BeMirrorGit $git @('clone', '--branch', $Branch, '--single-branch', '--no-tags', $candidate, $destFull) $TimeoutSeconds
        if ($res.exit -eq 0 -and (Test-Path -LiteralPath (Join-Path $destFull '.git'))) {
            $set = Invoke-BeMirrorGit $git @('-C', $destFull, 'remote', 'set-url', 'origin', $CanonicalUrl) 60
            if ($set.exit -ne 0) {
                $attempts.Add([ordered]@{ name = [string]$ch.name; url = $candidate; ok = $false; error = "origin reset failed: $($set.text)" })
                continue
            }
            $origin = (Invoke-BeMirrorGit $git @('-C', $destFull, 'remote', 'get-url', 'origin') 60).text.Trim().Split("`n")[0].Trim()
            if ($origin -cne $CanonicalUrl) { throw "Origin reset did not yield canonical URL: $origin != $CanonicalUrl" }
            $attempts.Add([ordered]@{ name = [string]$ch.name; url = $candidate; ok = $true; error = '' })
            return [ordered]@{
                ok = $true
                canonical = $CanonicalUrl
                mirror = [string]$ch.name
                cloneUrl = $candidate
                origin = $origin
                branch = $Branch
                outFile = $destFull
                attempts = @($attempts)
            }
        }
        $attempts.Add([ordered]@{ name = [string]$ch.name; url = $candidate; ok = $false; error = $res.text })
        if (Test-Path -LiteralPath $destFull) { Remove-Item -LiteralPath $destFull -Recurse -Force -ErrorAction SilentlyContinue }
    }
    throw "GitHub mirror GitClone failed across all $($Probed.Count) channels ($((@($Probed | ForEach-Object { $_.name })) -join ', ')): $($attempts[-1].error)"
}

function Invoke-BeMirrorDownload([string]$CanonicalUrl, [object[]]$Probed, [string]$OutFile, [int]$TimeoutSeconds, [switch]$AllowLocalTestChannels) {
    if ([string]::IsNullOrWhiteSpace($OutFile)) { throw '-Action Download requires -OutFile.' }
    $outFull = [IO.Path]::GetFullPath($OutFile)
    $parent = Split-Path -Parent $outFull
    if ($parent -and !(Test-Path -LiteralPath $parent -PathType Container)) { [void][IO.Directory]::CreateDirectory($parent) }
    $attempts = [Collections.Generic.List[object]]::new()
    foreach ($ch in $Probed) {
        $candidate = [string]$ch.url
        $part = "$outFull.part-$PID"
        try {
            if ($AllowLocalTestChannels -and (Test-BeMirrorLocalTemplate ([string]$ch.template))) {
                [IO.File]::Copy($candidate, $part, $true)
            } else {
                $null = Invoke-WebRequest -Uri $candidate -OutFile $part -TimeoutSec $TimeoutSeconds -MaximumRedirection 5 -UseBasicParsing -ErrorAction Stop
            }
            $len = (Get-Item -LiteralPath $part).Length
            if ($len -le 0) { throw 'empty response body' }
            [IO.File]::Move($part, $outFull, $true)
            $attempts.Add([ordered]@{ name = [string]$ch.name; url = $candidate; ok = $true; error = '' })
            return [ordered]@{
                ok = $true
                canonical = $CanonicalUrl
                mirror = [string]$ch.name
                url = $candidate
                outFile = $outFull
                bytes = $len
                attempts = @($attempts)
            }
        } catch {
            if (Test-Path -LiteralPath $part) { Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue }
            $attempts.Add([ordered]@{ name = [string]$ch.name; url = $candidate; ok = $false; error = Remove-BeMirrorSecret $_.Exception.Message })
        }
    }
    throw "GitHub mirror Download failed across all $($Probed.Count) channels ($((@($Probed | ForEach-Object { $_.name })) -join ', ')): $($attempts[-1].error)"
}

# pwsh -File passes comma-separated array arguments as one string; expand both forms.
$expandedChannels = [Collections.Generic.List[string]]::new()
foreach ($entry in $Channels) {
    foreach ($piece in ($entry -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
        $expandedChannels.Add($piece)
    }
}
$injectedChannels = @($expandedChannels.ToArray())

$canonical = Get-BeMirrorCanonical $Url -StrictRepo:($Action -in @('GitClone'))
$channelList = Get-BeMirrorChannels $canonical -Injected $injectedChannels -EnvTemplates $MirrorEnv -AllowLocalTestChannels:$AllowLocalTestChannels

switch ($Action) {
    'Translate' {
        New-BeMirrorResult 'Translate' ([ordered]@{
            canonical = $canonical
            channelCount = $channelList.Count
            channels = @($channelList | ForEach-Object { [ordered]@{ name = $_.name; template = $_.template; url = $_.url } })
        }) | ConvertTo-Json -Compress -Depth 6
    }
    'Probe' {
        $probeTarget = Get-BeMirrorCanonical $ProbeUrl
        $probed = Get-BeMirrorProbedChannels $canonical $probeTarget $TimeoutSeconds -Offline:$Offline -AllowLocalTestChannels:$AllowLocalTestChannels
        New-BeMirrorResult 'Probe' ([ordered]@{
            canonical = $canonical
            probeUrl = $probeTarget
            offline = [bool]$Offline
            fastest = (@($probed | Where-Object { $_.probeOk -eq $true } | Select-Object -First 1) | ForEach-Object { $_.name })
            channelCount = $probed.Count
            channels = @($probed)
        }) | ConvertTo-Json -Compress -Depth 6
    }
    'Resolve' {
        $probeTarget = Get-BeMirrorCanonical $ProbeUrl
        $probed = Get-BeMirrorProbedChannels $canonical $probeTarget $TimeoutSeconds -Offline:$Offline -AllowLocalTestChannels:$AllowLocalTestChannels
        New-BeMirrorResult 'Resolve' ([ordered]@{
            ok = $true
            canonical = $canonical
            cloneUrl = Select-BeMirrorCloneSource $probed $canonical
            offline = [bool]$Offline
            channels = @($probed)
        }) | ConvertTo-Json -Compress -Depth 6
    }
    'GitClone' {
        $probeTarget = Get-BeMirrorCanonical $ProbeUrl
        $probed = Get-BeMirrorProbedChannels $canonical $probeTarget $TimeoutSeconds -Offline:$Offline -AllowLocalTestChannels:$AllowLocalTestChannels
        $cloned = Invoke-BeMirrorClone $canonical $probed $OutFile $Branch $CloneTimeoutSeconds
        New-BeMirrorResult 'GitClone' $cloned | ConvertTo-Json -Compress -Depth 6
    }
    'Download' {
        $probeTarget = Get-BeMirrorCanonical $ProbeUrl
        $probed = Get-BeMirrorProbedChannels $canonical $probeTarget $TimeoutSeconds -Offline:$Offline -AllowLocalTestChannels:$AllowLocalTestChannels
        $downloaded = Invoke-BeMirrorDownload $canonical $probed $OutFile $TimeoutSeconds -AllowLocalTestChannels:$AllowLocalTestChannels
        New-BeMirrorResult 'Download' $downloaded | ConvertTo-Json -Compress -Depth 6
    }
}
