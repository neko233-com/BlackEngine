# Native Mac Full ships the locked platform SDKs. They are release inputs,
# never committed runtime binaries or generated from the current Wang HEAD.
function Get-BeMacMobileInputs {
    foreach($name in Get-BeWindowsToolInputs){
        if($name -match '^(pm/|minigame/|web/|tools/demo-player/|tools/windows/(?!post-shader)|tools/android/(preview|tests)/|src/WindowsPlayer|assets/(?!branding/)|tools/preview-field-guide)' -or
           $name -match '(?i)probe|^tools/(android|apple)/build-embed\.ps1|^tools/android/verify-'){continue}
        $name
    }
    'tools/platform-runtime.ps1','platforms/runtime.lock.json','tools/player-host.ps1','tools/player-build.ps1','tools/platform-setup.ps1'
}
function Get-BeMobileArchives([string]$Root){
    $lock=Get-Content "$Root/platforms/runtime.lock.json" -Raw|ConvertFrom-Json -AsHashtable
    $pin=Get-Content "$Root/editor/wang-release.json" -Raw|ConvertFrom-Json -AsHashtable
    if($lock.commit -cne $pin.commit -or $lock.version -cne $pin.version -or $lock.headerSha256 -cne $pin.headerSha256){throw 'Stale mobile SDK lock'}
    foreach($target in 'android','ios'){
        $module=$lock.modules[$target]
        if($module.file -cne "blackengine-$target-wang-$($lock.version).zip"){throw 'Invalid mobile SDK name'}
        $module
    }
}
function Copy-BeMobileArchives([string]$Root,[string]$Dest){
    $v=(Get-Content "$Root/editor/wang-release.json" -Raw|ConvertFrom-Json).version
    foreach($module in Get-BeMobileArchives $Root){
        $file="$Root/dist/modules-$v/$($module.file)"
        if(![IO.File]::Exists($file)){throw 'Prepare the pinned archives with tools/pack-platform-runtime.ps1 before staging macOS Full'}
        Assert-BeRuntimeAsset $file $module
        Copy-BeDesktopFile $file "$Dest/sdk/mobile/$($module.file)"
        Assert-BeRuntimeAsset "$Dest/sdk/mobile/$($module.file)" $module
    }
    # Remove the optional device-test entry points from the installed template.
    $path="$Dest/tools/android/PlayerActivity.java"
    $text=[IO.File]::ReadAllText($path).Replace("`r`n","`n")
    $text=$text -creplace '(?s)        if \((?:getIntent\(\).getBooleanExtra\("beProbe", false\)|PlayerConfig.deviceProbe\(this\))\) \{.*?\n        \}\n',''
    $text=$text -creplace '(?s)particles = PlayerConfig.DEVELOPMENT \?\s*new ParticleProbe\(.*? :\s*new ParticleBatch\(\);','particles = new ParticleBatch();'
    $text=$text -creplace '(?m)^ +if \(PlayerConfig.DEVELOPMENT\)\n +\(\(ParticleProbe\)particles\).activated[^;]+;',''
    $text=$text -creplace '(?m)^ +else if \(PlayerConfig.PARTICLES && PlayerConfig.DEVELOPMENT && particleSample >= 0\)\n +ParticleProbe.step[^;]+;',''
    $text=$text -creplace '(?s)                if \(PlayerConfig.DEVELOPMENT\) \{\n                    buttonsChanged.*?\n                \}',''
    $text=$text -creplace '(?s)            if \(PlayerConfig.DEVELOPMENT\)\n                \(\(ParticleProbe\)particles\).present.*?;\n            else ', '            '
    if($text -cmatch 'IdentityProbe|ParticleProbe|PlayerConfig.deviceProbe'){throw 'Unexpected instrumentation in installed activity'}
    [IO.File]::WriteAllText($path,$text)
}
