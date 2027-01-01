# Synthetic input-integrity checks. Creates one fresh ignored fixture and does
# not alter the previously built run or execute its Player.
#requires -Version 7.5
param([Parameter(Mandatory)][string]$RunDirectory)
$ErrorActionPreference='Stop'; $PSNativeCommandUseErrorActionPreference=$false
. "$PSScriptRoot/paths.ps1"
$engine=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$root=Get-BeStaticPlainPath (Join-Path $engine 'build/static-two-gpu')
$source=Get-BeStaticPlainPath $RunDirectory
if(($root.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
   ($source.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $source.Parent.FullName -ine $root.FullName -or
   $source.Name -cnotmatch '^run-[a-f0-9]{32}$'){throw 'Invalid positive run'}
$null=Get-BeStaticPlainPath "$source/.owned"; $null=Get-BeStaticPlainPath "$source/evidence.json"
$null=Get-BeStaticPlainPath "$source/dual/wang_embed.dll"
if((Get-Content -Raw -LiteralPath "$source/.owned") -cne 'static-two-layer-gpu/1'){throw 'Invalid run marker'}
$fixture=Join-Path $root.FullName ('run-'+[guid]::NewGuid().ToString('N'))
if([IO.Path]::Exists($fixture)){throw 'Fixture already exists'}
[IO.Directory]::CreateDirectory($fixture) | Out-Null
[IO.File]::WriteAllText("$fixture/.owned",'static-two-layer-gpu/1')
[IO.File]::Copy("$source/evidence.json","$fixture/evidence.json",$false)
[IO.Directory]::CreateDirectory("$fixture/dual") | Out-Null
[IO.File]::WriteAllText("$fixture/dual/player.exe",'not a program')
[IO.File]::Copy("$source/dual/wang_embed.dll","$fixture/dual/wang_embed.dll",$false)
$pwsh=(Get-Process -Id $PID).Path
$output=@(& $pwsh -NoProfile -File "$PSScriptRoot/test.ps1" -RunDirectory $fixture 2>&1 | Out-String) -join ''
if($LASTEXITCODE -eq 0 -or $output -notmatch 'Changed program artifact: dual/player.exe'){throw "Tampered program was not rejected: $output"}
if(@(Get-ChildItem -LiteralPath $fixture -Directory -Filter 'capture-*').Count -ne 0){throw 'Rejected artifact launched a Player'}
[IO.File]::WriteAllText("$fixture/emitted-player.cpp",'not emitted source')
$output=@(& $pwsh -NoProfile -File "$PSScriptRoot/test-wire.ps1" -RunDirectory $fixture 2>&1 | Out-String) -join ''
if($LASTEXITCODE -eq 0 -or $output -notmatch 'Emitted source differs from build evidence'){throw "Tampered source was not rejected: $output"}
if(@(Get-ChildItem -LiteralPath $fixture -Directory -Filter 'wire-test-*').Count -ne 0){throw 'Rejected source compiled a test'}
"PASS tampered program and generated source rejected before execution; fixture=$fixture"
