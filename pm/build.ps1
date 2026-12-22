#requires -Version 7.7
param([string]$OutDir,[string]$WangExe)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
$wang=Get-Wang -WangExe $WangExe
if (!$OutDir) { $OutDir="$PSScriptRoot/../build/pm" }
elseif ([IO.Path]::Exists($OutDir)) { throw 'PM staging requires a new output directory' }
$out=[IO.Directory]::CreateDirectory($OutDir).FullName
$lease=New-BeRunCache
try {
    Push-Location -LiteralPath $PSScriptRoot
    try {
        Invoke-BeProcess $wang @('build-bin','src/main.wang','--backend','native','--no-plugins','-o',"$($lease.FullName)/out") 240
    } finally {Pop-Location}
    $html=[IO.File]::ReadAllText("$PSScriptRoot/ui/index.html")
    # Local ES modules use dependency injection. Inline their unchanged source
    # so a file:// report needs neither network imports nor a development server.
    $modules=foreach($module in 'model','patch','timeline','flows','collaboration','deliverables','controller'){
        $source=[IO.File]::ReadAllText("$PSScriptRoot/ui/$module.mjs")
        if($source -match '</script|(?m)^\s*import\s'){throw "Unexpected script terminator or import in $module"}
        $source
    }
    $html=$html.Replace('<!--pm.css-->',[IO.File]::ReadAllText("$PSScriptRoot/ui/pm.css"))
    $html=$html.Replace('<!--pm.modules-->',($modules -join [Environment]::NewLine))
    [IO.File]::WriteAllText("$out/pm.html",$html,[Text.UTF8Encoding]::new($false))
    if(Test-Path -LiteralPath "$PSScriptRoot/skills"){
        [void][IO.Directory]::CreateDirectory("$out/skills")
        foreach($skill in Get-ChildItem -LiteralPath "$PSScriptRoot/skills" -Directory){
            if($skill.LinkType -or $skill.Name -notmatch '^pm-[a-z]+$'){throw 'Unexpected skill folder'}
            [void][IO.Directory]::CreateDirectory("$out/skills/$($skill.Name)")
            Copy-Item -LiteralPath "$($skill.FullName)/SKILL.md" -Destination "$out/skills/$($skill.Name)/SKILL.md" -Force
        }
    }
    Copy-Item -LiteralPath "$($lease.FullName)/out/blackengine-PM.exe" -Destination "$out/blackengine-PM.exe" -Force
    "PM ready at $out/blackengine-PM.exe"
} finally { Close-BeRunCache $lease }
