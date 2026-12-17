#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'Editor: only Windows x64 has a tested Wang GPU host'
}
. "$PSScriptRoot/../scripts/guard.ps1"
if (!(Test-Path -LiteralPath "$PSScriptRoot/../packages/wang-gui/wang.toml" -PathType Leaf)) {
    throw '[blocked] Missing private Wang GUI package in BlackEngine/packages/wang-gui. No download or fallback is performed.'
}
if (!$Wang) { $Wang=Get-Wang }
$Wang=(Get-Item -LiteralPath $Wang).FullName
$run=New-BeRunCache
Push-Location -LiteralPath $PSScriptRoot
try {
    Invoke-BeProcess $Wang @('check','src/main.wang') 120
    $out=[IO.Directory]::CreateDirectory("$($run.FullName)/release")
    & "$PSScriptRoot/tools/native-editor.ps1" -Wang $Wang -OutDir $out.FullName
    $file=Join-Path $out.FullName 'BlackEngine-Editor.exe'
    $dir=[IO.Directory]::CreateDirectory("$PSScriptRoot/dist")
    $fonts=[IO.Directory]::CreateDirectory("$dir/fonts")
    foreach ($family in 'Sans','Serif') {
        foreach($name in "Noto${family}SC-Regular.ttf","OFL-Noto${family}SC.txt") {
            $source="$PSScriptRoot/../packages/wang-gui/fonts/private/$name"
            $target=Join-Path $fonts.FullName $name
            # Do not overwrite active GDI font files for an identical build.
            if ([IO.File]::Exists($target) -and (Get-FileHash -LiteralPath $target).Hash -eq (Get-FileHash -LiteralPath $source).Hash) {continue}
            Copy-Item -LiteralPath $source -Destination "$out/$name"
            [IO.File]::Move("$out/$name",$target,$true)
        }
    }
    [IO.File]::Move($file,"$dir/BlackEngine-Editor.exe",$true)
    $hash=(Get-FileHash -LiteralPath "$dir/BlackEngine-Editor.exe").Hash.ToLowerInvariant()
    "$hash  BlackEngine-Editor.exe" | Set-Content -LiteralPath "$dir/SHA256SUMS.txt" -Encoding ascii
    "BlackEngine Editor: $dir/BlackEngine-Editor.exe  SHA256=$hash"
} finally { Pop-Location; Close-BeRunCache $run }
