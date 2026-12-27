#requires -Version 7.7
# Discover targets from data. Only an explicitly trusted Build runs project code.
[CmdletBinding()]
param(
    [ValidateSet('List','Plan','ExportConfig','Build','Install','Add','Remove')][string]$Action='List',
    [Parameter(Mandatory)][string]$Project,
    [string]$Target,[string]$Repository,[string]$Commit,
    [switch]$Development,[switch]$Trusted
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
$utf8=[Text.UTF8Encoding]::new($false,$true)
$reserved='windows','windows-x64','android','apk','aab','ios','web','linux','macos','wechat','douyin','taptap'

function Assert-TargetId([string]$Id) {
    if ($Id -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z' -or $Id -cin $reserved -or
        $Id -cmatch '\A(?:aux|con|prn|nul|com[1-9]|lpt[1-9])\z') {throw 'Invalid or reserved build target ID'}
}

function Assert-TargetPath([string]$Path,[bool]$Directory) {
    $node=Get-Item -LiteralPath $Path -Force
    if ($node.PSIsContainer -ne $Directory -or $node.LinkType -or
        $node.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Expected an unlinked path: $Path"}
}

# Walk a component at a time so a linked parent is rejected before writing a child.
function Resolve-TargetDirectory([string]$Base,[string]$Relative,[switch]$Create) {
    $path=$Base
    foreach ($piece in $Relative.Split('/')) {
        $path=[IO.Path]::Combine($path,$piece)
        if (!(Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue)) {
            if (!$Create) {return ''}
            [void][IO.Directory]::CreateDirectory($path)
        }
        Assert-TargetPath $path $true
    }
    return $path
}

function Read-TargetJson([string]$File) {
    Assert-TargetPath $File $false
    if (([IO.FileInfo]$File).Length -gt 16KB) {throw 'Target or project manifest exceeds 16 KiB'}
    $options=[Text.Json.JsonDocumentOptions]::new()
    $options.AllowDuplicateProperties=$false
    $options.MaxDepth=16
    try {
        $text=$utf8.GetString([IO.File]::ReadAllBytes($File))
        $doc=[Text.Json.JsonDocument]::Parse($text,$options)
        try {
            if ($doc.RootElement.ValueKind -ne [Text.Json.JsonValueKind]::Object) {throw 'Expected an object'}
        } finally {$doc.Dispose()}
        return ($text | ConvertFrom-Json -AsHashtable -DateKind String -NoEnumerate)
    } catch {throw 'Expected a UTF-8 JSON object with unique keys'}
}

# BuildConfig is distributable. Credentials stay in the external signing tool.
function Assert-PublicSettings($Value) {
    if ($Value -is [Collections.IDictionary]) {
        foreach ($key in $Value.psbase.Keys) {
            $compact=$key -replace '[-_. ]',''
            if ($compact -match 'secret|password|passwd|token|credential|privatekey|accesskey|apikey|signingkey|passphrase|authorization|keystore|^key$') {
                throw 'Use public build settings only. Keep credentials outside the target.'
            }
            Assert-PublicSettings $Value[$key]
        }
    } elseif ($Value -is [array]) {
        foreach ($v in $Value) {Assert-PublicSettings $v}
    } elseif ($Value -is [string] -and
        $Value -match '-----BEGIN [A-Z ]*PRIVATE KEY-----|://[^/\s]*@|(?:[?&](?:access_token|api_key|signature|token)=)|^Bearer\s+') {
        throw 'Credentials are forbidden in public target metadata'
    }
}

function Read-TargetDefinition([string]$Path,[string]$Id) {
    Assert-TargetId $Id
    Assert-TargetPath $Path $true
    Assert-TargetPath "$Path/Build.wang" $false
    $data=Read-TargetJson "$Path/target.json"
    foreach ($key in $data.psbase.Keys) {
        if ($key -cnotin 'format','id','name','nameZh','artifact','description','settings') {throw 'Unknown target.json field'}
    }
    if ($data['format'] -isnot [string] -or $data.format -cne 'be.build-target/1' -or
        $data['id'] -isnot [string] -or $data.id -cne $Id -or
        $data['artifact'] -isnot [string] -or $data.artifact -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z') {
        throw 'Invalid target.json format, ID or artifact'
    }
    if (!$data.Contains('description')) {$data.description=''}
    if (!$data.Contains('settings')) {$data.settings=[ordered]@{}}
    foreach ($key in 'name','nameZh','description') {
        $limit=if ($key -ceq 'description') {512} else {80}
        $v=$data[$key]
        if ($v -isnot [string] -or ($key -cne 'description' -and [string]::IsNullOrWhiteSpace($v)) -or
            $v.Length -gt $limit -or $v -match '[\p{Cc}\p{Zl}\p{Zp}]') {throw "Invalid target $key"}
        Assert-PublicSettings $v
    }
    if ($data.settings -isnot [Collections.IDictionary]) {throw 'Target settings must be an object'}
    Assert-PublicSettings $data.settings
    $data.installed=$true
    return $data
}

function Get-HarmonyPlaceholder {
    [ordered]@{id='harmonyos';name='HarmonyOS';nameZh='鸿蒙';artifact='hap';description='';installed=$false;settings=[ordered]@{}}
}

function Get-TargetList {
    $hasHarmony=$false
    if ($providers) {
        foreach ($dir in Get-ChildItem -LiteralPath $providers -Directory -Force | Sort-Object Name -CaseSensitive) {
            if ($dir.Name.StartsWith('.')) {continue}
            Assert-TargetPath $dir.FullName $true
            if (![IO.File]::Exists("$($dir.FullName)/target.json")) {continue}
            $item=Read-TargetDefinition $dir.FullName $dir.Name
            if ($item.id -ceq 'harmonyos') {$hasHarmony=$true}
            $item
        }
    }
    if (!$hasHarmony) {Get-HarmonyPlaceholder}
}

function New-TargetConfig($Definition) {
    $identity=& "$PSScriptRoot/player-identity.ps1" -Project $root
    $game=& "$PSScriptRoot/read-game-settings.ps1" -Project $root
    if (!(Resolve-TargetDirectory $root 'assets')) {throw 'Missing project assets directory'}
    if ($projectInfo.Contains('scene')) {
        $scene=$projectInfo.scene
        if ($scene -isnot [string] -or $scene -cne 'assets/main.scene') {throw 'Invalid project startup scene'}
    } else {
        if ([IO.Path]::Exists("$root/assets/main.scene")) {throw 'Missing project startup scene declaration'}
        $scene='assets/game.scene.json'
    }
    Assert-TargetPath "$root/$scene" $false
    [ordered]@{
        format='be.target-build-config/1';target=$Definition.id;name=$Definition.name;artifact=$Definition.artifact
        output="build/targets/$($Definition.id)";scene=$scene;applicationId=$identity.applicationId
        version=$identity.version;build=[string]$identity.build;width=$game.width;height=$game.height
        development=[bool]$Development;settings=$Definition.settings
    }
}

function Write-TargetConfig($Config,[string]$Json) {
    $out=Resolve-TargetDirectory $root $Config.output -Create
    $path=Join-Path $out 'BuildConfig.json'
    if (Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue) {Assert-TargetPath $path $false}
    $tmp=Join-Path $out ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllText($tmp,$Json+[char]10,$utf8)
        [IO.File]::Move($tmp,$path,$true)
    } finally {[IO.File]::Delete($tmp)}
}

# Git object output must remain byte-exact (including CRLF). Run in a fresh
# bare repository, with no hooks, credential helpers, URL rewrites or checkout.
function Invoke-TargetGit([string]$Git,[string]$Directory,[string[]]$Arguments,[int]$Limit=1MB) {
    $start=[Diagnostics.ProcessStartInfo]::new($Git)
    $start.WorkingDirectory=$Directory
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardOutput=$start.RedirectStandardError=$start.RedirectStandardInput=$true
    $start.KillOnParentExit=$true
    foreach ($key in @($start.Environment.Keys)) {
        if ($key -match '^(GIT_|SSH_ASKPASS|XDG_CONFIG_HOME|NETRC)') {[void]$start.Environment.Remove($key)}
    }
    $start.Environment['HOME']=$Directory
    $start.Environment['USERPROFILE']=$Directory
    $start.Environment['GIT_CONFIG_NOSYSTEM']='1'
    $start.Environment['GIT_CONFIG_GLOBAL']=Join-Path $Directory 'empty-config'
    $start.Environment['GIT_TERMINAL_PROMPT']='0'
    $start.Environment['GIT_ALLOW_PROTOCOL']='https'
    foreach ($arg in @('--no-replace-objects','-c','credential.helper=','-c','http.followRedirects=false',
        '-c','fetch.fsckObjects=true','-c','protocol.ext.allow=never')+$Arguments) {
        $start.ArgumentList.Add($arg)
    }
    $proc=[Diagnostics.Process]::Start($start)
    try {
        $proc.StandardInput.Close()
        $discard=$proc.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
        $bytes=[byte[]]::new($Limit+1)
        $read=$proc.StandardOutput.BaseStream.ReadAtLeastAsync([Memory[byte]]::new($bytes),$bytes.Length,$false).AsTask()
        if (!$read.Wait(90000)) {throw 'Build target Git operation timed out'}
        $count=$read.GetAwaiter().GetResult()
        if ($count -gt $Limit) {throw 'Build target Git response exceeds the size limit'}
        if (!$proc.WaitForExit(3000) -or !$discard.Wait(3000) -or $proc.ExitCode) {
            throw "Build target Git $($Arguments[0]) failed. Check the repository and pinned commit."
        }
        return $utf8.GetString($bytes,0,$count)
    } finally {
        if (!$proc.HasExited) {$proc.Kill($true);[void]$proc.WaitForExit(3000)}
        $proc.Dispose()
    }
}

function Install-TargetTree([string]$Git,[string]$Directory,[string]$Id,[string]$Url,[string]$Revision) {
    $actual=(Invoke-TargetGit $Git $Directory @('rev-parse','--verify','FETCH_HEAD^{commit}')).Trim()
    if ($actual -cne $Revision) {throw 'Downloaded build target differs from the pinned Git commit'}
    $output=Invoke-TargetGit $Git $Directory @('ls-tree','-r','-z','-l',$Revision)
    $prefix="Editor/BuildTargets/$Id/"
    if (!$output.Contains([char]9+$prefix+'target.json'+[char]0)) {$prefix=''}
    $files=[ordered]@{}
    $bytes=0
    foreach ($row in $output.Split([char]0,[StringSplitOptions]::RemoveEmptyEntries)) {
        if ($row -cnotmatch '\A([0-7]{6}) ([a-z]+) ([0-9a-f]{40}) +([0-9]+|-)\t(.+)\z') {throw 'Invalid Git tree entry'}
        $mode=$Matches[1];$type=$Matches[2];$object=$Matches[3];$size=$Matches[4];$path=$Matches[5]
        if (!$path.StartsWith($prefix,[StringComparison]::Ordinal)) {continue}
        $path=$path.Substring($prefix.Length)
        if ($mode -cnotin '100644','100755' -or $type -cne 'blob') {throw 'Links and submodules cannot be installed'}
        if ($path -cne 'target.json' -and !$path.EndsWith('.wang',[StringComparison]::Ordinal)) {continue}
        if ($path.Length -gt 180 -or ($path -cne 'target.json' -and
            $path -cnotmatch '\A(?:[a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-][a-zA-Z0-9_.-]*\.wang\z') -or
            $path -match '(?:\A|/)(?:con|aux|prn|nul|com[1-9]|lpt[1-9])(?:\.|/)' -or $files.Contains($path)) {
            throw 'Unsafe or duplicate build target source path'
        }
        $bytes+=[long]$size
        if ($files.Count -ge 64 -or $bytes -gt 4MB -or [long]$size -gt 1MB -or
            ($path -ceq 'target.json' -and [long]$size -gt 16KB)) {throw 'Build target source budget exceeded'}
        $files[$path]=@{object=$object;size=[int]$size}
    }
    if ('target.json' -cnotin $files.Keys -or 'Build.wang' -cnotin $files.Keys) {throw 'The Git target needs target.json and Build.wang'}

    $dest=Resolve-TargetDirectory $root 'Editor/BuildTargets' -Create
    $stage=Join-Path $dest ('.install-'+[guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($stage)
    try {
        $digests=[ordered]@{}
        foreach ($name in $files.Keys) {
            $file=$files[$name]
            $text=Invoke-TargetGit $Git $Directory @('cat-file','blob',$file.object) $file.size
            $data=$utf8.GetBytes($text)
            if ($text.Contains([char]0) -or $data.Length -ne $file.size) {throw 'Expected UTF-8 source files'}
            $to=Join-Path $stage $name
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
            [IO.File]::WriteAllBytes($to,$data)
            $digests[$name]=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($data))
        }
        $null=Read-TargetDefinition $stage $Id
        $record=[ordered]@{format='be.build-target-source/1';repository=$Url;commit=$Revision;files=$digests}
        [IO.File]::WriteAllText("$stage/source.json",($record | ConvertTo-Json -Depth 4)+[char]10,$utf8)
        [IO.Directory]::Move($stage,(Join-Path $dest $Id))
        return [ordered]@{ok=$true;target=$Id;repository=$Url;commit=$Revision;files=$digests.Count}
    } finally {
        if ([IO.Directory]::Exists($stage)) {[IO.Directory]::Delete($stage,$true)}
    }
}

function Install-Target {
    if ($Commit -cnotmatch '\A[0-9a-fA-F]{40}\z' -or $Repository.Length -gt 512 -or
        $Repository -cnotmatch '\Ahttps://[a-zA-Z0-9.-]+(?::[0-9]{1,5})?/(?:[a-zA-Z0-9_-][a-zA-Z0-9_.-]*/)*[a-zA-Z0-9_-][a-zA-Z0-9_.-]*\z' -or
        ![Uri]::IsWellFormedUriString($Repository,[UriKind]::Absolute)) {
        throw 'Install requires an HTTPS Git URL without credentials and a full 40-digit commit SHA'
    }
    if ($providers -and (Get-Item -LiteralPath "$providers/$Target" -Force -ErrorAction SilentlyContinue)) {
        throw 'This build target already exists. Existing targets are never overwritten.'
    }
    $git=(Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $run=New-BeRunCache
    try {
        $repo=[IO.Directory]::CreateDirectory("$($run.FullName)/repo").FullName
        $sha=$Commit.ToLowerInvariant()
        $null=Invoke-TargetGit $git $repo @('init','--bare','--template=','--quiet','.')
        $null=Invoke-TargetGit $git $repo @('fetch','--quiet','--depth=1','--no-tags','--no-recurse-submodules','--',$Repository,$sha)
        Install-TargetTree $git $repo $Target $Repository $sha
    } finally {Close-BeRunCache $run}
}

# A removed target is parked intact outside discovery. Add restores that
# directory under its original ID and never replaces an existing provider.
function Edit-ProjectTarget([string]$Id) {
    $base=Resolve-TargetDirectory $root 'Editor/BuildTargets' -Create
    $current=Resolve-TargetDirectory $base $Id
    $old=Resolve-TargetDirectory $base ".removed/$Id"
    if ($Action -eq 'Remove') {
        if (!$current -or $old) {throw 'Missing target or an archived target already exists'}
        $null=Read-TargetDefinition $current $Id
        $archive=Resolve-TargetDirectory $base '.removed' -Create
        [IO.Directory]::Move($current,"$archive/$Id")
    } elseif ($current) {
        throw 'This build target already exists'
    } elseif ($old) {
        $null=Read-TargetDefinition $old $Id
        [IO.Directory]::Move($old,"$base/$Id")
    } else {
        if ($Id -ceq 'harmonyos') {throw 'Install a platform provider for this built-in target'}
        $stage=Join-Path $base ('.add-'+[guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($stage)
        try {
            $manifest=[ordered]@{format='be.build-target/1';id=$Id;name=$Id;nameZh=$Id;artifact='scene';settings=[ordered]@{}}
            $source=[IO.File]::ReadAllText("$PSScriptRoot/../templates/BuildTarget.wang.in",$utf8).Replace('__TARGET__',$Id)
            [IO.File]::WriteAllText("$stage/target.json",($manifest|ConvertTo-Json)+[char]10,$utf8)
            [IO.File]::WriteAllText("$stage/Build.wang",$source,$utf8)
            $null=Read-TargetDefinition $stage $Id
            [IO.Directory]::Move($stage,"$base/$Id")
        } finally {
            if ([IO.Directory]::Exists($stage)) {[IO.Directory]::Delete($stage,$true)}
        }
    }
    [ordered]@{ok=$true;target=$Id;action=$Action}
}

if ($Action -in 'Build','Install','Add','Remove' -and !$Trusted) {throw "$Action requires explicit -Trusted approval"}
if (($Repository -or $Commit) -and $Action -ne 'Install') {throw 'Git arguments require Install'}
if ($Action -eq 'List') {
    if ($Target) {throw 'List reads all build targets'}
} else {Assert-TargetId $Target}
if (![IO.Path]::IsPathFullyQualified($Project)) {throw 'Expected an absolute project path'}
$root=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Project))
for ($dir=[IO.DirectoryInfo]$root; $null -ne $dir; $dir=$dir.Parent) {Assert-TargetPath $dir.FullName $true}
$projectInfo=Read-TargetJson "$root/blackengine.project.json"
if ($projectInfo['format'] -isnot [string] -or $projectInfo.format -cne 'blackengine.project/1') {throw 'Expected a BlackEngine project'}
$providers=Resolve-TargetDirectory $root 'Editor/BuildTargets'
if ($Action -eq 'List') {
    $rows=@(Get-TargetList | ForEach-Object {
        [ordered]@{id=$_.id;name=$_.name;nameZh=$_.nameZh;artifact=$_.artifact;description=$_.description;installed=$_.installed}
    })
    $removed=@()
    $archive=Resolve-TargetDirectory $root 'Editor/BuildTargets/.removed'
    if($archive){
        $removed=@(foreach($dir in Get-ChildItem -LiteralPath $archive -Directory -Force | Sort-Object Name){
            Assert-TargetPath $dir.FullName $true
            Assert-TargetId $dir.Name
            $dir.Name
        })
    }
    [ordered]@{targets=$rows;removed=$removed} | ConvertTo-Json -Depth 4 -Compress
    return
}
if ($Action -in 'Add','Remove') {Edit-ProjectTarget $Target | ConvertTo-Json -Compress;return}
if ($Action -eq 'Install') {
    if(Resolve-TargetDirectory $root "Editor/BuildTargets/.removed/$Target"){throw 'Restore the removed target first'}
    Install-Target | ConvertTo-Json -Compress;return
}
$folder=Resolve-TargetDirectory $root "Editor/BuildTargets/$Target"
if ($folder) {
    $definition=Read-TargetDefinition $folder $Target
} elseif ($Target -ceq 'harmonyos' -and $Action -ne 'Build') {
    $definition=Get-HarmonyPlaceholder
} else {throw "Install a Build.wang provider for $Target before building"}
$config=New-TargetConfig $definition
$json=$config | ConvertTo-Json -Depth 20 -Compress
if ($Action -eq 'Plan') {return $json}
if ($Action -eq 'Build') {$compiler=Get-Wang}
Write-TargetConfig $config $json
if ($Action -eq 'ExportConfig') {return $json}
$relative="$($config.output)/BuildConfig.json"
Push-Location -LiteralPath $root
try {
    Invoke-BeProcess $compiler @('run',"Editor/BuildTargets/$Target/Build.wang",'--',$relative) 900 -SlotWaitSeconds 30 | Out-Null
} finally {Pop-Location}
[ordered]@{ok=$true;target=$Target;output=$config.output;config=$relative;artifact=$config.artifact} | ConvertTo-Json -Compress
