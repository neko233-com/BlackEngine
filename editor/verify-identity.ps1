#requires -Version 7.7
param([string]$Engine="$PSScriptRoot/..",[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
function Check([int]$Code=0) {if ($LASTEXITCODE -ne $Code){throw "Expected $Code, got $LASTEXITCODE"}}
Push-Location -LiteralPath $PSScriptRoot
try {
    & ./build.ps1 -Wang $Wang
    $exe=(Get-Item dist/BlackEngine-Editor.exe).FullName
    Invoke-BeProcess $Wang @('test','tests','--strict','-j','4') 900
    Invoke-BeProcess $Wang @('test','tests','--strict','-j','4','--native') 900
    $out=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/identity-$([guid]::NewGuid().ToString('N'))").FullName
    "Editor identity: $out"
    $project="$out/潮汐 Tides"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project -ApplicationId com.example.tides
    Check
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $file="$project/player.settings.json"
    $config=Get-Content -Raw -LiteralPath $file|ConvertFrom-Json
    $config.version='2.3.17'
    $config.build=45
    $source=$config | ConvertTo-Json
    [IO.File]::WriteAllText($file,$source)
    $watched=@("$project/game.settings.json","$project/assets/main.scene","$project/src/gameplay.wang")
    $before=(Get-FileHash -LiteralPath $watched).Hash -join ':'
    $hash=(Get-FileHash -LiteralPath $file).Hash
    $record=& $exe --project $project --inspect player | ConvertFrom-Json
    Check
    if ($record.readOnly -ne $true -or $record.revision -ne $hash -or
        $record.value.applicationId -cne 'com.example.tides' -or $record.value.version -cne '2.3.17' -or $record.value.build -ne 45) {
        throw 'Incorrect identity report'
    }
    & $exe --project $project --patch player --build 46 --expect $hash | Out-Host
    Check 2
    & $exe --project $project --inspect player --node 1 | Out-Host
    Check 2
    & $exe --project $project --patch game --applicationId com.other.app --expect (Get-FileHash -LiteralPath $watched[0]).Hash | Out-Host
    Check 2
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Ui.wang' -OutDir "$out/bin" -Root $PSScriptRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    function Smoke([string]$case,[switch]$Valid) {
        $dir=[IO.Directory]::CreateDirectory("$out/$case").FullName
        $argv=@($project,$Engine,$dir,'identity')
        if ($Valid) {$argv+='valid'}
        & "$out/bin/BlackEngine-Editor.exe" @argv | Tee-Object -FilePath "$dir/events.log"
        Check
        if (!(Select-String -LiteralPath "$dir/events.log" -SimpleMatch 'Identity smoke PASS')) {throw 'UI run incomplete'}
        foreach ($image in Get-ChildItem -LiteralPath $dir -Filter '*.bmp') {
            $bmp=[Drawing.Bitmap]::new($image.FullName)
            try {$bmp.Save("$out/$case.png",[Drawing.Imaging.ImageFormat]::Png)}
            finally {$bmp.Dispose()}
        }
    }
    Add-Type -AssemblyName System.Drawing
    Smoke valid -Valid
    if ((Get-FileHash -LiteralPath $file).Hash -ne $hash) {throw 'Editor altered metadata'}
    [IO.File]::WriteAllText($file,$source.PadRight(4096))
    & $exe --project $project --inspect player | Out-Host
    Check
    foreach ($bad in @($source.PadRight(4097),($source+[char]0+'{}'),$source.Replace('45','-1'),$source.Replace('45','45, "build": 1'))) {
        [IO.File]::WriteAllText($file,$bad)
        & $exe --project $project --inspect player | Out-Host
        Check 2
    }
    Smoke invalid
    if ([IO.File]::ReadAllText($file) -cne $bad) {throw 'Editor rewrote malformed identity'}
    [IO.File]::Move($file,"$out/invalid.json")
    & $exe --project $project --inspect player | Out-Host
    Check 2
    & $exe --project $project --inspect game | Out-Host
    Check
    Smoke missing
    if ([IO.Path]::Exists($file)) {throw 'Unexpected identity initialization'}
    [IO.File]::WriteAllText("$out/external.json",$source)
    foreach ($type in 'HardLink','SymbolicLink') {
        New-Item -ItemType $type -Path $file -Target "$out/external.json" | Out-Null
        try {
            & $exe --project $project --inspect player | Out-Host
            Check 2
            "Rejected $type"
        } finally {Remove-Item -LiteralPath $file}
        if ((Get-FileHash -LiteralPath "$out/external.json").Hash -ne $hash) {throw 'External identity changed'}
    }
    if ((Get-FileHash -LiteralPath $watched).Hash -join ':' -ne $before) { throw 'Editor altered project content' }
    [IO.File]::WriteAllText($file,$source)
    "Verified read-only identity: $out"
} finally {Pop-Location}
