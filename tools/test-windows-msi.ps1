#requires -Version 7.7
# Compile and decompile a real MSI from the generated WiX authoring using the
# locally resolved WiX 5/7 compiler. Uses a disposable dummy payload only;
# never builds or installs a release.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$root/scripts/windows-release.ps1"
$wix=Find-BeWixCompiler $root
if(!$wix){ throw 'No WiX compiler found (requires WiX 5 or 7).' }
$versionLine="$(Invoke-BeProcess $wix @('--version') 30)"
if($versionLine -notmatch '^(5|7)\.'){ throw "Unsupported WiX version: $versionLine" }
$plan=Get-BeWindowsReleasePlan -Version '0.4.0' -Msi
$run=New-BeRunCache
try{
    $stage=Join-Path $run.FullName 'stage'
    [void][IO.Directory]::CreateDirectory($stage)
    foreach($rel in $plan.required){
        $file=Join-Path $stage $rel
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
        [IO.File]::WriteAllText($file,('fixture '+$rel))
    }
    Copy-Item -LiteralPath "$root/assets/branding/default/app.ico" -Destination (Join-Path $stage 'assets/branding/default/app.ico') -Force
    $output=Join-Path $run.FullName 'tools.msi'
    Publish-BeWindowsMsi $plan $plan.required $stage $output $wix | Out-Null
    if(![IO.File]::Exists($output) -or (Get-Item -LiteralPath $output).Length -le 0){ throw 'MSI output missing' }
    [ordered]@{ok=$true;wix=$versionLine;file=$output;files=$plan.required.Count;bytes=(Get-Item -LiteralPath $output).Length;
        verified='decompiled+payload hashes'}|ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
