#requires -Version 7.7
# One editor data asset per file. First-package output is never an implicit
# input to the hot-update pipeline. A local-only build need not have any sites.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Project,
    [ValidateSet('List','Save','Remove','Plan','Build')][string]$Action='List',
    [string]$Name,[string]$Expected,[string]$Edit,
    [ValidateSet('first','hot')][string]$BuildLane,
    [ValidateRange(1024,65535)][int]$Port=6570,
    [switch]$Summary
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/build-helpers.ps1"
. "$PSScriptRoot/build-nodes.ps1"
trap {
    if (!$Summary) {throw $_}
    $message='Check the BuildConfig, its inputs and local toolchain'
    if ($_.Exception -is [Management.Automation.RuntimeException] -and $_.TargetObject -is [string]) {$message=$_.Exception.Message}
    [Console]::Error.WriteLine($message)
    exit 1
}

function Assert-BuildConfig($Data) {
    if ($Data -isnot [Collections.IDictionary] -or $Data.Count -ne 5 -or $Data.format -cne 'be.build-config/1' -or
        $Data.id -isnot [string] -or $Data.id -cnotmatch $idPattern -or $Data.scope -isnot [string] -or
        $Data.scope -cnotin 'first','hot','all') {throw 'Invalid BuildConfig identity or scope'}
    foreach ($lane in 'first','hot') {
        if ($Data[$lane] -isnot [array] -or $Data[$lane].Count -gt 32) {throw "Invalid $lane pipeline"}
        if ($Data.scope -cin 'all',$lane -and !$Data[$lane].Count) {throw "Empty $lane pipeline"}
        $hasOutput=$false
        foreach ($node in $Data[$lane]) {
            if ($node -isnot [Collections.IDictionary] -or $node.Count -ne 2 -or $node.kind -isnot [string] -or
                $node.value -isnot [string] -or $node.value.Length -gt 160) {throw 'Expected a kind and value for each node'}
            $v=$node.value
            switch -CaseSensitive ($node.kind) {
                'player' {if ($lane -ne 'first' -or $v -cnotmatch '\A[a-z0-9_-]{1,32}\z') {throw 'Player requires a first-package profile'}}
                {$_ -cin 'wechat','douyin'} {
                    if ($v -and $v -cnotmatch '\A[a-z][a-z0-9_-]{0,47}\z') {throw 'Invalid mini-game profile'}
                    $hasOutput=$true
                }
                {$_ -cin 'archive','existing'} {
                    if ($lane -ne 'hot' -or $v -cnotmatch '\A(?:build|dist)(?:/[a-zA-Z0-9_-][a-zA-Z0-9_.-]*)+\z' -or
                        $v -match '(^|/)editor(/|$)|\.(?:/|$)') {throw 'Expected a hot-update input under build/ or dist/'}
                    $hasOutput=$true
                }
                'feed' {
                    if ($lane -ne 'hot' -or $v -cnotmatch '\A[1-9][0-9]{0,9}\z' -or [long]$v -gt 2147483647) {throw 'Expected a positive feed version'}
                    $hasOutput=$true
                }
                {$_ -cin 'local','cdn'} {
                    if ($lane -ne 'hot' -or !$hasOutput) {throw 'Delivery requires a preceding hot-update artifact'}
                    if ($_ -ceq 'cdn' -and $v -cnotmatch $idPattern) {throw 'Expected a site id'}
                    if ($_ -ceq 'local' -and $v) {throw 'Local uses the built-in server root'}
                }
                'extension' {if ($v -cnotmatch $idPattern) {throw 'Expected a local build extension id'}}
                default {throw 'Unknown build node'}
            }
        }
    }
}
function Read-Asset([string]$File) {
    $text=Read-Data $File 16384
    $row=$text | ConvertFrom-Json -AsHashtable -DateKind String
    Assert-BuildConfig $row
    if ([IO.Path]::GetFileName($File) -cne "$($row.id).json") {throw 'BuildConfig filename must match its id'}
    return $row
}
function List-Assets {
    if (![IO.Directory]::Exists($folder)) {return}
    Assert-Physical $folder $true
    foreach ($file in Get-ChildItem -LiteralPath $folder -File -Filter '*.json' | Sort-Object Name) {
        $asset=Read-Asset $file.FullName
        $asset.revision=Get-TextHash ($asset | ConvertTo-Json -Compress -Depth 6)
        $asset
    }
}
# Offer references even when the other editor module is not installed.
# Invalid or missing optional lists cannot block an unrelated offline build.
function Read-Choices([string]$File,[string]$Field) {
    if (![IO.File]::Exists($File)) {return}
    try {
        $doc=Read-Data $File 65536 | ConvertFrom-Json -AsHashtable -DateKind String
        foreach ($row in $doc[$Field]) {
            if ($row.id -is [string] -and $row.id -cmatch '\A[a-z0-9_-]{1,32}\z') {$row.id}
        }
    } catch {return}
}
function Change-Asset {
    if ($Action -eq 'Save') {
        $row=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Edit)) | ConvertFrom-Json -AsHashtable -DateKind String
        Assert-BuildConfig $row
        if ($row.id -cne $Name) {throw 'Use Duplicate to create a new id'}
    }
    if ([IO.Directory]::Exists("$root/Editor")) {Assert-Physical "$root/Editor" $true}
    [void][IO.Directory]::CreateDirectory($folder)
    Assert-Physical $folder $true
    $file="$folder/$Name.json"
    $new=$Expected -ceq 'new'
    if (!$new) {
        $current=Read-Asset $file
        if ($Expected -cne (Get-TextHash ($current | ConvertTo-Json -Compress -Depth 6))) {throw 'BuildConfig changed on disk'}
    }
    if ($Action -eq 'Remove') {
        if ($new) {throw 'Missing asset'}
        [IO.File]::Delete($file)
        return
    }
    $tmp=Join-Path $folder ([IO.Path]::GetRandomFileName())
    try {
        $text=$row | ConvertTo-Json -Depth 6
        if ([Text.Encoding]::UTF8.GetByteCount($text) -gt 16384) {throw 'Oversized BuildConfig'}
        [IO.File]::WriteAllText($tmp,$text)
        [IO.File]::Move($tmp,$file,!$new)
    } finally {[IO.File]::Delete($tmp)}
}
function Get-Steps($Config) {
    foreach ($lane in 'first','hot') {
        if ($BuildLane -and $lane -cne $BuildLane) {continue}
        if ($Config.scope -cnotin $lane,'all') {continue}
        foreach ($node in $Config[$lane]) {
            $step=[ordered]@{lane=$lane;kind=$node.kind;value=$node.value}
            if ($node.kind -ceq 'cdn') {
                $step.target=& $cdn -Project $root -Action Target -Site $node.value | ConvertFrom-Json -AsHashtable
            }
            if ($node.kind -ceq 'extension') {
                $dir=$env:BLACKENGINE_BUILD_NODES
                if (!$dir) {throw 'Set BLACKENGINE_BUILD_NODES to a trusted directory'}
                $file="$dir/$($node.value).ps1"
                Assert-OutsideProject $file
                Assert-Physical $file $false
                $step.handler=[ordered]@{path=$file;hash=(Get-FileHash -LiteralPath $file).Hash}
            }
            $step
        }
    }
}
function Invoke-Pipeline([string]$Lane,$Steps) {
    $artifact=''
    for ($i=0;$i -lt $Steps.Count;$i++) {
        $step=$Steps[$i]
        $value=$step.value
        try {
            switch ($step.kind) {
                'player' {
                    $artifact="build/$Name-$value-$([guid]::NewGuid().ToString('N'))"
                    if (![IO.Directory]::Exists("$root/build")) {[void][IO.Directory]::CreateDirectory("$root/build")}
                    Assert-Physical "$root/build" $true
                    & "$PSScriptRoot/../../tools/build-profile.ps1" -Action Build -Project $root -Name $value -OutDir "$root/$artifact" | Out-Null
                }
                'extension' {
                    $temp=[IO.Directory]::CreateTempSubdirectory('be-node-')
                    try {
                        $request="$($temp.FullName)/node.json"
                        $body=@{format='be.build-node/1';project=$root;name=$Name;lane=$Lane;index=$i;artifact=$artifact}
                        [IO.File]::WriteAllText($request,($body | ConvertTo-Json -Compress))
                        Invoke-BeBuildStep $Lane $request $step.handler $value
                    } finally {$temp.Delete($true)}
                }
                'local' {& $cdn -Action Local -Project $root -Artifact $artifact | Out-Null}
                'cdn' {
                    $argsForSite=@{Project=$root;Artifact=$artifact;Site=$value;TargetHash=$step.target.binding}
                    $review=& $cdn @argsForSite -Action Plan | ConvertFrom-Json
                    & $cdn @argsForSite -Action Upload -Expected $review.token | Out-Null
                }
                default {
                    $destination=$null
                    $delivery='profile'
                    if ($Lane -eq 'hot' -and $step.kind -in 'wechat','douyin') {
                        # Mini-game AB packaging is separate from publication.
                        $delivery='local'
                        for ($j=$i+1;$j -lt $Steps.Count;$j++) {
                            if ($Steps[$j].kind -eq 'extension') {continue}
                            if ($Steps[$j].kind -eq 'cdn') {$destination=$Steps[$j].target.site;$delivery='remote'}
                            break
                        }
                    }
                    $inputSpec=@{kind=$step.kind;id=$Name;source=$value;profile=$value;version=$value;mode=$delivery}
                    $artifact=Invoke-BePackNode $inputSpec $destination
                }
            }
        } catch {throw "$Lane #$($i+1) $($step.kind) failed. $($_.Exception.Message)"}
        [ordered]@{lane=$Lane;kind=$step.kind;value=$value;output=$artifact}
    }
}

$root=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
Assert-Physical $root $true
$folder="$root/Editor/BuildConfigs"
$cdn="$PSScriptRoot/cdn-upload.ps1"
$idPattern='\A[a-z][a-z0-9_-]{0,31}\z'
if ($Action -ne 'List' -and $Name -cnotmatch $idPattern) {throw 'Select a BuildConfig'}
if ($Action -in 'Save','Remove') {Change-Asset}
if ($Action -in 'List','Save','Remove') {
    [ordered]@{assets=@(List-Assets);cdn=@(Read-Choices "$root/Editor/cdn.json" sites)
        player=@(Read-Choices "$root/build.profiles.json" profiles)} | ConvertTo-Json -Depth 7 -Compress
    return
}
$config=Read-Asset "$folder/$Name.json"
if ($BuildLane -and $config.scope -cnotin $BuildLane,'all') {throw "BuildConfig does not enable $BuildLane"}
# Filter before resolving site credentials or external handlers. A scoped
# preview cannot authorize execution of a sibling lane or the full profile.
$steps=@(Get-Steps $config)
$revision=Get-TextHash ($config | ConvertTo-Json -Compress -Depth 6)
$scope=$config.scope
$identity=@($revision,$Port,$steps)
if ($BuildLane) {
    $scope=$BuildLane
    $identity+=@('BuildLane',$BuildLane)
}
$token=Get-TextHash ($identity | ConvertTo-Json -Depth 10 -Compress)
if ($Action -eq 'Plan') {
    [ordered]@{revision=$revision;token=$token;steps=$steps;scope=$scope} | ConvertTo-Json -Depth 10 -Compress
    return
}
if ($Expected -and $Expected -cne $token) {throw 'BuildConfig or destination changed. Preview again.'}
$results=@(foreach ($lane in 'first','hot') {
    if ($scope -cnotin 'all',$lane) {continue}
    Invoke-Pipeline $lane @($steps | Where-Object { $_.lane -ceq $lane })
})
[ordered]@{id=$Name;scope=$scope;results=$results} | ConvertTo-Json -Depth 7 -Compress
