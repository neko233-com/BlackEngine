#requires -Version 7.7
# Read-only project inspection, using only original data inside a leased cache.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"

function Read-Live2DFixture([string]$Time='500') {
    & "$PSScriptRoot/be.ps1" asset live2d $project $asset --sample $Time | ConvertFrom-Json -DateKind String
}
function Assert-Live2DRejected([string]$Expected,[string]$Time='500') {
    try { $null=Read-Live2DFixture $Time }
    catch {
        if ($_.Exception.Message -notmatch $Expected) { throw }
        $script:rejected++
        return
    }
    throw "Expected failure matching $Expected"
}
function Get-Live2DFiles {
    @(Get-ChildItem -LiteralPath $project -Recurse -File -Force | Sort-Object FullName | ForEach-Object {
        "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
    }) -join '|'
}

$run=New-BeRunCache
try {
    $engine=Split-Path -Parent $PSScriptRoot
    $fixture=Invoke-BeProcess (Get-Wang) @('run',(Join-Path $engine 'tests/Live2DInspect.test.wang')) 45 -SlotWaitSeconds 25 | ConvertFrom-Json -DateKind String
    $project=Join-Path $run.FullName '白夜 Demo'
    $asset='assets/风 筝/hero.model3.json'
    $model=Join-Path $project $asset
    $dir=Split-Path -Parent $model
    $null=[IO.Directory]::CreateDirectory("$dir/audio")
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1","name":"白夜 Demo"}')
    $raw='{"Version":3,"FileReferences":{"Moc":"hero.moc3","Textures":["paint.png"],"Expressions":[{"Name":"Smile","File":"face.exp3.json"}],"Motions":{"Idle":[{"File":"idle.motion3.json","Sound":"audio/beep.wav"}],"Idle.2":[{"File":"idle.motion3.json"}]}},"Groups":[{"Target":"Parameter","Name":"EyeBlink","Ids":["Eye"]},{"Target":"Parameter","Name":"LipSync","Ids":["Mouth"]}]}'
    [IO.File]::WriteAllText($model,$raw)
    [IO.File]::WriteAllText("$dir/hero.moc3",'opaque test placeholder')
    [IO.File]::WriteAllText("$dir/idle.motion3.json",$fixture.track)
    [IO.File]::WriteAllText("$dir/face.exp3.json",$fixture.expression)
    [IO.File]::WriteAllBytes("$dir/paint.png",[Convert]::FromHexString($fixture.png))
    [IO.File]::WriteAllBytes("$dir/audio/beep.wav",[Convert]::FromHexString($fixture.wav))
    $before=Get-Live2DFiles
    $start=& "$PSScriptRoot/be.ps1" asset live2d $project $asset | ConvertFrom-Json -DateKind String
    if ($start.ok -ne $true -or $start.sampleMs -ne 0 -or $start.motions[0].values[0].value -ne 0) {
        throw 'Expected a zero-time sample by default'
    }
    $report=Read-Live2DFixture
    if ($report.ok -ne $true -or $report.core -ne $false -or $report.files.Count -ne 5 -or
        $report.modelSha256 -ne (Get-FileHash -LiteralPath $model).Hash -or
        $report.textures[0].width -ne 1 -or $report.textures[0].height -ne 1 -or $report.audio[0].frames -ne 2 -or
        $report.audio[0].sampleRate -ne 16000 -or $report.motions[0].sound -cne 'audio/beep.wav' -or
        $report.motions[0].values[0].id -cne 'Face.X' -or $report.motions[0].values[0].value -ne 4 -or
        $report.motions[1].group -cne 'Idle.2' -or $report.motions[1].sound -cne '' -or
        $report.expressions[0].operations[0].sample -ne 2 -or $report.eyeBlink[0] -cne 'Eye' -or
        $report.lipSync[0] -cne 'Mouth' -or (Get-Live2DFiles) -cne $before) { throw "Live2D inspection mismatch: $($report|ConvertTo-Json -Depth 10)" }

    $rejected=0
    # Replay the native approval boundary directly, with an old digest. Use
    # the cache-verified executable, never an arbitrary file in the project.
    $build=Invoke-BeBuildBin -Wang (Get-Wang) -Entry (Join-Path $engine 'src/tools/Live2DInspect.wang') -OutDir $run.FullName `
        -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -Root $engine
    [IO.File]::WriteAllText($model,$raw.Replace('paint.png','absent.png'))
    Push-Location -LiteralPath $project
    try {
        $stale=Invoke-BeProcess $build.Exe.FullName @($asset,'--inspect',$report.modelSha256,'500') 30 -SlotWaitSeconds 25 | ConvertFrom-Json
    } finally { Pop-Location }
    if ($stale.ok -ne $false -or $stale.error -notmatch 'model changed after inventory approval') { throw 'Stale Live2D inventory accepted' }
    $rejected++
    [IO.File]::WriteAllText($model,$raw)
    Assert-Live2DRejected 'sample time' '-1'
    [IO.File]::WriteAllText($model,$raw.Replace('paint.png','../paint.png'))
    Assert-Live2DRejected 'texture path'
    [IO.File]::WriteAllText($model,$raw.Replace('paint.png','Paint.png'))
    Assert-Live2DRejected 'case-mismatched'
    [IO.File]::WriteAllText($model,$raw.Replace('paint.png','missing.png'))
    Assert-Live2DRejected 'missing'
    [IO.File]::WriteAllText($model,$raw)
    foreach ($file in 'paint.png','audio/beep.wav','face.exp3.json','idle.motion3.json') {
        $original=[IO.File]::ReadAllBytes("$dir/$file")
        [IO.File]::WriteAllText("$dir/$file",'corrupt')
        Assert-Live2DRejected ([regex]::Escape($file))
        [IO.File]::WriteAllBytes("$dir/$file",$original)
    }
    $links='untested'
    if (!$IsWindows) {
        $link="$dir/sound"
        $null=[IO.Directory]::CreateSymbolicLink($link,"$dir/audio")
        try {
            [IO.File]::WriteAllText($model,$raw.Replace('audio/','sound/'))
            Assert-Live2DRejected 'Linked Live2D input'
        } finally { [IO.Directory]::Delete($link) }
        $aliasPath="$dir/other.png"
        $null=[IO.File]::CreateSymbolicLink($aliasPath,"$dir/paint.png")
        try {
            [IO.File]::WriteAllText($model,$raw.Replace('paint.png','other.png'))
            Assert-Live2DRejected 'Linked Live2D input'
        } finally { [IO.File]::Delete($aliasPath) }
        [IO.File]::WriteAllText($model,$raw)
        $links='rejected'
    }
    if ((Get-Live2DFiles) -cne $before) { throw 'Live2D CLI changed project contents' }
    [ordered]@{ok=$true;sampleMs=$report.sampleMs;files=$report.files.Count;rejected=$rejected;links=$links;unchanged=$true} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
