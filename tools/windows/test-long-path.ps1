#requires -Version 7.7
# Default checks are headless and do not run a Windows executable.
param([switch]$Native)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
$manifest="$PSScriptRoot/BlackEngine.manifest"
$xml=[xml][IO.File]::ReadAllText($manifest)
$ns=[Xml.XmlNamespaceManager]::new($xml.NameTable)
$ns.AddNamespace('a','urn:schemas-microsoft-com:asm.v1')
$ns.AddNamespace('b','urn:schemas-microsoft-com:asm.v3')
$ns.AddNamespace('w','http://schemas.microsoft.com/SMI/2016/WindowsSettings')
$flags=$xml.SelectNodes('/a:assembly/b:application/b:windowsSettings/w:longPathAware',$ns)
$permission=$xml.SelectNodes('/a:assembly/b:trustInfo/b:security/b:requestedPrivileges/b:requestedExecutionLevel',$ns)
if ($flags.Count -ne 1 -or $flags[0].InnerText -cne 'true' -or
    $permission.Count -ne 1 -or $permission[0].level -cne 'asInvoker' -or $permission[0].uiAccess -cne 'false') {
    throw 'Expected one longPathAware opt-in with the normal asInvoker execution level'
}
$inputs=[IO.File]::ReadAllLines("$root/scripts/windows-authoring.txt")
if ($inputs.Where({$_ -ceq 'tools/windows/BlackEngine.manifest'}).Count -ne 1) {throw 'Missing installed player manifest input'}
foreach ($name in 'windows/build.ps1','demo-player/build.ps1') {
    $text=[IO.File]::ReadAllText("$root/tools/$name")
    foreach ($required in '1 24 "BlackEngine.manifest"','/MANIFEST:NO','Copy-Item -LiteralPath') {
        if (!$text.Contains($required)) {throw "Missing manifest resource wiring in $name ($required)"}
    }
}
foreach ($name in 'tools/windows/build.ps1','tools/demo-player/build.ps1','tools/windows/long-path.ps1','editor/tools/native-editor.ps1') {
    $errors=$null
    [void][Management.Automation.Language.Parser]::ParseFile("$root/$name",[ref]$null,[ref]$errors)
    if ($errors.Count) {throw $errors[0]}
}
if ($Native) {
    if (!$IsWindows) {throw 'Native resource readback requires a Windows build host'}
    . "$root/scripts/guard.ps1"
    . "$PSScriptRoot/long-path.ps1"
    $wang=Get-Wang
    $lease=New-BeRunCache
    try {
        $work=$lease.FullName
        $built=Invoke-BeBuildBin -Wang $wang -Root $root -Entry "$PSScriptRoot/tests/LongPathRead.wang" -OutDir "$work/native" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -SlotWaitSeconds 30
        $second=Join-Path $work 'second.exe'
        [IO.File]::Copy($built.Exe.FullName,$second)
        $options=@{File=$built.Exe.FullName;Work=$work;Wang=$wang;Root=$root}
        $after=Set-BeWindowsLongPath @options
        if ($after -eq $built.Sha256 -or $after -ne (Set-BeWindowsLongPath @options -VerifyOnly)) {throw 'Missing manifest round trip'}
        if ($after -ne (Set-BeWindowsLongPath -File $second -Work $work -Wang $wang -Root $root)) {throw 'Non-reproducible PE manifest'}
        $rejected=$false
        try {$null=Set-BeWindowsLongPath @options} catch {
            if ($_.Exception.Message -notlike '*existing resources*') {throw}
            $rejected=$true
        }
        if (!$rejected -or $after -ne (Get-BeSha256File $built.Exe.FullName)) {throw 'Resource collision was not preserved'}
        # Exercise the process opt-in, without an extended path prefix or policy writes.
        $dir=$work
        while ($dir.Length -lt 300) {$dir=Join-Path $dir '新工程 场景演出与角色美术参考目录'}
        [void][IO.Directory]::CreateDirectory($dir)
        $inputFile=Join-Path $dir 'path.txt'
        [IO.File]::WriteAllBytes($inputFile,[byte[]]@(66,69,49))
        $name=[Convert]::ToHexString([Text.Encoding]::UTF8.GetBytes($inputFile))
        $read=Invoke-BeProcess $built.Exe.FullName @($name) 30 -SlotWaitSeconds 30
        if ($read -cne 'BE_LONG_PATH_OK') {throw 'Long path read failed. Check the Windows build and LongPathsEnabled policy.'}
    } finally {Close-BeRunCache $lease}
}
[ordered]@{ok=$true;playerManifests=2;win32ResourceRoundTrip=[bool]$Native;readPathUnits=$(if ($Native) {$inputFile.Length})} | ConvertTo-Json -Compress
