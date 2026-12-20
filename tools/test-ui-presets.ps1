#requires -Version 7.5
# Exercise only the standalone preset package and its offline RGB example.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/wang.ps1"
$wang = Get-Wang
$timer = [Diagnostics.Stopwatch]::StartNew()
$root = (Resolve-Path "$PSScriptRoot/../packages/ui-presets").Path
$run = New-BeRunCache
function Invoke-PresetTool([string]$Program,[string[]]$Arguments,[int]$Seconds) {
    Invoke-BeProcess $Program $Arguments $Seconds -SlotWaitSeconds 30 | ForEach-Object {
        if ($_ -match '\b[1-9]\d* (unsupported|skipped|failed)\b') {throw "Incomplete validation. $_"}
        $_
    }
}
try {
    Push-Location -LiteralPath $root
    try {
        $vm = Invoke-PresetTool $wang @('test','tests/Presets.test.wang') 120
        $native = Invoke-PresetTool $wang @('test','tests/Presets.test.wang','--native') 180
        if (($vm -join "`n") -notmatch 'result: ([1-9]\d*) passed') {throw 'Missing interpreter test count'}
        $passed = [int]$Matches[1]
        if (($native -join "`n") -notmatch "native: $passed passed") {throw 'Native test count mismatch'}
        foreach ($example in 'Generate','Preview') {
            $out = Join-Path $run.FullName $example
            $build = Invoke-BeBuildBin -Wang $wang -Entry (Join-Path $root "examples/$example.wang") -OutDir $out `
                -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180 -SlotWaitSeconds 30 -Root $root
            Push-Location -LiteralPath $out
            try {
                $result = Invoke-PresetTool $build.Exe.FullName @() 90
                if ($example -eq 'Generate') {
                    foreach ($file in 'art/items.png','art/terrain.png','audio/select.wav') {
                        $expected = Get-FileHash -LiteralPath "$root/assets/$file" -Algorithm SHA256
                        $actual = Get-FileHash -LiteralPath (Split-Path $file -Leaf) -Algorithm SHA256
                        if ($actual.Hash -ne $expected.Hash) {throw "Generated asset differs. $file"}
                    }
                } else {
                    $values = ($result -join " ").Trim() -split '\s+'
                    if ($values.Count -ne 6) {throw 'Expected marker counts and frame hash'}
                    $frameHash = $values[5]
                    if ($frameHash -ne '7494656280275933') {throw "Unexpected RGB frame hash. $frameHash"}
                    $shots = [IO.Directory]::CreateDirectory("$PSScriptRoot/../build/shots/ui-presets").FullName
                    Copy-Item -LiteralPath expedition.png -Destination $shots
                }
            } finally { Pop-Location }
        }
    } finally { Pop-Location }
    [ordered]@{scope='ui-presets';interpreter=$passed;native=$passed;assets=3;markers=[int]$values[0];
        scanned=@([int]$values[1],[int]$values[3]);visible=@([int]$values[2],[int]$values[4]);
        frameHash=$frameHash;png=(Join-Path $shots 'expedition.png');
        ms=$timer.ElapsedMilliseconds} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
