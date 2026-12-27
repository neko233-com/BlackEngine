#requires -Version 7.5
# Loading this file never accesses Git, a compiler or the network. Recording
# hosts only substitute the binding in a temporary project.
function Copy-BeSourceEditorFonts([string]$GuiRoot,[string]$Bin,[switch]$WithLicenses) {
    # Native POSIX Editors search next to the executable first.
    $fonts=[IO.Directory]::CreateDirectory((Join-Path $Bin 'fonts'))
    $names=@('NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf')
    if($WithLicenses){$names+=@('OFL-NotoSansSC.txt','OFL-NotoSerifSC.txt')}
    foreach($name in $names){
        $source=Resolve-BeRegularFile "fonts/private/$name" $GuiRoot
        if(!$source){throw "Missing private editor font or license in locked wang-gui: $name"}
        [IO.File]::Copy($source,(Join-Path $fonts.FullName $name))
    }
}

function Read-BeGuiBinding([string]$Manifest) {
    $lines=[regex]::Matches($Manifest,'(?m)^[ \t]*gui[ \t]*=[^\r\n]*')
    if($lines.Count -ne 1 -or $lines[0].Value -cnotmatch '^\s*gui\s*=\s*\{\s*git\s*=\s*"(https://github\.com/neko233-com/wang-gui)"\s*,\s*tag\s*=\s*"(v[0-9]+\.[0-9]+\.[0-9]+)"\s*\}\s*$'){
        throw 'Expected a single wang-gui Git dependency with a stable vX.Y.Z tag.'
    }
    [pscustomobject]@{Line=$lines[0].Value;Git=$Matches[1];Tag=$Matches[2]}
}

function ConvertTo-BeGuiPath {
    param([Parameter(Mandatory)][string]$Manifest,
          [Parameter(Mandatory)][ValidateSet('../gui','../wang-gui')][string]$Path)
    $binding=Read-BeGuiBinding $Manifest
    $Manifest.Replace($binding.Line,('gui = { path = "'+$Path+'" }'))
}

function Read-BeGuiPin([string]$Manifest,[string]$Lock) {
    $binding=Read-BeGuiBinding $Manifest
    $stanzas=$Lock -csplit '(?m)^\[\[packages\]\]\s*'
    if($stanzas[0] -cnotmatch '^\s*version\s*=\s*([12])\s*$'){throw 'Unsupported Wang lock version'}
    $version=$Matches[1]
    $rows=@($stanzas|Where-Object {$_ -cmatch '(?m)^name\s*=\s*"gui"\s*$'})
    if($rows.Count -ne 1){throw 'Expected one gui entry in wang.lock'}
    $fields=@{}
    foreach($line in $rows[0].Trim() -split '\r?\n'){
        if($line -cnotmatch '^([a-z]+)\s*=\s*"([^"]+)"\s*$' -or $fields.ContainsKey($Matches[1])){
            throw 'Invalid gui lock entry'
        }
        $fields[$Matches[1]]=$Matches[2]
    }
    $typed=$version -eq '2'
    if($fields['git'] -cne $binding.Git -or $fields['tag'] -cne $binding.Tag -or
       $fields['commit'] -cnotmatch '^[0-9a-f]{40}$' -or
       ($typed -and ($fields['selector'] -cne 'tag' -or $fields.Count -ne 5)) -or
       (!$typed -and $fields.Count -ne 4)){throw 'wang-gui tag and lock disagree. Review editor/wang.lock.'}
    [pscustomobject]@{Git=$binding.Git;Tag=$binding.Tag;Commit=$fields['commit'];Typed=$typed}
}

function Get-BeGuiSlot($Pin) {
    if(!$Pin.Typed){return 'github.com-neko233-com-wang-gui-'+$Pin.Tag}
    # Wang manifest::package_cache_dir_under hashes the selector kind, byte
    # length of the origin (little endian), origin and exact reference.
    $utf8=[Text.Encoding]::UTF8
    [byte[]]$origin=$utf8.GetBytes($Pin.Git)
    [byte[]]$bytes=$utf8.GetBytes('wang-git-selector-v2t')+[BitConverter]::GetBytes([uint64]$origin.Length)+$origin+$utf8.GetBytes($Pin.Tag)
    'selector-v2-'+[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
}

function Get-BeGuiGit {
    $names=if ($IsWindows) { @('git.exe') } else { @('git') }
    foreach($name in $names){
        foreach($cmd in (Get-Command $name -All -CommandType Application -ErrorAction SilentlyContinue)){
            $version = "$(& $cmd.Source --version)"
            if($version -clike 'git version *' -or $version -clike 'git-next version *'){return $cmd.Source}
        }
    }
    throw 'Git is required for the pinned GUI dependency.'
}

function Get-BeGuiRoot([string]$Editor="$PSScriptRoot/../editor") {
    $pin=Read-BeGuiPin ([IO.File]::ReadAllText("$Editor/wang.toml")) ([IO.File]::ReadAllText("$Editor/wang.lock"))
    $store=if($env:WANG_HOME){$env:WANG_HOME}else{"$HOME/.wang"}
    if ($store -cmatch '[/\\]be-runtime-[a-f0-9]{64}-[a-f0-9]{32}[/\\]wang-home[/\\]?$') {
        . "$PSScriptRoot/bootstrap/runtime.ps1"
        $verified=Get-BeBundledGuiRoot -Editor $Editor -WangHome $store -Bundle $env:BLACKENGINE_BUNDLE
        if (!$verified) {throw 'Invalid installed GUI path'}
        return $verified
    }
    $root=[IO.Path]::GetFullPath((Join-Path "$store/pkg" (Get-BeGuiSlot $pin)))
    if(![IO.Directory]::Exists("$root/.git")){throw "Missing wang-gui $($pin.Tag). Run tools/prepare-gui.ps1 first."}
    $git=Get-BeGuiGit
    $gitVersion="$(& $git --version)"
    if($gitVersion -clike 'git-next version *'){
        $url=& $git -C $root remote get-url origin
        if($LASTEXITCODE -or $url -cne $pin.Git){throw 'Unexpected wang-gui cache origin'}
        $head=& $git -C $root rev-parse HEAD
        $tagCommit=& $git -C $root rev-parse "refs/tags/$($pin.Tag)^{commit}"
        $commits=@($head,$tagCommit)
        $changes=@(& $git -C $root status --porcelain --untracked-files=all -- wang.toml src fonts)
    }else{
        $nullDevice=if($IsWindows){'NUL'}else{'/dev/null'}
        $options=@('--no-optional-locks','-C',$root,'-c','core.fsmonitor=false',"-c","core.hooksPath=$nullDevice")
        $url=& $git @options remote get-url origin
        if($LASTEXITCODE -or $url -cne $pin.Git){throw 'Unexpected wang-gui cache origin'}
        $commits=@(& $git @options rev-parse HEAD "refs/tags/$($pin.Tag)^{commit}")
        $changes=@(& $git @options status --porcelain --untracked-files=all -- wang.toml src fonts)
    }
    if($LASTEXITCODE -or $commits.Count -ne 2 -or $commits[0] -cne $pin.Commit -or $commits[1] -cne $pin.Commit){
        throw 'wang-gui tag or checkout differs from wang.lock'
    }
    if($LASTEXITCODE -or $changes.Count){throw 'Modified wang-gui sources, manifest or fonts in package cache'}
    $pkg=[IO.File]::ReadAllText("$root/wang.toml")
    if($pkg -cnotmatch '(?m)^name\s*=\s*"wang-gui"\s*$' -or $pkg -cnotmatch '(?m)^entry\s*=\s*"src/gui\.wang"\s*$' -or
       $pkg -cmatch '(?m)^\s*\[(?!package\])' -or $pkg -cnotmatch '(?m)^version\s*=\s*"([0-9.]+)"\s*$' -or
       "v$($Matches[1])" -cne $pin.Tag){throw 'Unexpected wang-gui package identity or version'}
    $root
}
