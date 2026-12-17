#requires -Version 7.5
param([Parameter(Mandatory)][string]$Fixture)
$ErrorActionPreference='Stop'
$cook = "$PSScriptRoot/../../cook-audio.ps1"
& $cook -OutFile "$Fixture/base.beaudio"
'{"format":"be.audio/1","clips":[{"id":1,"name":"long","tones":[[553,6000,1600]]}]}' |
    Set-Content "$Fixture/long.json" -Encoding utf8NoBOM
& $cook -Audio "$Fixture/long.json" -OutFile "$Fixture/long.beaudio"
# 326428 bytes: two BE4 chunks with a 64284-byte tail.
'{"format":"be.audio/1","clips":[{"id":1,"name":"main","tones":[[440,1500,1600]]},{"id":2,"name":"alt","tones":[[880,200,1600]]}]}' |
    Set-Content "$Fixture/sound.json" -Encoding utf8NoBOM
& $cook -Audio "$Fixture/sound.json" -OutFile "$Fixture/sound.beaudio"
