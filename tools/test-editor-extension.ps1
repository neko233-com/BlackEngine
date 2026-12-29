#requires -Version 7.7
# Disposable command/preview RPC checks, no real project or editor window.
param([switch]$Watch)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/../editor/tools/resolve-compiler.ps1"
$wang=Resolve-PublishedEditorCompiler
$run=New-BeRunCache
$project="$($run.FullName)/编辑器 QA"
$entry="$project/Editor/Extensions.wang"
$shell=Join-Path $PSHOME $(if ($IsWindows) {'pwsh.exe'} else {'pwsh'})

function Invoke-BeExtensionFixture([string]$Action,[string]$Target='',[string]$Payload='',[string]$Failure='') {
    $request=@{project=$project;action=$Action;path=$Target;payload=$Payload}|ConvertTo-Json -Compress
    $encoded=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($request))
    $info=[Diagnostics.ProcessStartInfo]::new($shell)
    foreach ($a in '-NoProfile','-NonInteractive','-File',"$PSScriptRoot/editor-extension.ps1",'-Request',$encoded) {$info.ArgumentList.Add($a)}
    $info.RedirectStandardError=$true
    $info.RedirectStandardOutput=$true
    $info.UseShellExecute=$false
    $info.KillOnParentExit=$true
    $child=[Diagnostics.Process]::Start($info)
    try {
        $stdout=$child.StandardOutput.ReadToEndAsync()
        $stderr=$child.StandardError.ReadToEndAsync()
        if (!$child.WaitForExit(12000)) {$child.Kill($true);throw 'Extension launcher failed to stop'}
        $text=$stdout.GetAwaiter().GetResult()
        $errorText=$stderr.GetAwaiter().GetResult()
        if ($Failure) {
            if (!$child.ExitCode -or $text -or !$errorText.Contains($Failure)) {throw "Expected '$Failure', got $errorText"}
            return
        }
        if ($child.ExitCode -or $errorText) {throw "Extension command failed: $errorText"}
        return $text
    } finally { $child.Dispose() }
}

try {
    [void][IO.Directory]::CreateDirectory("$project/Editor")
    [void][IO.Directory]::CreateDirectory("$project/assets")
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1"}')
    [IO.File]::WriteAllText("$project/assets/温度 样例.raw",'sample')
    Copy-Item -LiteralPath "$PSScriptRoot/../editor/examples/Editor/wang.toml" -Destination "$project/Editor/wang.toml"
    [IO.File]::WriteAllText("$project/Editor/Nested.wang",'pub fn Value()->string{return "v1";}')
    [IO.File]::WriteAllText($entry,'fn main(){Io.Println("unexpected");}')
    Invoke-BeExtensionFixture register -Failure 'E_EDITOR_ENTRY'
    [IO.File]::WriteAllText("$project/Editor/ProbeHost.wang",@'
pub class Request {
    pub fn Trigger(name:string,id:string)->bool{return name=="Reply";}
}
@Editor.Host
pub fn Start()->Request{return new Request{};}
'@)
    [IO.File]::WriteAllText($entry,@'
import os;
import "ProbeHost.wang" as host;
import "Nested.wang" as nested;
@Editor.Register
fn Reply(){
    const args=os.args();AssertEq(args.Len(),3);
    const action=args.Get(0);const path=args.Get(1);const payload=args.Get(2);
    if(action=="preview"){AssertEq(Json.AsString(Json.Get(Sys.FsReadText(path),"value")),"sample");}
    if(action=="command" && path=="timeout"){Time.SleepMs(60000);return;}
    if(action=="command" && (path=="exact" || path=="flood")){
        var line="x";
        for i in 0..18{line+=line;}
        Io.Print(line);
        if(path=="flood"){Io.Println("!");}
        return;
    }
    Io.Print(action+"|"+path+"|"+payload+"|"+nested.Value()+"\r\n");
}
'@)
    $payload='{"label":"A \"quoted\" 中文 ; $env:TEMP","n":3}'
    $target='assets/温度 样例.raw'
    if ((Invoke-BeExtensionFixture register) -cne "register|||v1`n") {throw 'Empty arguments or LF normalization failed'}
    if ((Invoke-BeExtensionFixture preview $target $payload) -cne "preview|$target|$payload|v1`n") {throw 'Project-relative read or literal context failed'}
    [IO.File]::WriteAllText("$project/Editor/Nested.wang",'pub fn Value()->string{return "v2";}')
    if ((Invoke-BeExtensionFixture inspect '' $payload) -cne "inspect||$payload|v2`n") {throw 'Imported source did not reload'}
    if ((Invoke-BeExtensionFixture command my_id $payload) -cne "command|my_id|$payload|v2`n") {throw 'Command id was not preserved'}
    if ((Invoke-BeExtensionFixture command exact).Length -ne 262144) {throw 'Expected full 256 KiB response'}
    Invoke-BeExtensionFixture command flood -Failure 'output exceeded'
    Invoke-BeExtensionFixture command '../foo' -Failure 'Invalid extension command id'
    Invoke-BeExtensionFixture preview 'assets/../Editor/Extensions.wang' -Failure 'Invalid preview path'
    Invoke-BeExtensionFixture register -Payload ('x'*8193) -Failure 'Context exceeds'
    Invoke-BeExtensionFixture command timeout -Failure 'timed out'
    [IO.File]::WriteAllText($entry,'fn main( {')
    Invoke-BeExtensionFixture register -Failure 'Wang extension failed'
    Write-Output 'PASS extension RPC registration, inspection, preview, command, reload, data bounds, timeout and errors'
    if ($Watch) {
        $engine=[IO.Path]::GetFullPath("$PSScriptRoot/..")
        . "$engine/tools/resolve-gui.ps1"
        $null=Get-BeGuiRoot
        [void][IO.Directory]::CreateDirectory("$project/Editor/Controls")
        [IO.File]::WriteAllText("$project/.watch-qa",'fixture')
        [IO.File]::WriteAllText("$project/Editor/Controls/Nested.wang",'pub fn Value()->string{return "v1";}')
        [IO.File]::WriteAllText($entry,@'
import os;
import "ProbeHost.wang" as host;
import "Controls/Nested.wang" as nested;
@Editor.Register
fn Reply(){
    const a=os.args();const id=a.Get(1);
    if(a.Get(0)=="register"){Io.Println("BEEXT1");return;}
    if(id=="changing" || id=="stopped"){
        Assert(Json.AsBool(Json.Get(Sys.FsWriteTextAtomic("assets/"+id+".started","yes"),"ok")));
        Time.SleepMs(500);
    }
    Io.Println("BEACTION1\nstatus\t"+nested.Value());
}
'@)
        $probe='tests/ExtensionWatch.test.wang'
        Push-Location -LiteralPath "$engine/editor"
        try {
            Invoke-BeProcess $wang @('check',$probe,'--ownership') 180 -SlotWaitSeconds 30
            $build=Invoke-BeBuildBin -Wang $wang -Entry $probe -Root "$engine/editor" -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
        } finally {Pop-Location}
        Push-Location -LiteralPath $project
        try {Invoke-BeProcess $build.Exe.FullName @($project,$engine) 100 -SlotWaitSeconds 30 -EditorShell}
        finally {Pop-Location}
    }
} finally {Close-BeRunCache $run}
