#requires -Version 7.7
# The platform probes own their short-lived containers and private files.
[CmdletBinding()]
param([ValidateSet('windows','linux')][string[]]$Platform=@('windows','linux'),[switch]$Refresh)
$ErrorActionPreference='Stop'
$clock=[Diagnostics.Stopwatch]::StartNew()
$targets=@($Platform | ForEach-Object { $_.ToLowerInvariant() } | Sort-Object -Unique)
if(!$targets.Count){throw 'Choose at least one Kiri update target'}
$toolsRoot=$PSScriptRoot
$root=Split-Path $toolsRoot
. "$root/editor/tools/resolve-compiler.ps1"
$wang=Resolve-PublishedEditorCompiler
$compilerHash=Get-BeSha256File $wang
$cache=[IO.Directory]::CreateDirectory("$root/build")
if($cache.LinkTarget){throw 'Expected an unlinked build directory'}
function Get-UpdateKey([string]$OSName){
    $image=& docker --context kiri image inspect --format '{{.Id}}' "blackengine-kiri-${OSName}:local"
    if($LASTEXITCODE -or $image -cnotmatch '^sha256:[a-f0-9]{64}$'){throw "Missing local Kiri image for $OSName"}
    $inputs=@('src','wang.toml','wang.lock','tools/wang.ps1',
        'editor/wang-release.json','editor/tools/resolve-compiler.ps1','scripts/guard.ps1',
        'tools/test-kiri-updates.ps1',"tools/$OSName")
    $tools=@('docker')
    if($OSName -eq 'linux'){
        $inputs+=@('tools/cook-scene.ps1','tools/read-scene.ps1','assets/player.scene.json','examples/cinematic-lessons/signal-pursuit')
        $tools+=@('glslangValidator','spirv-val')
    }else{
        $inputs+='tests/*.test.wang'
    }
    $files=@(& git -C $root -c core.quotepath=false ls-files --cached --others --exclude-standard -- @inputs)
    if($LASTEXITCODE -or !$files.Count){throw "Cannot enumerate $OSName validation inputs"}
    $hash=[Security.Cryptography.IncrementalHash]::CreateHash([Security.Cryptography.HashAlgorithmName]::SHA256)
    try{
        $hash.AppendData([Text.Encoding]::UTF8.GetBytes("$OSName/$image/$compilerHash/$($PSVersionTable.PSVersion)"))
        foreach($tool in $tools){
            $file=(Get-Command $tool -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
            $hash.AppendData([Convert]::FromHexString((Get-BeSha256File $file)))
        }
        foreach($name in ($files | Sort-Object -Unique)){
            $path=Join-Path $root $name
            if(![IO.File]::Exists($path)){continue}
            $hash.AppendData([Text.Encoding]::UTF8.GetBytes("$name`0"))
            $hash.AppendData([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($path)))
        }
        [Convert]::ToHexStringLower($hash.GetHashAndReset())
    }finally{$hash.Dispose()}
}
$keys=@{}
$reports=@()
$pending=@()
foreach($os in $targets){
    $keys[$os]=Get-UpdateKey $os
    $path="$root/build/kiri-updates-$os.json"
    if(!$Refresh -and [IO.File]::Exists($path) -and ([IO.FileInfo]$path).Length -lt 16384 -and !([IO.FileInfo]$path).LinkTarget){
        try{
            $saved=[IO.File]::ReadAllText($path) | ConvertFrom-Json -AsHashtable
            if($saved.key -ceq $keys[$os] -and $saved.result.ok -is [bool] -and $saved.result.ok -and
                $saved.result.target -ceq "$os-x64" -and $saved.result.compilerSha256){
                $saved.result.cached=$true
                $reports+=$saved.result
                continue
            }
        }catch{Write-Verbose "Ignoring unreadable Kiri result for $os"}
    }
    $pending+=$os
}
$results=@($pending | ForEach-Object -ThrottleLimit 2 -Parallel {
    $ErrorActionPreference='Stop'
    $os=$_
    try{
        $output=@(& "$using:toolsRoot/$os/test-kiri-updates.ps1" -WangExe $using:wang)
        if($output.Count -ne 1){throw 'Expected a single JSON result'}
        $row=$output[0] | ConvertFrom-Json -AsHashtable -DateKind String
        if($row.ok -isnot [bool] -or !$row.ok -or $row.target -cne "$os-x64"){
            throw 'The platform check did not confirm its x64 target'
        }
        $row
    }catch{
        [ordered]@{target="$os-x64";ok=$false;error=$_.Exception.Message}
    }
} | Sort-Object { $_.target })
$errors=@($results | Where-Object { !$_.ok })
foreach($result in $results | Where-Object { $_.ok }){
    $os=$result.target.Split('-')[0]
    if((Get-UpdateKey $os) -cne $keys[$os]){throw "Kiri inputs changed while validating $os"}
    $path="$root/build/kiri-updates-$os.json"
    $temp="$path.$([guid]::NewGuid().ToString('N')).tmp"
    try{
        [IO.File]::WriteAllText($temp,(@{key=$keys[$os];result=$result}|ConvertTo-Json -Depth 8 -Compress))
        [IO.File]::Move($temp,$path,$true)
    }finally{[IO.File]::Delete($temp)}
    $result.cached=$false
    $reports+=$result
}
if($errors.Count -or $reports.Count -ne $targets.Count){
    throw ("Kiri update validation failed. "+($errors | ConvertTo-Json -Compress))
}
[ordered]@{ok=$true;scope='headless';gpuReadback=$false;elapsedMs=$clock.ElapsedMilliseconds;checks=$reports} |
    ConvertTo-Json -Depth 8 -Compress
