#requires -Version 7.5
# Build-only regression: no ADB, production signing, installation or Xcode.
param([string]$Inspect)
$ErrorActionPreference='Stop'
$root=(Get-Item "$PSScriptRoot/../..").FullName
$out=if ($Inspect) { (Get-Item -LiteralPath $Inspect).FullName }
     else { [IO.Directory]::CreateDirectory("$root/build/mobile-main-$([guid]::NewGuid().ToString('N'))").FullName }
"Evidence: $out"
$project="$out/Orbit"
if (!$Inspect) {
    & "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project -ApplicationId com.neko233.mainprobe.orbit
    if ($LASTEXITCODE) {throw 'Project creation failed'}
}
$meta=Get-Content -Raw -LiteralPath "$project/blackengine.project.json" | ConvertFrom-Json
if ($meta.scene -cne 'assets/main.scene' -or $meta.template -cne 'demo3d') {throw 'Unexpected scene fixture'}
function EntryHash($Zip,[string]$Name) {
    $entry=$Zip.GetEntry($Name)
    if (!$entry -or $entry.Length -lt 216 -or $entry.Length -gt 138674680) { throw "Missing or invalid mesh: $Name" }
    $stream=$entry.Open()
    try { [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
    finally { $stream.Dispose() }
}

# Derive the two expected hashes directly from the template and graph tints,
# not from the staged assets or the logs of the player under test.
$expected=@{}
$work=[IO.Directory]::CreateTempSubdirectory('be-mobile-scene-').FullName
try {
    foreach ($group in 'main','night') {
        $plan=& "$root/tools/read-graph.ps1" -Graph "$project/assets/game.graph.json" -AssetGroup $group
        $inputScene=if ($group -eq 'main') {"$project/assets/main.scene"} else {"$project/assets/night.scene.json"}
        if ([IO.Path]::GetFullPath($inputScene) -cne $plan.Selected.scene) {throw "Wrong graph scene for $group"}
        & "$root/tools/cook-scene.ps1" -Scene $inputScene -Tint $plan.Selected.rgb -OutFile "$work/$group.bemesh"
        $expected[$group]=(Get-FileHash -LiteralPath "$work/$group.bemesh").Hash
    }
    if ($expected.main -eq $expected.night) {throw 'Test requires distinct scene bytes'}
} finally {
    [IO.File]::Delete("$work/main.bemesh"); [IO.File]::Delete("$work/night.bemesh")
    [IO.Directory]::Delete($work)
}

$results=@()
foreach ($group in 'night','main') {
    foreach ($format in 'apk','aab','ios') {
        $key="$group.$format"
        $opts=@{Project=$project;Target='android';OutDir="$out/$key"}
        if ($group -eq 'night') {$opts.AssetGroup='night'}
        $base='assets/base.bemesh'; $extra='assets/main.bemesh'
        $artifact="blackengine-game.$format"
        if ($format -eq 'aab') {
            $opts.AppBundle=$true; $base="base/$base"; $extra="base/$extra"
        } elseif ($format -eq 'ios') {
            $opts.Target='ios'; $artifact='BlackEngine-iOS.zip'
            $base='Player/default.bemesh'; $extra='Player/main.bemesh'
        }
        if (!$Inspect) { & "$root/tools/player.ps1" @opts *> "$out/$key.log" }
        $path="$out/$key/$artifact"
        $zip=[IO.Compression.ZipFile]::OpenRead($path)
        try {
            $meshes=@($zip.Entries | Where-Object FullName -Match '\.bemesh$')
            $count=if ($group -eq 'main') {1} else {2}
            if ($meshes.Count -ne $count -or ($zip.Entries.FullName -match '(^|/)Editor/|\.(scene|wang)$')) {
                throw "Unexpected resources in $key"
            }
            $startup=EntryHash $zip $base
            if ($startup -cne $expected[$group]) {throw "Wrong startup mesh in $key"}
            $backup=$null
            if ($group -eq 'night') {
                $backup=EntryHash $zip $extra
                if ($backup -cne $expected.main) {throw "Wrong main mesh in $key"}
            }
            $results+=[ordered]@{file="$key/$artifact";sha256=(Get-FileHash -LiteralPath $path).Hash;startup=$startup;mainExtra=$backup}
            "PASS $key meshes=$count"
        } finally {$zip.Dispose()}
    }
}
if ($Inspect) { $results | ConvertTo-Json }
else { $results | ConvertTo-Json | Set-Content -LiteralPath "$out/meshes.json" -Encoding utf8NoBOM }
