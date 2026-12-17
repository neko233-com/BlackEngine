#requires -Version 7.5
param([string]$Jdk = $env:JAVA_HOME)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$out = (New-Item "$root/build/android-verifier" -ItemType Directory -Force).FullName
$fixture = [IO.Directory]::CreateDirectory((Join-Path $out ([IO.Path]::GetRandomFileName()))).FullName
$ec = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    & "$root/tools/publish-player.ps1" -Signer $ec -Version 2147483647 -Rgb '01FF80' -OutDir $fixture
    & "$root/tools/cook-scene.ps1" -OutFile "$fixture/reference.bemesh"
    & "$root/tools/publish-player.ps1" -Signer $ec -Version 1 -Mesh "$fixture/reference.bemesh" -OutDir $fixture
    & "$root/tools/cook-texture.ps1" -OutFile "$fixture/reference.betex"
    & "$root/tools/publish-player.ps1" -Signer $ec -Version 2 -Texture "$fixture/reference.betex" -OutDir $fixture
    & "$root/tools/cook-audio.ps1" -OutFile "$fixture/reference.beaudio"
    & "$root/tools/publish-player.ps1" -Signer $ec -Version 3 -Audio "$fixture/reference.beaudio" -OutDir $fixture
    foreach ($version in 1,90,91,2) {
        $opt = @{ Signer=$ec; Version=$version; OutDir="$fixture/v$version" }
        if ($version -ne 91) {
            $opt.ApplicationId = $version -eq 90 ? 'com.example.game' : 'com.example.game.dev'
        }
        & "$root/tools/publish-player.ps1" -Rgb '01FF80' @opt
        & "$root/tools/publish-player.ps1" -Mesh "$fixture/reference.bemesh" @opt
        & "$root/tools/publish-player.ps1" -Texture "$fixture/reference.betex" @opt
        & "$root/tools/publish-player.ps1" -Audio "$fixture/reference.beaudio" @opt
        & "$root/tools/publish-bundle.ps1" -Rgb '01FF80' -Mesh "$fixture/reference.bemesh" -Texture "$fixture/reference.betex" -Audio "$fixture/reference.beaudio" @opt
    }
    # Exercise the real project publisher, not just in-memory wire samples.
    $sample="$fixture/project"
    & "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $sample
    $id=(& "$root/tools/player-identity.ps1" -Project $sample -RequireGraph).applicationId
    [IO.File]::WriteAllText("$fixture/project-id",$id)
    foreach ($version in 3,4,5) {
        $particles="$sample/assets/particles.json"
        if ($version -lt 5) {
            [ordered]@{format='blackengine.particles/1';enabled=$true;canvas=($version -eq 4);seed=2147483646;
                count=7;life=33;interval=18;x=-123;y=890;z=15;rgb='0100A3'} |
                ConvertTo-Json -Compress | Set-Content -LiteralPath $particles -Encoding utf8NoBOM
        } else { Remove-Item -LiteralPath $particles }
        & "$root/tools/publish-bundle.ps1" -Project $sample -CookCache "$fixture/cache" -Signer $ec -Version $version -OutDir "$fixture/v$version"
    }
    [IO.File]::WriteAllBytes("$fixture/public.der",$ec.ExportSubjectPublicKeyInfo())
} finally { $ec.Dispose() }
& "$Jdk/bin/javac.exe" --release 17 -d $out "$PSScriptRoot/PlayerBehavior.java" "$PSScriptRoot/UpdateManifest.java" "$PSScriptRoot/tests/ManifestTest.java" `
    "$PSScriptRoot/BundleStore.java" "$PSScriptRoot/tests/BundleTest.java" "$PSScriptRoot/tests/GraphTest.java" "$PSScriptRoot/tests/LayerTest.java" "$PSScriptRoot/tests/BehaviorTest.java" "$PSScriptRoot/tests/ScopeTest.java"
if ($LASTEXITCODE) { throw 'JDK compile failed' }
& "$Jdk/bin/java.exe" -cp $out com.blackengine.player.ScopeTest $fixture
if ($LASTEXITCODE) { throw 'BEP1 verification failed' }
& "$Jdk/bin/java.exe" -cp $out com.blackengine.player.ManifestTest $fixture
if ($LASTEXITCODE) { throw 'BE1/BE2/BE3/BE5 manifest verification failed' }
$bundle = [IO.Directory]::CreateDirectory("$fixture/bundle").FullName
& "$PSScriptRoot/tests/bundle-fixture.ps1" -Fixture $bundle
& "$Jdk/bin/java.exe" -cp $out com.blackengine.player.BundleTest $bundle
if ($LASTEXITCODE) { throw 'BE4 verification failed' }

$graph = [IO.Directory]::CreateDirectory("$fixture/graph").FullName
& "$PSScriptRoot/tests/graph-fixture.ps1" -Fixture $graph
& "$Jdk/bin/java.exe" -cp $out com.blackengine.player.GraphTest $graph
if ($LASTEXITCODE) { throw 'BPK2 verification failed' }

$layers = [IO.Directory]::CreateDirectory("$fixture/layers").FullName
& "$PSScriptRoot/tests/layer-fixture.ps1" -Fixture $layers
& "$Jdk/bin/java.exe" -cp $out com.blackengine.player.LayerTest $layers
if ($LASTEXITCODE) { throw 'Material layer verification failed' }

$behavior = [IO.Directory]::CreateDirectory("$fixture/behavior").FullName
& "$PSScriptRoot/tests/behavior-fixture.ps1" -Fixture $behavior
& "$Jdk/bin/java.exe" -cp $out com.blackengine.player.BehaviorTest $behavior
if ($LASTEXITCODE) { throw 'Behavior verification failed' }
