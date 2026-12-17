#requires -Version 7.7
# This is a source compatibility check. Never launch editor/src/main.wang here.
param([string]$Wang=$env:WANG_EXE,[switch]$Replay,[string]$TraceDir,[switch]$Units)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$editor=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$fixture="$editor/tests/headless"
if($TraceDir){
    $Replay=$true
    $TraceDir=[IO.Path]::GetFullPath($TraceDir,$PWD.Path)
    if(Test-Path -LiteralPath $TraceDir){throw 'Use a new directory for the contract traces'}
}
function Copy-ReviewedUnits([string]$app){
    $source="$editor/tests"
    if(Test-Path -LiteralPath "$source/wang.toml"){throw 'Review test lifecycle hooks first'}
    foreach($dir in 'tools','tests'){[void][IO.Directory]::CreateDirectory("$app/$dir")}
    # Keep the reviewed list, entry checks, strict flags and result parser in
    # one place. The original runner is copied verbatim, never patched.
    $runner="$app/tools/verify-headless.ps1"
    Copy-Item -LiteralPath "$PSScriptRoot/verify-headless.ps1" -Destination $runner
    $scriptText=Get-Content -LiteralPath $runner -Raw
    if($scriptText -cnotmatch '(?m)^\$approved=@"\r?\n([a-zA-Z0-9 _\r\n-]+)\r?\n"@ -split '){
        throw 'Review the headless test allowlist format'
    }
    $reviewed=@($Matches[1].Trim() -split '\s+' | ForEach-Object { "$_.test.wang" })
    $actual=@(Get-ChildItem -LiteralPath $source -File -Force -Recurse -Filter '*.test.wang' |
        ForEach-Object { [IO.Path]::GetRelativePath($source,$_.FullName) })
    if(!$actual.Count -or (Compare-Object $reviewed $actual -CaseSensitive)){
        throw 'Unit file list changed; review before updating the headless allowlist'
    }
    foreach($file in $reviewed){
        $item=Get-Item -LiteralPath "$source/$file"
        if($item.LinkType){throw "Unexpected link in reviewed tests: $file"}
        Copy-Item -LiteralPath $item.FullName -Destination "$app/tests/$file"
    }
    # Dot-source the real workspace guard to share the existing process slots.
    '. $contractResolver' | Set-Content -LiteralPath "$app/tools/resolve-compiler.ps1"
    return $reviewed.Count
}
function Invoke-ReviewedUnits([string]$app,[int]$count){
    $contractResolver="$PSScriptRoot/resolve-compiler.ps1"
    $saved=@{}
    try {
        [void][IO.Directory]::CreateDirectory("$app/profile")
        foreach($name in 'LOCALAPPDATA','APPDATA','USERPROFILE'){
            $saved[$name]=[Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name,"$app/profile")
        }
        "Headless GUI contract only: testing $count reviewed files, interpreter then native"
        $result=& "$app/tools/verify-headless.ps1" -Full -Wang $Wang | ConvertFrom-Json
        if(!$result.ok){
            Get-ChildItem -LiteralPath $result.logs -Filter '*.log' -File | ForEach-Object {
                Get-Content -LiteralPath $_.FullName -Tail 15
            }
            throw $result.error
        }
        if($result.files -ne $count -or !$result.interpreter -or $result.interpreter -ne $result.native -or
            $result.failed -or $result.skipped -or $result.unsupported){throw 'Incomplete GUI contract unit run'}
        $result | Select-Object files,interpreter,native,skipped,failed,unsupported | ConvertTo-Json -Compress
    } finally {
        foreach($name in $saved.Keys){[Environment]::SetEnvironmentVariable($name,$saved[$name])}
    }
}
function Test-ReplayLog([string]$log,[switch]$Sprites){
    $expected='split','removed','stats','layout','default'
    if($Sprites){$expected='atlas','night'}
    $frame=0;$events=0;$passed=$false;$phase='idle'
    $draw=[Collections.Generic.List[string]]::new()
    $hits=[Collections.Generic.List[string]]::new()
    foreach($line in [IO.File]::ReadLines($log)){
        if($phase -eq 'idle'){
            if($passed){throw 'Unexpected output after replay completion'}
            if($line -cmatch '^@event '){$events++}
            elseif($line -cmatch '^@pass ([1-9][0-9]*)$'){$passed=$true}
            elseif($line -cmatch '^@frame ([a-z]+)$' -and $frame -lt $expected.Count -and $Matches[1] -ceq $expected[$frame]){
                $name=$expected[$frame];$draw.Clear();$hits.Clear();$phase='drawing'
            }else{throw "Unexpected replay output: $line"}
        }elseif($phase -eq 'drawing'){
            if($line -ceq '@hits'){$phase='hits'}else{$draw.Add($line)}
        }elseif($line -ceq '@end'){
            if($draw.Count -lt 60 -or $draw[0] -cne "size`t1920`t1080" -or $hits.Count -lt 15){throw "Incomplete frame: $name"}
            if($Sprites){
                $id=if($name -eq 'atlas'){2}else{3}
                if(!($draw -match "^sprite\t.*\t$id$") -or !($draw -match '^sprite\t.*\t4$')){
                    throw "Missing atlas or game preview in $name"
                }
            }
            if($TraceDir){
                [IO.File]::WriteAllLines("$base/$name.tsv",$draw)
                [IO.File]::WriteAllLines("$base/$name.hits.tsv",$hits)
            }
            $frame++;$phase='idle'
        }else{
            $fields=$line.Split([char]9)
            if($fields.Count -ne 5 -or !$fields[0]){throw "Malformed hit in $name (record $line)"}
            $x,$y,$width,$height=[int[]]$fields[1..4]
            if($x -lt 0 -or $y -lt 0 -or $width -lt 1 -or $height -lt 1 -or $x+$width -gt 1920 -or $y+$height -gt 1080){
                throw "Hit outside $name (record $line)"
            }
            $hits.Add($line)
        }
    }
    if(!$passed -or !$events -or $frame -ne $expected.Count -or $phase -ne 'idle'){throw 'Incomplete headless replay'}
    if($TraceDir){
        if(!$Sprites){[void](New-Item -ItemType Directory -Path $TraceDir)}
        foreach ($name in $expected) {
            Copy-Item -LiteralPath "$base/$name.tsv","$base/$name.hits.tsv" -Destination $TraceDir
        }
    }
    "Headless GUI contract replay: $frame frames, $events events"
}
$run=New-BeRunCache
try {
    $base=$run.FullName
    $app="$base/app"
    foreach($folder in 'app/src','gui/src'){
        [void][IO.Directory]::CreateDirectory("$base/$folder")
    }
    $manifest=Get-Content -Raw -LiteralPath "$editor/wang.toml"
    if(!$manifest.Contains('"../packages/wang-gui"') -or $manifest -match '(?m)^\s*\[build'){
        throw 'Review the editor dependencies before running the GUI contract check.'
    }
    $packages=[IO.Path]::GetRelativePath($app,"$editor/../packages").Replace('\','/')
    $manifest.Replace('"../packages/wang-gui"','"../gui"').Replace('../packages/',"$packages/") |
        Set-Content -LiteralPath "$app/wang.toml"
    @'
[package]
name = "headless-gui-contract"
version = "0.1.0"
entry = "src/gui.wang"
'@ | Set-Content -LiteralPath "$base/gui/wang.toml"
    Copy-Item -LiteralPath "$fixture/contract/gui.wang" -Destination "$base/gui/src/gui.wang"
    Copy-Item -LiteralPath "$fixture/backend.wang" -Destination "$base/gui/src/backend.wang"
    Get-ChildItem -LiteralPath "$editor/src" -File -Filter '*.wang' | Copy-Item -Destination "$app/src"
    if($Units){$fileCount=Copy-ReviewedUnits $app}
    Push-Location -LiteralPath $app
    try {
        'Checking full editor sources against the headless GUI contract only'
        Invoke-BeProcess $Wang @('check','src/main.wang') 120
        if($Units){Invoke-ReviewedUnits $app $fileCount}
        if(!$Replay){return}
        $manifest=Get-Content -Raw -LiteralPath "$app/wang.toml"
        $manifest.Replace('"BlackEngine-Editor"','"EditorReplay"') | Set-Content -LiteralPath "$app/wang.toml"
        foreach($name in 'replay','pointer','view_projection'){
            $target=if($name -eq 'replay'){'main'}else{$name}
            Copy-Item -LiteralPath "$fixture/$name.wang" -Destination "$app/src/$target.wang"
        }
        Invoke-BeProcess $Wang @('build-bin','src/main.wang','--backend','native','--no-plugins','-o',"$base/bin") 300
    } finally { Pop-Location }
    $project="$base/fixture"
    foreach($folder in 'fixture/src','fixture/assets','profile'){[void][IO.Directory]::CreateDirectory("$base/$folder")}
    'temporary EditorReplay fixture' | Set-Content -LiteralPath "$project/replay-only.txt"
    '{"format":"blackengine.project/1","name":"UI Replay","template":"demo3d","scene":"assets/main.scene","entry":"src/main.wang","graph":"assets/game.graph.json"}' | Set-Content -LiteralPath "$project/blackengine.project.json"
    '{"format":"be.game/1","title":"UI Replay","speed":1,"palette":0,"width":1920,"height":1080}' | Set-Content -LiteralPath "$project/game.settings.json"
    '{}' | Set-Content -LiteralPath "$project/assets/game.graph.json"
    '// replay fixture only' | Set-Content -LiteralPath "$project/src/main.wang"
    Copy-Item -LiteralPath "$fixture/main.scene" -Destination "$project/assets/main.scene"
    $sprites="$base/sprites"
    & "$editor/../tools/templates.ps1" -Action Create -Id demo2d -Project $sprites -ScenePreset gameplay | Out-Null
    'temporary EditorReplay fixture' | Set-Content -LiteralPath "$sprites/replay-only.txt"
    $original=(Get-FileHash -LiteralPath "$sprites/assets/main.scene").Hash
    foreach ($leaf in 'sprites.png','sprites-night.png','preview.png') {
        $asset="$editor/../assets/$leaf"
        if ($leaf -eq 'preview.png') { $asset="$editor/../templates/previews/sprites.png" }
        if ((Get-FileHash -LiteralPath "$sprites/assets/$leaf").Hash -ne (Get-FileHash -LiteralPath $asset).Hash) {
            throw "Unexpected fixture asset $leaf"
        }
    }
    $saved=@{}
    Push-Location -LiteralPath $base
    try {
        foreach($name in 'LOCALAPPDATA','APPDATA','USERPROFILE'){
            $saved[$name]=[Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name,"$base/profile")
        }
        Invoke-BeProcess "$base/bin/EditorReplay.exe" @($project,'1920','1080','en') 120 |
            Set-Content -LiteralPath "$base/replay.log" -Encoding utf8
        Invoke-BeProcess "$base/bin/EditorReplay.exe" @($sprites,'1920','1080','sprites') 120 |
            Set-Content -LiteralPath "$base/sprites.log" -Encoding utf8
    } catch {
        if(Test-Path -LiteralPath "$base/sprites.log"){Get-Content -LiteralPath "$base/sprites.log" -Tail 12}
        if(Test-Path -LiteralPath "$base/replay.log"){Get-Content -LiteralPath "$base/replay.log" -Tail 12}
        throw
    } finally {
        foreach($name in $saved.Keys){[Environment]::SetEnvironmentVariable($name,$saved[$name])}
        Pop-Location
    }
    if((Get-FileHash -LiteralPath "$project/assets/main.scene").Hash -ne (Get-FileHash -LiteralPath "$fixture/main.scene").Hash){throw 'Replay changed the original scene'}
    Test-ReplayLog "$base/replay.log"
    if((Get-FileHash -LiteralPath "$sprites/assets/main.scene").Hash -ne $original){throw '2D replay modified the scene'}
    Test-ReplayLog "$base/sprites.log" -Sprites
} finally { Close-BeRunCache $run }
