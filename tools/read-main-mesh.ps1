#requires -Version 7.5
# Extra BE2 only for builds starting in another group. Return one immutable
# byte snapshot to the packer; do not reopen the file after validation.
param([string]$BaseScene,[string]$MainScene)
$ErrorActionPreference='Stop'
if (!$BaseScene -or ![IO.Path]::IsPathFullyQualified($MainScene)) { throw 'MainScene requires BaseScene and an absolute .bemesh file' }
$file = Get-Item -LiteralPath $MainScene -Force
if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Extension -ne '.bemesh' -or
    $file.Length -lt 216 -or $file.Length -gt 138674680) { throw 'Invalid project main scene' }
$data = [IO.File]::ReadAllBytes($file.FullName)
$null = & "$PSScriptRoot/update-player.ps1" -Scene -ValidatePayload $data
return ,$data
