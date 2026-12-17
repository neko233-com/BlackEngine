#requires -Version 7.5
# Export only: use disposable projects, no HTTP server, browser or deployment.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/web/export-$([guid]::NewGuid().ToString('N'))").FullName
$builder="$PSScriptRoot/export-web.ps1"
$rejected=0
function Reject([string]$Path,[string]$Reason) {
    try { $null=& $builder -Project $Path } catch {
        if ($_.Exception.Message -notmatch $Reason) { throw }
        $script:rejected++
        return
    }
    throw "Expected rejection: $Reason"
}
function Export-Game([string]$Path,[bool]$Sprites) {
    $identity=& "$PSScriptRoot/player-identity.ps1" -Project $Path
    $post=& "$PSScriptRoot/read-post-settings.ps1" -Project $Path
    $lines=@(& pwsh -NoProfile -File $builder -Project $Path)
    if ($LASTEXITCODE -or $lines.Count -ne 1) { throw "Expected one successful JSON report for $Path" }
    $report=$lines[0] | ConvertFrom-Json
    $dir=$report.output
    if ($report.platform -cne 'web' -or $report.backend -cne 'webgpu' -or $report.fallback -cne 'webgl2' -or !$report.localOnly -or
        $report.entry -cne 'index.html' -or $report.applicationId -cne $identity.applicationId -or
        [IO.Path]::GetDirectoryName($dir) -cne (Join-Path $Path 'build') -or
        [IO.Path]::GetFileName($dir) -cnotmatch '\Aweb-[0-9a-f]{32}\z' -or
        (ConvertTo-Json -InputObject $post -Compress) -cne (ConvertTo-Json -InputObject $report.post -Compress)) {
        throw "Invalid Web export result: $($lines[0])"
    }
    foreach($module in 'graphics','assetbundle','webgl2'){
        if(![IO.File]::Exists("$dir/$module.mjs")){throw "Missing Web module $module"}
    }
    $html=[IO.File]::ReadAllText("$dir/index.html")
    $enabled=$null -ne $post -and $post.enabled
    if ($html.Contains(' data-sprites ') -ne $Sprites -or $html.Contains(' data-post=') -ne $enabled -or
        [IO.File]::Exists("$dir/post.mjs") -ne $enabled -or [IO.File]::Exists("$dir/game-host.mjs") -or
        [IO.File]::ReadAllText("$dir/updates.json") -cne 'null' -or
        !(Get-Item -LiteralPath "$dir/gameplay.wasm").Length) { throw "Invalid offline Web export: $dir" }
    $report
}
function Fingerprint([string]$Path) {
    (Get-ChildItem -LiteralPath $Path -File -Recurse -Force | Sort-Object FullName | ForEach-Object {
        "$($_.FullName):$((Get-FileHash -LiteralPath $_.FullName).Hash)"
    }) -join ','
}

$a=Join-Path $root '导出 2D'
$b=Join-Path $root '导出 3D'
$null=& "$PSScriptRoot/templates.ps1" -Action Create -Project $a -Id demo2d -ScenePreset gameplay
$null=& "$PSScriptRoot/templates.ps1" -Action Create -Project $b -Id demo3d -ScenePreset gameplay
$link=if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
$alias=New-Item -ItemType $link -Path "$root/linked" -Target $a
try { Reject "$root/linked" 'Linked Web export path' }
finally { if ($alias.LinkType -eq $link) { [IO.Directory]::Delete($alias.FullName) } }
$outside=[IO.Directory]::CreateDirectory("$root/outside").FullName
$alias=New-Item -ItemType $link -Path "$a/build" -Target $outside
try {
    Reject $a 'Linked Web export path'
    if (Get-ChildItem -LiteralPath $outside -Force) { throw 'Wrote into linked build' }
} finally {
    if ($alias.LinkType -eq $link) { [IO.Directory]::Delete($alias.FullName) }
}

$first=Export-Game $a $true
$hash=Fingerprint $first.output
$volume=[ordered]@{format='be.post/1';enabled=$true;tonemap=$true;brightness=12;contrast=300
    saturation=208;vignette_strength=112;vignette_radius=120;bloom_threshold=164;bloom_strength=96}
[IO.File]::WriteAllText("$a/assets/post.json",($volume | ConvertTo-Json -Compress))
$second=Export-Game $a $true
if ($second.output -eq $first.output -or (Fingerprint $first.output) -cne $hash) { throw 'Replaced an existing export' }
$volume.enabled=$false
[IO.File]::WriteAllText("$b/assets/post.json",($volume | ConvertTo-Json -Compress))
$third=Export-Game $b $false

$before=Fingerprint "$a/build"
[IO.File]::WriteAllText("$a/assets/game.graph.json",'{}')
Reject $a 'Web player build failed'
[IO.File]::WriteAllText("$a/assets/post.json",'{}')
Reject $a 'Invalid assets/post.json'
$null=New-Item -ItemType HardLink -Path "$root/gameplay-alias" -Target "$a/src/gameplay.wang"
try { Reject $a 'Linked Web export input' }
finally { [IO.File]::Delete("$root/gameplay-alias") }
if ((Fingerprint "$a/build") -cne $before -or @(Get-ChildItem -LiteralPath "$a/build" -Force).Count -ne 2) {
    throw 'A failed build changed a prior export or left staging files'
}
$json=[ordered]@{exports=@($first,$second,$third);rejected=$rejected} | ConvertTo-Json -Depth 5
[IO.File]::WriteAllText("$root/results.json",$json)
"PASS: 3 local Web exports; $rejected rejected; $root/results.json"
