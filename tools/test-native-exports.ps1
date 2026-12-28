#requires -Version 7.7
# Maintainer harness. A disposable copy has no PS scripts. The native CLI is
# the only executable started by this harness for setup and export.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Engine,[Parameter(Mandatory)][string]$Project,
      [Parameter(Mandatory)][string]$Modules,[Parameter(Mandatory)][string]$Out,
      [ValidateSet('desktop','web','apk','aab','ios')][string[]]$Targets=@('desktop','web','apk','aab','ios'))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$Engine=(Get-Item -LiteralPath $Engine).FullName
$Project=(Get-Item -LiteralPath $Project).FullName
$Modules=(Get-Item -LiteralPath $Modules).FullName
if([IO.Path]::Exists($Out)){throw 'Choose a new output folder'}
$Out=[IO.Directory]::CreateDirectory($Out).FullName
$before=@{}
foreach($key in 'PATH','BLACKENGINE_OFFLINE','BLACKENGINE_PWSH','BLACKENGINE_PLATFORM_MIRROR','BLACKENGINE_MIRROR'){
    $before[$key]=[Environment]::GetEnvironmentVariable($key)
}
$lease=New-BeRunCache
$root="$($lease.FullName)/NoShell"
function Invoke-Native([string[]]$Tokens){
    $reply=& $cli @Tokens
    if($LASTEXITCODE){throw "Native command failed: $reply"}
    $row=$reply|ConvertFrom-Json
    if(!$row.ok){throw 'Missing native receipt'}
    $row
}
try{
    $manifest=Get-Content "$Engine/distribution.json" -Raw|ConvertFrom-Json -AsHashtable
    foreach($leaf in $manifest.files.Keys){
        if($leaf -match '\.(ps1|psm1|psd1)$'){throw "Unexpected script $leaf"}
        if($leaf -match '(^|/)pwsh(\.exe)?$|^sdk/(mobile|android|ios|web)/|(^|/)\.\.(/|$)' -or [IO.Path]::IsPathRooted($leaf)){throw "Unexpected member $leaf"}
        [void][IO.Directory]::CreateDirectory((Split-Path "$root/$leaf"))
        [IO.File]::Copy("$Engine/$leaf","$root/$leaf")
    }
    [IO.File]::Copy("$Engine/distribution.json","$root/distribution.json")
    $cli="$root/$(Get-BeExecutableName be)"
    $env:PATH=if($IsWindows){"$env:SystemRoot\System32"}else{'/usr/bin:/bin:/usr/sbin:/sbin'}
    $env:BLACKENGINE_OFFLINE='1'
    $env:BLACKENGINE_PWSH="$root/missing/pwsh"
    $env:BLACKENGINE_PLATFORM_MIRROR=$Modules
    $env:BLACKENGINE_MIRROR=$null
    if((Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue) -or (Get-ChildItem $root -Filter '*.ps1' -Recurse)){throw 'PowerShell exclusion failed'}
    $ids=@()
    if('web' -in $Targets){$ids+='web'}
    if('apk' -in $Targets -or 'aab' -in $Targets){$ids+='android'}
    if('ios' -in $Targets){$ids+='ios'}
    if($ids.Count){$null=Invoke-Native (@('download','install')+$ids)}
    $identity=(Get-FileHash "$Project/player.settings.json").Hash
    foreach($t in $Targets){
        $dir="$Out/$t"
        if($t -eq 'desktop'){$reply=Invoke-Native @('build',$Project,$dir)}
        else{$reply=Invoke-Native @('player',$t,$Project,$dir)}
        if($reply.output.Replace('\','/') -cne $dir.Replace('\','/')){throw "Unexpected output $t"}
        $entry=switch($t){
            web {'index.html'}
            apk {'blackengine-game.apk'}
            aab {'blackengine-game.aab'}
            ios {'BlackEngine-iOS.zip'}
            desktop {if($IsMacOS){'BlackEngine.app/Contents/MacOS/BlackEngine'}else{'BlackEngine.exe'}}
        }
        if(!(Test-Path -LiteralPath "$dir/$entry" -PathType Leaf)){throw "Missing $entry"}
        if($t -in 'apk','aab','ios'){
            $zip=[IO.Compression.ZipFile]::OpenRead("$dir/$entry")
            try{
                $files=$zip.Entries.FullName
                if($files -match '\.(ps1|keystore|pfx|pem|p12)$'){throw 'Unexpected private file in export'}
                foreach($leaf in 'gameplay.wanglib','gameplay.pack.json','modules.json'){
                    if(!($files -match "/$([regex]::Escape($leaf))$")){throw "Missing $leaf"}
                }
                if($t -eq 'ios' -and 'BlackEngine.xcodeproj/project.pbxproj' -notin $files){throw 'Missing Xcode project'}
            }finally{$zip.Dispose()}
        }
        if((Get-FileHash "$Project/player.settings.json").Hash -ne $identity){throw 'Project identity changed'}
        [ordered]@{ok=$true;target=$t;entry=$entry;sha256=(Get-FileHash "$dir/$entry").Hash;powerShell=$false}|ConvertTo-Json -Compress
    }
}finally{
    foreach($key in $before.Keys){[Environment]::SetEnvironmentVariable($key,$before[$key])}
    Close-BeRunCache $lease
}
