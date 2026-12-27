#requires -Version 7.5
# Real Wang registrations, no installed Editor, user project or game build.
$ErrorActionPreference='Stop'
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$work=[IO.Directory]::CreateDirectory("$root/build/editor-tool-$([guid]::NewGuid().ToString('N'))").FullName
$project="$work/测试 Game"
$dir="$project/Editor"
$target="$dir/toolbar.beui"
$tool="$PSScriptRoot/editor-tool.ps1"
[void][IO.Directory]::CreateDirectory("$dir/Commands")
[IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1"}')
[IO.File]::WriteAllText("$dir/wang.toml",@'
[package]
name = "toolbar-test"
version = "0.1.0"
entry = "Toolbar.wang"
'@)
[IO.File]::WriteAllText("$dir/Commands/check.wang",'fn main() { Io.Println("Explicit handler"); }')
"Evidence: $work"
$results=[Collections.Generic.List[string]]::new()

function Register([string]$Case,[string[]]$Rows,[string]$ErrorText='') {
    # All rows are literals from these fixtures. Only emit through Wang stdout.
    $body=foreach ($row in $Rows) { '    Io.Println("'+$row.Replace('|','\t')+'");' }
    [IO.File]::WriteAllLines("$dir/Toolbar.wang",@('fn main() {')+$body+@('}'))
    $before=if (Test-Path -LiteralPath $target) { (Get-FileHash -LiteralPath $target).Hash }
    $errorMessage=''
    try { $status=@(& $tool -Project $project -Command Register) }
    catch { $errorMessage=$_.Exception.Message }
    if ($errorMessage -cne $ErrorText) { throw "$Case expected '$ErrorText', got '$errorMessage'" }
    if ($ErrorText) {
        $after=if (Test-Path -LiteralPath $target) { (Get-FileHash -LiteralPath $target).Hash }
        if ($before -cne $after) {throw "$Case replaced the toolbar after failure"}
    } else {
        if ($status.Count -ne 1 -or $status[0] -cne "Registered $($Rows.Count) commands") {
            throw "$Case unexpected output: $status"
        }
        $expected='BEUI1'+[char]10+($Rows -join [char]10).Replace('|',[char]9)+[char]10
        $bytes=[IO.File]::ReadAllBytes($target)
        if (![Linq.Enumerable]::SequenceEqual($bytes,[Text.Encoding]::UTF8.GetBytes($expected))) {
            throw "$Case bytes differ from the exact BEUI1 stream"
        }
    }
    if (Get-ChildItem -LiteralPath $dir -Force -Filter '.registration-*') {throw "$Case left temporary files"}
    $results.Add($Case)
}

$a='entry|green|Dropdown|Scenes|场景|left'
$b='qa|gold|Dropdown|Checks|校验|right'
$leaf='focus|blue|node123|Locate|定位|group:entry'
$run='check|neutral|Run|Run review|执行检查|group:qa'
$classic='find|blue|Find|Find|搜索'
$menu='browse|neutral|Project|Files|文件|menu'
$invalid='Invalid toolbar command'
$parentError='Toolbar child requires a previously declared dropdown'
$zoneError='Toolbar dropdown requires a top, left, right, play-before, play-after, scene, game or inspector zone'

Register 'orphan-in-new-project' @($leaf) $parentError
Register 'legacy' @($classic,$menu,'off|gold|Console|Log|日志|hidden')
Register 'play-bar' @('code|blue|window:Code|Scripts|脚本|play-before',$b.Replace('right','play-after'),'slow|neutral|TimeScale:0.25|Slow|慢放|group:qa','fast|green|TimeScale:2|Fast|快放|group:qa')
Register 'invalid-rate' @('rate|blue|TimeScale:2.01|Fast|快放|play-after') $invalid
Register 'view-buttons' @('focus|blue|Find|Locate|定位|scene','check|gold|Run|Inspect|检查|game')
Register 'inspector-buttons' @('inspect|green|Run|Validate|校验|inspector',$b.Replace('right','inspector'),$run)
Register 'inspector-case' @('inspect|green|Run|Validate|校验|Inspector') $invalid
Register 'view-groups' @($a.Replace('left','scene'),$b.Replace('right','game'),$leaf,$run)
Register 'cross-view-duplicate' @('check|blue|Run|Check|检查|scene','check|gold|Run|Check|检查|game') $invalid
Register 'view-case' @('focus|blue|Find|Locate|定位|Scene') $invalid
Register 'view-group-case' @($b.Replace('right','Game'),$run) $zoneError
Register 'mixed' @($a,$classic,$b,$leaf,$menu,$run,'main|blue|Scene|Scene|场景|group:entry')
Copy-Item -LiteralPath $target -Destination "$work/mixed.beui"
$output=@(& $tool -Project $project -Command check)
if ($output.Count -ne 1 -or $output[0] -cne 'Explicit handler') {throw 'Wrong command output'}
Register 'empty' @($a) 'Empty toolbar dropdown'
Register 'one-empty' @($a,$b,$leaf) 'Empty toolbar dropdown'
Register 'no-zone' @('group|blue|Dropdown|List|列表') $zoneError
foreach ($zone in 'menu','hidden','group:entry','Left') {
    Register "invalid-header-$zone" @($a,$leaf,$b.Replace('right',$zone),$run) $zoneError
}
Register 'forward-reference' @($leaf,$a) $parentError
Register 'ordinary-parent' @($classic,$leaf.Replace('group:entry','group:find')) $parentError
Register 'nested-child' @($a,$leaf,$run.Replace('group:qa','group:focus')) $parentError
Register 'duplicate-header' @($a,$leaf,$a) $invalid
Register 'duplicate-child' @($a,$b,$leaf,$run.Replace('check|','focus|')) $invalid
Register 'duplicate-ordinary' @($a,$leaf,$classic.Replace('find|','entry|')) $invalid
Register 'disallowed-handler' @($a,$leaf.Replace('node123','../oops')) $invalid
Register 'unknown-zone' @($menu.Replace('menu','invalid')) $invalid
foreach ($ref in 'group:Entry','Group:entry','group:','group:entry/other','group:entry ') {
    Register "invalid-child-$ref" @($a,$leaf.Replace('group:entry',$ref)) $invalid
}
$full=@($a.Replace('left','top'))
foreach ($i in 1..127) { $full+="n$i|green|Scene|Open $i|打开 $i|group:entry" }
Register 'exact-limit' $full
Register 'over-limit' ($full+@($classic)) 'Expected 1..128 toolbar commands'
$summary=[ordered]@{passed=$results.Count;cases=$results.ToArray();handler=$output[0];snapshotSha256=(Get-FileHash $target).Hash}
$summary | ConvertTo-Json | Set-Content -LiteralPath "$work/results.json" -Encoding utf8NoBOM
"PASS $($results.Count) registration cases and explicit command execution"
