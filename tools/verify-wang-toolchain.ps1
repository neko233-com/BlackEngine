#requires -Version 7.4
# Release packaging preflight only. No download, build, install or checkout mutation.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Root)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/blackengine-version.ps1"
$rootPath=[IO.Path]::TrimEndingDirectorySeparator((Resolve-Path -LiteralPath $Root).Path)
$git=(Get-Command git -CommandType Application | Select-Object -First 1).Source
$actualRoot=(& $git -C $rootPath rev-parse --show-toplevel)
if($LASTEXITCODE -ne 0 -or @($actualRoot).Count -ne 1 -or [IO.Path]::GetFullPath($actualRoot).Replace('\','/') -cne $rootPath.Replace('\','/')){throw 'Release packaging requires the exact source checkout root'}
function Read-Checked([string]$Relative,[int]$Limit){
    if($Relative -cnotmatch '\A(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\z' -or @($Relative.Split('/')|Where-Object {$_ -in @('.','..','.git')}).Count){throw 'Unsafe source metadata path'}
    $cursor=$rootPath
    $parts=$Relative.Split('/')
    for($i=0;$i -lt $parts.Count;$i++){
        $cursor=Join-Path $cursor $parts[$i]
        $item=Get-Item -LiteralPath $cursor -Force
        if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked source metadata: $Relative"}
        if($i -lt $parts.Count-1 -and $item -isnot [IO.DirectoryInfo]){throw "Invalid source metadata parent: $Relative"}
    }
    if($item -isnot [IO.FileInfo] -or $item.Length -le 0 -or $item.Length -gt $Limit){throw "Invalid source metadata file: $Relative"}
    return [Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($item.FullName))
}
# The Full release may package or build modules from throughout this source
# tree. Every tracked package declaration must agree before acquisition.
$paths=@(& $git -C $rootPath -c core.quotePath=false ls-files --stage -- 'wang.toml' ':(glob)**/wang.toml' 'wang-toolchain.toml' ':(glob)**/wang-toolchain.toml' 'blackengine-module.toml' ':(glob)**/blackengine-module.toml')
if($LASTEXITCODE -ne 0 -or $paths.Count -eq 0 -or $paths.Count -gt 32768){throw 'Invalid tracked toolchain inventory'}
$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$manifests=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$declarations=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$engineDeclarations=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($row in $paths){
    if($row -cnotmatch '\A100644 [0-9a-f]{40} 0\t((?:[A-Za-z0-9_.-]+/)*(?:wang\.toml|wang-toolchain\.toml|blackengine-module\.toml))\z' -or !$seen.Add($Matches[1])){throw 'Invalid, linked or conflicting tracked toolchain metadata'}
    $path=$Matches[1]
    if($path.EndsWith('wang-toolchain.toml',[StringComparison]::Ordinal)){[void]$declarations.Add($path)}elseif($path.EndsWith('blackengine-module.toml',[StringComparison]::Ordinal)){[void]$engineDeclarations.Add($path)}else{[void]$manifests.Add($path)}
}
if(!$manifests.Contains('wang.toml') -or !$manifests.Contains('editor/wang.toml') -or $manifests.Count -ne $declarations.Count -or $manifests.Count -ne $engineDeclarations.Count){throw 'Missing package toolchain declarations'}
$main=Read-Checked 'wang-toolchain.toml' 1024
if($main -cnotmatch '\Aschema = "wang-toolchain/1"\n\n\[wang\]\nversion = "((?:0|[1-9][0-9]{0,8})\.(?:0|[1-9][0-9]{0,8})\.(?:0|[1-9][0-9]{0,8}))"\ntag = "v\1"\n\z'){throw 'Invalid root Wang toolchain declaration'}
$required=$Matches[1]
$engineMain=Read-Checked 'blackengine-module.toml' 1024
$engineRequirement=Read-BeEngineRequirement $engineMain
$engineRequirements=[Collections.Generic.List[string]]::new()
foreach($manifest in $manifests){
    $null=Read-Checked $manifest 1048576
    $sidecar=$manifest.Substring(0,$manifest.Length-'wang.toml'.Length)+'wang-toolchain.toml'
    if(!$declarations.Contains($sidecar) -or (Read-Checked $sidecar 1024) -cne $main){throw "Wang toolchain declaration mismatch: $sidecar"}
    $engineSidecar=$manifest.Substring(0,$manifest.Length-'wang.toml'.Length)+'blackengine-module.toml'
    if(!$engineDeclarations.Contains($engineSidecar)){throw "BlackEngine module declaration missing: $engineSidecar"}
    $engineRequirements.Add((Read-BeEngineRequirement (Read-Checked $engineSidecar 1024)))
}
$rootToml=Read-Checked 'wang.toml' 1048576
$packageSections=[regex]::Matches($rootToml,'(?m)^\[package\][ \t]*\r?$')
if($packageSections.Count -ne 1){throw 'Missing or duplicate root package section'}
$packageBody=$rootToml.Substring($packageSections[0].Index+$packageSections[0].Length)
$end=[regex]::Match($packageBody,'(?m)^\s*\[')
if($end.Success){$packageBody=$packageBody.Substring(0,$end.Index)}
$versions=[regex]::Matches($packageBody,'(?m)^[ \t]*version[ \t]*=.*$')
if($versions.Count -ne 1 -or $versions[0].Value.TrimEnd("`r") -cnotmatch '\Aversion = "([0-9A-Za-z.-]+)"\z'){throw 'Missing or invalid root package version'}
$engineActual=$Matches[1]
$compatible=Merge-BeVersionRequirements $engineRequirements.ToArray()
$pin=Read-Checked 'editor/wang-release.json' 1048576|ConvertFrom-Json -AsHashtable
$runtime=Read-Checked 'platforms/runtime.lock.json' 1048576|ConvertFrom-Json -AsHashtable
if($pin.schema -cne 'be.editor-wang-release/1' -or $runtime.format -cne 'be.platform-runtime/1' -or $pin.version -cne $required -or $pin.tag -cne "v$required" -or $runtime.version -cne $required){
    throw "Wang packaging pin mismatch: declarations require $required; editor pin $($pin.version); platform pin $($runtime.version). Obtain verified target release and runtime locks before packaging."
}
try{$engineSelected=ConvertTo-BeVersionOrdinal $engineActual}catch{throw "BlackEngine packaging version mismatch: root package version $engineActual is not a stable release. Freeze a verified candidate before packaging."}
if($engineSelected -lt $compatible.Minimum -or $engineSelected -gt $compatible.Maximum){throw "BlackEngine packaging version mismatch: root package version $engineActual does not satisfy all tracked engine module requirements. Freeze a verified candidate before packaging."}
# This is version consistency only; callers still verify source/tag, asset
# hashes, platform ABI, compiler/host payload and any required global sums.
$required
