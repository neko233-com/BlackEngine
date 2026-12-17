#requires -Version 7.5
param([string]$Jdk=$env:JAVA_HOME)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$out=[IO.Directory]::CreateDirectory("$root/build/android-log-tests/"+[guid]::NewGuid().ToString('N')).FullName
$javac=$Jdk ? "$Jdk/bin/javac.exe" : 'javac.exe'
$java=$Jdk ? "$Jdk/bin/java.exe" : 'java.exe'
& $javac --release 8 -encoding UTF-8 -d $out "$PSScriptRoot/RollingLog.java" "$PSScriptRoot/tests/RollingLogTest.java"
if ($LASTEXITCODE) { throw 'Rolling log tests did not compile' }
& $java -cp $out com.blackengine.player.RollingLogTest "$out/private"
if ($LASTEXITCODE) { throw 'Rolling log tests failed' }
"JVM evidence $out"
