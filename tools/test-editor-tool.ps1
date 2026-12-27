#requires -Version 7.7
# Trusted one-shot Wang commands, no installed Editor, user project or game build.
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
entry = "Commands/check.wang"
'@)
[IO.File]::WriteAllText("$dir/Commands/check.wang",'fn main() { Io.Println("Explicit handler"); }')
"Evidence: $work"
[IO.File]::WriteAllText($target,"BEUI1")
$before=(Get-FileHash -LiteralPath $target).Hash
foreach ($id in 'Register','CHECK','1bad','../check',('a'*33),'missing') {
    $accepted=$false
    try { $null=& $tool -Project $project -Command $id; $accepted=$true } catch {}
    if ($accepted) {throw "Unexpected editor command $id"}
}
$output=@(& $tool -Project $project -Command check)
if ($output.Count -ne 1 -or $output[0] -cne 'Explicit handler') {throw 'Wrong command output'}
if ((Get-FileHash -LiteralPath $target).Hash -cne $before) {throw 'A command rewrote toolbar data'}
'PASS explicit project command, invalid IDs, removed registration path and preserved toolbar data'
