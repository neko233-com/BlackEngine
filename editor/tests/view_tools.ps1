#requires -Version 7.7
# Exercise the distributed authoring API and the real loader without a window.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..")
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/view-tools-$([guid]::NewGuid().ToString('N'))").FullName
$project=[IO.Directory]::CreateDirectory("$out/视图 QA").FullName
$broken=[IO.Directory]::CreateDirectory("$out/broken").FullName
$old=$env:WANG_EXE
"Evidence: $out"
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1"}')
    Copy-Item -LiteralPath "$root/examples/Editor" -Destination "$project/Editor" -Recurse
    Copy-Item -LiteralPath "$project/Editor/ToolbarViews.wang" -Destination "$project/Editor/Toolbar.wang"
    $status=@(& "$Engine/tools/editor-tool.ps1" -Project $project -Command Register)
    if ($status.Count -ne 1 -or $status[0] -cne 'Registered 7 commands') {throw "Unexpected registration: $status"}
    $catalog="$project/Editor/toolbar.beui"
    $hash=(Get-FileHash -LiteralPath $catalog).Hash
    [void][IO.Directory]::CreateDirectory("$broken/Editor")
    $text=[IO.File]::ReadAllText($catalog)
    [IO.File]::WriteAllText("$broken/Editor/toolbar.beui",$text.Replace("`tgame`n","`tGame`n"))
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/ViewTools.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    & "$out/bin/BlackEngine-Editor.exe" $project $broken | Tee-Object -FilePath "$out/probe.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/probe.log" -SimpleMatch 'PASS project view tools')) {
        throw 'Native view tools probe failed'
    }
    if ((Get-FileHash -LiteralPath $catalog).Hash -cne $hash) {throw 'The loader modified the project'}
} finally {
    $env:WANG_EXE=$old
    Pop-Location
}
