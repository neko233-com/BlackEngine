#requires -Version 7.5
# Exercise the distributed authoring API and the real loader without a window.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../../BlackEngine")
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
if (!$Wang) { $Wang="$root/../wang/target/release/wang.exe" }
$Wang=(Get-Item -LiteralPath $Wang).FullName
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
    Copy-Item -LiteralPath "$project/Editor/toolbar_views.wang" -Destination "$project/Editor/toolbar.wang"
    $status=@(& "$Engine/tools/editor-tool.ps1" -Project $project -Command Register)
    if ($status.Count -ne 1 -or $status[0] -cne 'Registered 7 commands') {throw "Unexpected registration: $status"}
    $catalog="$project/Editor/toolbar.beui"
    $hash=(Get-FileHash -LiteralPath $catalog).Hash
    [void][IO.Directory]::CreateDirectory("$broken/Editor")
    $text=[IO.File]::ReadAllText($catalog)
    [IO.File]::WriteAllText("$broken/Editor/toolbar.beui",$text.Replace("`tgame`n","`tGame`n"))
    & $Wang build-bin tests/view_tools.wang --backend native --no-plugins -o "$out/bin"
    if ($LASTEXITCODE) {throw 'Native view tools probe build failed'}
    & "$out/bin/BlackEngine-Editor.exe" $project $broken | Tee-Object -FilePath "$out/probe.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/probe.log" -SimpleMatch 'PASS project view tools')) {
        throw 'Native view tools probe failed'
    }
    if ((Get-FileHash -LiteralPath $catalog).Hash -cne $hash) {throw 'The loader modified the project'}
} finally {
    $env:WANG_EXE=$old
    Pop-Location
}
