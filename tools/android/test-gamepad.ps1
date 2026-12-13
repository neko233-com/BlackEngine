#requires -Version 7.5
param([string]$Jdk=$env:JAVA_HOME)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$out=[IO.Directory]::CreateDirectory("$root/build/android-gamepads/jvm-"+[guid]::NewGuid().ToString('N')).FullName
$javac=$Jdk ? "$Jdk/bin/javac.exe" : 'javac.exe'
$java=$Jdk ? "$Jdk/bin/java.exe" : 'java.exe'
& $javac --release 8 -encoding UTF-8 -d $out "$PSScriptRoot/PlayerInput.java" "$PSScriptRoot/tests/PlayerInputTest.java"
if ($LASTEXITCODE) { throw 'Android input tests did not compile' }
$defaults=& "$PSScriptRoot/../gamepad-map.ps1" -Map $null
$keys3d=& "$PSScriptRoot/../keyboard-map.ps1" -Map $null
$keys2d=& "$PSScriptRoot/../keyboard-map.ps1" -Map $null -Sprites
& $java -cp $out com.blackengine.player.PlayerInputTest @defaults @keys3d @keys2d | Tee-Object "$out/result.log"
if ($LASTEXITCODE) { throw 'Android input tests failed' }
"JVM evidence $out"
