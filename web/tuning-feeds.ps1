#requires -Version 7.5
using namespace System.Security.Cryptography
param([Parameter(Mandatory)][string]$OutDir)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$stage=Get-Item -LiteralPath $OutDir -Force
if (!$stage.PSIsContainer -or $stage.LinkType -or (Get-ChildItem -LiteralPath $OutDir -Force)) {throw 'Use an empty test folder'}
$OutDir=$stage.FullName
$key=[ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
$ascii=[Text.Encoding]::ASCII
try {
    [IO.File]::WriteAllBytes("$OutDir/public.der",$key.ExportSubjectPublicKeyInfo())
    foreach ($name in 'garden','islands') {
        $source=($name -eq 'garden') ? 'garden-v2' : 'islands'
        $dir="$OutDir/$name"
        $copy="$dir/project"
        $id="com.neko233.samples.$name"
        $app="$root/dist/projects/$id/web"
        $null=New-Item -ItemType Directory -Path $copy
        foreach ($item in 'assets','src','game.settings.json','player.settings.json','blackengine.project.json','wang.toml') {
            Copy-Item -Recurse -LiteralPath "$root/build/$source/$item" -Destination $copy
        }
        $game=Get-Content "$copy/game.settings.json" -Raw | ConvertFrom-Json
        $params=@{Signer=$key;CookCache="$dir/cache"}
        foreach ($version in 1,2,3) {
            $game.speed=@(1,3,4)[$version-1]
            $game.palette=[int]($version -eq 3)
            $game | ConvertTo-Json | Set-Content "$copy/game.settings.json" -Encoding utf8NoBOM
            & "$root/tools/publish-bundle.ps1" @params -Version $version -Project $copy -OutDir "$dir/v$version"
        }
        $graph="$copy/assets/game.graph.json"
        & "$root/tools/publish-bundle.ps1" @params -ApplicationId $id -Graph $graph -Version 4 -OutDir "$dir/v4"
        & "$root/tools/publish-bundle.ps1" @params -ApplicationId $id -Graph $graph -GameSpeed 2 -Version 5 -OutDir "$dir/v5"
        & "$root/tools/publish-bundle.ps1" -Signer $key -ApplicationId $id -Rgb FF6247 -Mesh "$app/base.bemesh" -Texture "$app/base.betex" -Audio "$app/base.beaudio" -Version 6 -OutDir "$dir/v6"

        # Higher, correctly signed catalog with an invalid speed: no chunk may be requested.
        $null=New-Item -ItemType Directory -Path "$dir/bad"
        $original=(Get-Content "$dir/v1/bundle.txt" -Raw).Split(':')[2]
        $catalog=[IO.File]::ReadAllText("$dir/v1/$original.becat",$ascii)
        if (!$catalog.StartsWith("BPK3:10000:main:1`n")) {throw 'Expected BPK3 main speed 1'}
        $bytes=$ascii.GetBytes($catalog.Replace("main:1`n","main:9`n"))
        $hash=[Convert]::ToHexStringLower([SHA256]::HashData($bytes))
        [IO.File]::WriteAllBytes("$dir/bad/$hash.becat",$bytes)
        $message="BE4:99:$hash"
        $signature=$key.SignData($ascii.GetBytes("BEP1:${id}:$message"),[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
        [IO.File]::WriteAllText("$dir/bad/bundle.txt",$message + ':' + [Convert]::ToBase64String($signature),$ascii)
    }
} finally { $key.Dispose() }
