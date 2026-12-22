#requires -Version 7.7
# Stage only reviewed model inputs. Never run the viewer in a user's asset tree.
[CmdletBinding()]
param(
    [ValidateSet('check','proof','play',IgnoreCase=$false)][string]$Mode='check',
    [Parameter(Mandatory)][string]$Model,
    [string]$Motion
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/gltf-tool.ps1"
$root=Split-Path -Parent $PSScriptRoot
$file=[IO.Path]::GetFullPath($Model,$PWD.Path)
$clip=if ($Motion) {[IO.Path]::GetFullPath($Motion,$PWD.Path)} else {''}
$sandbox=$env:WANG_SANDBOX
$storage=if (Get-BeInstalledBundle) {Get-BeInstalledData} else {$root}
if ($sandbox) {
    # Wang resolves relative paths against the sandbox even after a cwd
    # change. Check the original scope before creating the private lease.
    $fence=[IO.Path]::GetFullPath($sandbox,$PWD.Path)
    $locations=@($file,"$storage/.wang-tmp/be-guard")
    if ($clip) {$locations+=$clip}
    if ($Mode -ceq 'proof') {$locations+="$storage/build/proofs"}
    foreach ($location in $locations) {
        $relative=[IO.Path]::GetRelativePath($fence,$location).Replace('\','/')
        if ([IO.Path]::IsPathRooted($relative) -or $relative -ceq '..' -or $relative.StartsWith('../')) {
            throw "WANG_SANDBOX must include the model, motion, engine staging area and requested proof location. Outside scope: $location"
        }
    }
}
$run=New-BeRunCache
try {
    $work=$run.FullName
    $native=Get-BeInstalledApp 'model'
    $folder="$root/examples/ModelStudio"
    if (!$native -and !(Resolve-BeRegularFile 'src/main.wang' $folder)) {
        throw 'Model Studio is missing. Select a desktop installation with model support.'
    }
    $tool=Get-GltfInspectTool -Mmd
    if ($sandbox) {$env:WANG_SANDBOX=$work}
    $snapshot=Copy-BeMmdSnapshot -Path $file -Motion $clip -Folder $work -Tool $tool -Textures -ReadOnly
    if ($sandbox) {$env:WANG_SANDBOX=$sandbox}
    if ($native) {
        $app=[pscustomobject]@{Exe=[IO.FileInfo]::new($native.path);Cached=$false;CacheBypass='prebuilt';ElapsedMs=0;CompileMs=0;Sha256=$native.sha256}
    } else {
        $wang=Get-Wang
        Push-Location -LiteralPath $folder
        try {
            $app=Invoke-BeBuildBin -Wang $wang -Root $root -Entry 'src/main.wang' -OutDir "$work/bin" -LockedGui -RequireOwnership -SlotWaitSeconds 30 -TimeoutSeconds 300 -ExtraArgs @('--backend','native','--no-plugins')
        } finally {Pop-Location}
    }
    $modes=@{check='--check';proof='--proof-hd';play='--play'}
    $arguments=@($modes[$Mode],[IO.Path]::GetFileName($snapshot.path))
    if ($clip) {$arguments+='motion.vmd'}
    if ($Mode -ceq 'proof') {[void][IO.Directory]::CreateDirectory("$work/build")}
    $limit=if ($Mode -ceq 'play') {28800} else {120}
    $lines=[Collections.Generic.List[string]]::new()
    Push-Location -LiteralPath $work
    try {
        if ($sandbox) {$env:WANG_SANDBOX=$work}
        Invoke-BeProcess $app.Exe.FullName $arguments $limit -SlotWaitSeconds 30 | ForEach-Object {$lines.Add([string]$_)}
    } catch {
        throw ($_.Exception.Message+"`n"+(($lines | Select-Object -Last 12) -join "`n"))
    } finally {Pop-Location}
    if ($lines.Count -ne 1) {throw 'Expected one Model Studio response'}
    $report=$lines[0] | ConvertFrom-Json -DateKind String
    if ($report.ok -isnot [bool] -or !$report.ok) {throw "Model Studio rejected the snapshot: $($lines[0])"}
    $pictures=@()
    if ($Mode -ceq 'proof') {
        Test-BeCachePath "$work/build"
        $names=@('ModelStudio-HD.png')
        foreach ($name in 'ModelStudio-Rest-HD.png','ModelStudio-Portrait-HD.png') {
            if ([IO.Path]::Exists("$work/build/$name")) {$names+=$name}
        }
        foreach ($name in $names) {
            if (!(Resolve-BeRegularFile $name "$work/build")) {throw "Missing proof: $name"}
        }
        Test-BeCachePath "$storage/build"
        Test-BeCachePath "$storage/build/proofs"
        $out="$storage/build/proofs/model-$([Guid]::NewGuid().ToString('N'))"
        [void][IO.Directory]::CreateDirectory($out)
        [IO.File]::WriteAllText("$out/.be-owner",'be.demo.proof/1')
        foreach ($name in $names) {
            [IO.File]::Copy("$work/build/$name","$out/$name")
            $pictures+="$out/$name"
        }
    }
    [ordered]@{
        ok=$true;demo='model';mode=$Mode;headless=($Mode -ceq 'check');prebuilt=[bool]$native;ownership=$(if (!$native) {$true})
        cacheHit=$app.Cached;bypass=$app.CacheBypass;buildMs=$app.ElapsedMs;compileMs=$app.CompileMs;sha256=$app.Sha256
        modelSha256=$snapshot.sha256;textureMode=$snapshot.mode;textureCount=$snapshot.files.Count;report=$report;pictures=$pictures
    } | ConvertTo-Json -Depth 16 -Compress
} finally {
    if ($sandbox) {$env:WANG_SANDBOX=$sandbox}
    Close-BeRunCache $run
}
