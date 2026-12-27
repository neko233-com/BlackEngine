#requires -Version 7.7
# Exercise static BEUI1 data through the real loader without a window.
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/view-tools-$([guid]::NewGuid().ToString('N'))").FullName
$project=[IO.Directory]::CreateDirectory("$out/视图 QA").FullName
$broken=[IO.Directory]::CreateDirectory("$out/broken").FullName
$old=$env:WANG_EXE
"Evidence: $out"
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1"}')
    [void][IO.Directory]::CreateDirectory("$project/Editor")
    $rows=@(
        'BEUI1'
        'author|green|Dropdown|Author|布景|scene'
        'locate|blue|Find|Find object|定位对象|group:author'
        'files|neutral|Project|Project assets|项目资源|group:author'
        'devices|blue|Devices|Devices|设备|game'
        'checks|gold|Dropdown|Checks|验收|game'
        'report|gold|Run|Shot checklist|镜头检查清单|group:checks'
        'log|neutral|Console|Open console|打开控制台|group:checks'
    )
    $catalog="$project/Editor/toolbar.beui"
    [IO.File]::WriteAllText($catalog,($rows -join "`n").Replace('|',"`t")+"`n")
    $hash=(Get-FileHash -LiteralPath $catalog).Hash
    [void][IO.Directory]::CreateDirectory("$broken/Editor")
    $text=[IO.File]::ReadAllText($catalog)
    [IO.File]::WriteAllText("$broken/Editor/toolbar.beui",$text.Replace("`tgame`n","`tGame`n"))
    $build=Invoke-BeBuildBin -Wang $Wang -Entry 'tests/ViewTools.wang' -OutDir "$out/bin" -Root $root -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30
    Invoke-BeProcess $build.Exe.FullName @($project,$broken) 60 -SlotWaitSeconds 30 | Tee-Object -FilePath "$out/probe.log"
    if (!(Select-String -LiteralPath "$out/probe.log" -SimpleMatch 'PASS project view tools')) {
        throw 'Native view tools probe failed'
    }
    if ((Get-FileHash -LiteralPath $catalog).Hash -cne $hash) {throw 'The loader modified the project'}
} finally {
    $env:WANG_EXE=$old
    Pop-Location
}
