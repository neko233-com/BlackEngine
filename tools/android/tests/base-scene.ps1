#requires -Version 7.5
# Exercise the actual packer preflight. Guard the output path even if a validation regresses.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
$dir = [IO.Directory]::CreateDirectory("$root/build/android-models/invalid-$([guid]::NewGuid())").FullName
$mesh = "$dir/valid.bemesh"
$texture = "$dir/array.betex"
& "$root/tools/cook-scene.ps1" -Scene "$root/assets/behavior.scene.json" -OutFile $mesh
& "$root/tools/cook-texture.ps1" -Texture "$root/assets/warm.layers.json" -OutFile $texture
[IO.File]::WriteAllBytes("$dir/short.bemesh",[byte[]]::new(212))
$bad = [IO.File]::ReadAllBytes($mesh)
[BitConverter]::GetBytes([single]::NaN).CopyTo($bad,480)
[IO.File]::WriteAllBytes("$dir/nan.bemesh",$bad)
$sentinel = "$dir/blackengine-game.apk"
[IO.File]::WriteAllText($sentinel,'previous artifact')
function Reject([string]$Path,[string]$Pattern,[hashtable]$Options=@{}) {
    try {
        & "$root/tools/pack-apk.wang.ps1" -BaseScene $Path -OutDir $dir @Options
        throw 'Accepted invalid scene'
    } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        if ([IO.File]::ReadAllText($sentinel) -ne 'previous artifact') { throw 'Invalid input clobbered output' }
    }
}
Reject '' 'absolute'
Reject 'relative.bemesh' 'absolute'
Reject "$dir/none.bemesh" 'none.bemesh'
Reject "$dir/short.bemesh" 'Invalid base scene'
Reject "$dir/nan.bemesh" 'Invalid float at 120'
Reject $mesh 'Missing material layer in base scene'
Reject $mesh 'Multi-layer scene requires a BE4 bundle' @{ BaseTexture=$texture; DevelopmentFeed=$true }
Reject '' 'Game requires' @{ Game=$true; Entry="$root/src/player_geometry.wang" }
Reject $mesh 'Game requires' @{ Game=$true }
$bad = [IO.File]::ReadAllBytes($mesh)
$slotFile = "$dir/bad-slot.bemesh"
foreach ($code in 17664,1025,1540) { # slot 17, compact material on slot 1, material remainder 516
    [BitConverter]::GetBytes([single]$code).CopyTo($bad,130*4)
    [IO.File]::WriteAllBytes($slotFile,$bad)
    Reject $slotFile 'Invalid rotation or material code at 130'
}
[BitConverter]::GetBytes([single]1280).CopyTo($bad,130*4)
[IO.File]::WriteAllBytes($slotFile,$bad)
Reject $slotFile 'Mixed material codes at 141'
Reject $mesh 'Sprites requires' @{ Sprites=$true; BaseTexture=$texture }
Reject $mesh 'Sprites requires' @{ Game=$true; Sprites=$true }
Reject $mesh 'Sprite atlas must' @{ Game=$true; Sprites=$true; Entry="$root/src/player_geometry.wang"; BaseTexture=$texture }
$atlas = "$dir/wrong-size.betex"
$payload = [byte[]]::new(1048588)
[Text.Encoding]::ASCII.GetBytes('BTX1').CopyTo($payload,0)
[BitConverter]::GetBytes([int]256).CopyTo($payload,4)
[BitConverter]::GetBytes([int]1024).CopyTo($payload,8)
[IO.File]::WriteAllBytes($atlas,$payload)
Reject $mesh 'Sprite atlas must' @{ Game=$true; Sprites=$true; Entry="$root/src/player_geometry.wang"; BaseTexture=$atlas }
$game = @{ Game=$true; Entry="$root/src/player_geometry.wang"; BaseTexture=$texture }
Reject $mesh 'Invalid applicationId' $game
$game.Package = 'org.example.game'
Reject $mesh 'Invalid version' $game
$game.VersionName = '1.0.0'
$game.VersionCode = 10000
Reject $mesh 'Invalid build' $game
$game.VersionCode = 2
$game.Label = 'A'+[char]10+'B'
Reject $mesh 'Invalid Android label' $game
$game.Label = ' '
Reject $mesh 'Invalid Android label' $game
$game.Label = 'x'*81
Reject $mesh 'Invalid Android label' $game
$game.Label = 'Frame test'
$game.MeasureFrames = 1800
Reject $mesh 'dedicated offline probe' $game
$game.Package = 'com.neko233.frameprobe.p' + '0'*24
Reject $mesh 'Unexpected probe output' $game
$game.Keystore = 'not-used'
Reject $mesh 'dedicated offline probe' $game
$game.Remove('Keystore')
$game.UpdateUrl = 'https://example.invalid/'
Reject $mesh 'dedicated offline probe' $game
'Base scene preflight: 27 negative cases passed; previous APK unchanged'
