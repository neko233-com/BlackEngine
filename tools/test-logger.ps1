#requires -Version 7.7
# Only creates local template projects, never invokes their entry points.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
$run=New-BeRunCache
try {
    $read="$PSScriptRoot/read-logger-settings.ps1"
    $defaults=& $read
    if ($defaults.mask -ne 14 -or $defaults.DebugConsole) { throw 'Wrong Logger defaults' }
    $path=Join-Path $run.FullName 'logger.settings.json'
    foreach ($mask in 0..15) {
        $record=[ordered]@{debug=[bool]($mask -band 1);info=[bool]($mask -band 2)
            warn=[bool]($mask -band 4);error=[bool]($mask -band 8);DebugConsole=$true}
        $record | ConvertTo-Json | Set-Content -LiteralPath $path
        $actual=& $read -Project $run.FullName
        if ($actual.mask -ne $mask -or !$actual.DebugConsole) { throw "Invalid logger mask $mask" }
    }
    foreach ($bad in '{"debug":1}','{"trace":true}','{"DebugConsole":"false"}','[]') {
        Set-Content -LiteralPath $path -Value $bad
        try { $null=& $read -Project $run.FullName } catch { continue }
        throw "Invalid settings were accepted: $bad"
    }
    foreach ($template in 'demo2d','demo3d') {
        $project=Join-Path $run.FullName $template
        $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project
        $config=& $read -Project $project
        if ($config.mask -ne 14 -or $config.DebugConsole -or
            (Get-FileHash "$project/src/Logger.wang").Hash -cne (Get-FileHash "$PSScriptRoot/../src/core/Logger.wang").Hash -or
            ![IO.File]::ReadAllText("$project/src/gameplay.wang").Contains('pub fn PlayerLogs(')) {
            throw "Incomplete Logger setup for $template"
        }
        # Isolate the logger contract from each renderer's reload eligibility.
        $fixture=[IO.Directory]::CreateDirectory("$project/build/log-schema").FullName
        Copy-Item -LiteralPath "$project/src/Logger.wang" -Destination $fixture
        'import "Logger.wang" as Logger;' | Set-Content -LiteralPath "$fixture/gameplay.wang"
        $null=& "$PSScriptRoot/reload-schema.ps1" -Source $fixture
        Add-Content -LiteralPath "$fixture/Logger.wang" -Value 'var unsafeReloadState: int64 = 0;'
        try { $null=& "$PSScriptRoot/reload-schema.ps1" -Source $fixture }
        catch { if ($_.Exception.Message -like '*Mutable reload global in Logger.wang*') { continue }; throw }
        throw "Modified Logger globals accepted by $template"
    }
    'PASS Logger settings, 16 masks, project templates and reload guards'
} finally { Close-BeRunCache $run }
