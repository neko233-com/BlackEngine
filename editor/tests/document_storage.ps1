#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$timer=[Diagnostics.Stopwatch]::StartNew()
$run=New-BeRunCache
try {
    $out=$run.FullName
    $project=[IO.Directory]::CreateDirectory("$out/Document Project").FullName
    foreach ($folder in 'assets','src','other','文档') {
        [void][IO.Directory]::CreateDirectory("$project/$folder")
    }
    $game="$project/game.settings.json"
    $scene="$project/assets/main.scene"
    $initial='{"format":"be.game/1","title":"Original","speed":1,"palette":0}'+"`r`n"
    $changed=$initial.Replace('Original','中文版')
    $meta='{"format":"blackengine.project/1","template":"demo3d","entry":"src/main.wang","graph":"assets/game.graph.json","scene":"assets/main.scene"}'
    [IO.File]::WriteAllText("$project/blackengine.project.json",$meta)
    [IO.File]::WriteAllText("$project/.document-storage-fixture",'local-test')
    [IO.File]::WriteAllText("$project/assets/game.graph.json",'{}')
    [IO.File]::WriteAllText("$project/src/main.wang",'')
    [IO.File]::WriteAllText($game,$initial)
    [IO.File]::WriteAllText("$project/other/game.settings.json",$changed)
    [IO.File]::WriteAllText("$project/文档/game.settings.json",$initial)
    $original=[IO.File]::ReadAllText("$PSScriptRoot/headless/main.scene")
    [IO.File]::WriteAllText($scene,$original)
    Push-Location -LiteralPath "$PSScriptRoot/.."
    try {
        $build=Invoke-BeBuildBin -Wang $Wang -Entry 'tests/DocumentStorage.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
        $exe="$out/bin/BlackEngine-Editor.exe"
        $stream=[IO.File]::Open($game,'Open','Read','Read')
        try { Invoke-BeProcess $exe @($project,'locked') 60 -SlotWaitSeconds 30 }
        finally { $stream.Dispose() }
        $alias=New-Item -ItemType HardLink -Path "$project/alias.json" -Target $game
        try { Invoke-BeProcess $exe @($project,'linked') 60 -SlotWaitSeconds 30 }
        finally { Remove-Item -LiteralPath $alias.FullName }
        Invoke-BeProcess $exe @($project,'exercise') 90 -SlotWaitSeconds 30
        $unicode=Invoke-BeProcess $exe @($project,'unicode') 60 -SlotWaitSeconds 30
        if ($unicode -notin 'verified','blocked: Sys.FsSetRoot NotFound') { throw "No Unicode root result: $unicode" }
    } finally { Pop-Location }
    foreach ($file in @(
        @{Path=$scene;Text=$original.Replace('Witness','修改 拾取')},
        @{Path=$game;Text=$changed},
        @{Path="$project/other/game.settings.json";Text=$changed},
        @{Path="$project/文档/game.settings.json";Text=$initial},
        @{Path="$project/blackengine.project.json";Text=$meta}
    )) {
        $expected=[Text.Encoding]::UTF8.GetBytes($file.Text)
        if (![Linq.Enumerable]::SequenceEqual($expected,[IO.File]::ReadAllBytes($file.Path))) {
            throw "Unexpected bytes in $($file.Path)"
        }
    }
    [ordered]@{documentStorage='ok';probes=3;unicodeRoot=$unicode;verifiedFiles=5;elapsedMs=$timer.ElapsedMilliseconds} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
