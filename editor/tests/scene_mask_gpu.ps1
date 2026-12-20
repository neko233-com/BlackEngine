#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/scene-mask-$([guid]::NewGuid().ToString('N'))").FullName
"Scene masks: $out"
Push-Location $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/SceneMaskGpu.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    [void][IO.Directory]::CreateDirectory("$out/bin/fonts")
    foreach ($file in 'NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf') {
        Copy-Item -LiteralPath "$guiRoot/fonts/private/$file" -Destination "$out/bin/fonts"
    }
    [void][IO.Directory]::CreateDirectory("$out/assets/models")
    foreach ($file in 'gameplay.scene.json','models/orbit.glb') {
        Copy-Item -LiteralPath "$root/../assets/$file" -Destination "$out/assets/$file"
    }
    & "$out/bin/BlackEngine-Editor.exe" $out | Tee-Object "$out/masks.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/masks.log" -Pattern '^PASS Scene masks' -Quiet)) {
        throw 'Scene mask probe failed'
    }
    Add-Type -AssemblyName System.Drawing
    $hashes=[ordered]@{}
    foreach ($file in Get-ChildItem -LiteralPath $out -Filter '*.bmp' -File) {
        $image=[Drawing.Bitmap]::new($file.FullName)
        try { $image.Save("$out/$($file.BaseName).png",[Drawing.Imaging.ImageFormat]::Png) }
        finally { $image.Dispose() }
        $hashes[$file.BaseName]=(Get-FileHash -LiteralPath $file.FullName).Hash
    }
    function Same([string]$Name,[string[]]$Copies) {
        foreach ($other in $Copies) {
            if (!$hashes[$Name] -or $hashes[$Name] -cne $hashes[$other]) { throw "WGL mismatch: $Name vs $other" }
        }
    }
    function Pixels([string]$Name) {
        $bytes=[IO.File]::ReadAllBytes("$out/$Name.bmp")
        $values=[int[]]::new(($bytes.Length-54)/4)
        [Buffer]::BlockCopy($bytes,54,$values,0,$bytes.Length-54)
        return ,$values
    }
    function Check-Rim([string]$Prefix,[string]$Base) {
        $before=Pixels ($Prefix+$Base)
        $after=Pixels ($Prefix+'group')
        $width=[BitConverter]::ToInt32([IO.File]::ReadAllBytes("$out/$($Prefix)group.bmp"),18)
        $cubes=$Base -eq 'pair'
        if ($cubes) { $empty=Pixels ($Prefix+'empty') }
        $left=0; $right=0
        for ($i=0;$i -lt $after.Length;++$i) {
            if ($before[$i] -eq $after[$i]) { continue }
            if (($after[$i] -band 0xffffff) -ne 0xffb13c) { throw "Unexpected $Prefix color change" }
            if ($cubes -and $before[$i] -ne $empty[$i]) { throw "$Prefix outline altered the interior or label" }
            if ($i%$width -lt 417) { ++$left } else { ++$right }
        }
        if ($left+$right -lt 100 -or ($cubes -and ($left -lt 200 -or $right -lt 200))) {
            throw "Missing $Prefix group outline"
        }
        "$Prefix exterior pixels: left=$left right=$right"
    }
    foreach ($prefix in 'ortho-','persp-') {
        Same ($prefix+'empty') @(($prefix+'hidden'),($prefix+'return'),($prefix+'gone'))
        Same ($prefix+'front') @(($prefix+'pass'),($prefix+'game'),($prefix+'occluded'))
        Same ($prefix+'back') @(($prefix+'neutral'),($prefix+'locked'))
        Same ($prefix+'pair') @(($prefix+'play'))
        Same ($prefix+'group') @(($prefix+'blocked'))
        Check-Rim $prefix pair
        $distinct='front','edited','back','empty' | ForEach-Object { $hashes[$prefix+$_] } | Sort-Object -Unique
        if ($distinct.Count -ne 4 -or !$hashes[$prefix+'edited']) { throw "Missing $prefix scene differences" }
    }
    Same glb @('glb-pass','glb-game')
    Check-Rim glb- base
    if (!$hashes['glb-hidden'] -or $hashes.glb -ceq $hashes['glb-hidden']) { throw 'GLB mask had no effect' }
    if ($hashes.Count -ne 38) { throw 'Incomplete frame set' }
    $hashes | ConvertTo-Json | Set-Content "$out/frames.json"
    "PASS 38 WGL Scene mask frames: $out"
} finally { Pop-Location }
