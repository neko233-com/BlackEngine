#requires -Version 7.5
# Independent copies only; no installation, signing credentials or original project modifications.
[CmdletBinding(DefaultParameterSetName='Identity')]
param([Parameter(ParameterSetName='Identity')][switch]$Installed,
      [Parameter(ParameterSetName='Modules',Mandatory)][ValidateSet('web','windows','android','ios')][string]$ModulePlayer)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
$cli="$PSScriptRoot/templates.ps1"
$resolve="$PSScriptRoot/player-identity.ps1"
$rejected=0
function Reject([scriptblock]$Action,[string]$Reason) {
    try { $null=& $Action } catch {
        if ($_.Exception.Message -notmatch $Reason) { throw }
        $script:rejected++
        return
    }
    throw "Unexpected success: $Reason"
}
if ($ModulePlayer) {
    . "$root/scripts/guard.ps1"
    . "$PSScriptRoot/player-boundary.ps1"
    $run=New-BeRunCache
    try {
        $out=$run.FullName
        $project="$out/Project"
        Copy-Item -LiteralPath "$root/examples/ModuleGarden" -Destination $project -Recurse
        $id=& $resolve -Project $project
        $target=$ModulePlayer.ToLowerInvariant()
        $set="$out/Modules"
        $report=& "$PSScriptRoot/be.ps1" modules build $project $set high $target | ConvertFrom-Json -DateKind String
        $null=Read-BePlayerModules $set $target $id.applicationId $id.version $id.build
        Reject { Read-BePlayerModules $set $target $id.applicationId $id.version ($id.build+1) } 'version or build'
        if ($target -eq 'web') {
            # A second build of the same sources can reuse its WBC. A changed
            # host build number must change the inventory, even on a cache hit.
            $file="$project/player.settings.json"
            $settings=Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -AsHashtable
            $settings.build++
            [IO.File]::WriteAllText($file,($settings | ConvertTo-Json -Compress))
            $web="$out/Site"
            $hit=$false
            $fresh=& "$PSScriptRoot/build-wanglib.ps1" -Source $project -Out $web -Platform web -StripLevel high -Action Build -CacheStatus ([ref]$hit) | ConvertFrom-Json
            if (!$hit -or $fresh.inventorySha256 -ceq $report.inventorySha256 -or $report.sha256 -cne $fresh.sha256 -or
                $fresh.build -ne $settings.build) { throw 'Build number was lost while reusing compiled WBC' }
            # An empty WebAssembly header exercises file identity only.
            $bytes=[byte[]](0,97,115,109,1,0,0,0)
            [IO.File]::WriteAllBytes("$web/gameplay.wasm",$bytes)
            $html='<canvas data-game="{0}" data-modules="{1}" data-application-id="{2}" data-app-version="{3}" data-app-build="{4}" width="1280"></canvas>' -f
                (Get-BeSha256File "$web/gameplay.wasm"),$fresh.inventorySha256,$id.applicationId,$id.version,$settings.build
            [IO.File]::WriteAllText("$web/index.html",$html)
            $null=Read-BePlayerModules $web $target $id.applicationId $id.version $settings.build -PublishedWeb
            $gate=& "$PSScriptRoot/be.ps1" modules check-update $set $web | ConvertFrom-Json
            if (!$gate.ok -or $gate.installed -or $gate.baseBuild -ne $id.build -or $gate.candidateBuild -ne $fresh.build -or
                $gate.baseInventory -cne $report.inventorySha256 -or $gate.candidateInventory -cne $fresh.inventorySha256) {
                throw 'Incorrect candidate build evidence'
            }
            [IO.File]::WriteAllText("$web/index.html",$html.Replace($fresh.inventorySha256,$report.inventorySha256))
            Reject { & "$PSScriptRoot/be.ps1" modules verify $web } 'Web module inventory mismatch'
            Reject { & "$PSScriptRoot/be.ps1" modules check-update $web $set } 'Web module inventory mismatch'
            [IO.File]::WriteAllText("$web/index.html",$html)
            [IO.File]::WriteAllBytes("$web/gameplay.wasm",[byte[]](0,97,115,109))
            Reject { & "$PSScriptRoot/be.ps1" modules check-update $set $web } 'Web gameplay.wasm mismatch'
        } elseif ($target -eq 'windows') {
            $probe=Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry "$root/tests/PlayerResourceProbe.wang" -OutDir "$out/probe" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -SlotWaitSeconds 30
            Push-Location $set
            try { $null=Invoke-BeProcess $probe.Exe.FullName @() 15 -SlotWaitSeconds 30 } finally { Pop-Location }
            Assert-BePublishedModules "$set/Probe.exe" $report
        } else {
            # Small ZIP records with no installable app or platform SDK.
            $formats=if ($target -eq 'ios') { 'zip' } else { 'apk','aab' }
            foreach ($format in $formats) {
                $prefix=switch ($format) { apk {'assets/'} aab {'base/assets/'} zip {''} }
                $folder=if ($format -eq 'zip') { 'Player/' } else { $prefix+'modules/' }
                $record=if ($format -eq 'zip') { 'player-identity.json' } else { $prefix+'player.identity.json' }
                foreach ($offset in 0,1) {
                    $dest="$out/fixture-$offset.$format"
                    $container=[IO.Compression.ZipFile]::Open($dest,'Create')
                    try {
                        $info=[ordered]@{applicationId=$id.applicationId;version=$id.version;build=$id.build+$offset;title=$id.title}
                        $stream=$container.CreateEntry($record).Open()
                        try { $stream.Write([Text.Encoding]::UTF8.GetBytes(($info | ConvertTo-Json -Compress))) } finally { $stream.Dispose() }
                        foreach ($name in 'gameplay.wanglib','gameplay.pack.json','modules.json') {
                            $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($container,"$set/$name",$folder+$name)
                        }
                    } finally { $container.Dispose() }
                    if ($offset) { Reject { & "$PSScriptRoot/be.ps1" modules verify $dest } 'package identity differs' }
                    else { Assert-BePublishedModules $dest $report }
                }
            }
        }
        "PASS $target modules, build=$($report.build) rejected=$rejected WBC=$($report.sha256.Substring(0,12))"
    } finally { Close-BeRunCache $run }
    return
}
$out=[IO.Directory]::CreateDirectory("$root/build/identity-tests/$([guid]::NewGuid().ToString('N'))").FullName
$a="$out/first"
$b="$out/second"
foreach ($path in $a,$b) {
    $null=& $cli -Action Create -Id demo2d -ScenePreset gameplay -Project $path
}
$old=& $resolve -Project $a
$other=& $resolve -Project $b
if ($old.applicationId -ceq $other.applicationId -or $old.version -cne '1.0.0' -or $old.build -ne 1) { throw 'Default project identity collision' }
$dir="$out/迁移 project"
[IO.Directory]::Move($a,$dir)
$game=Get-Content -Raw -LiteralPath "$dir/game.settings.json" | ConvertFrom-Json
$game.title='月下 "garden": & #1'
$game | ConvertTo-Json | Set-Content -LiteralPath "$dir/game.settings.json"
$moved=& $resolve -Project $dir
if ($moved.applicationId -cne $old.applicationId -or $moved.title -cne $game.title) { throw 'Move changed identity' }
$summary = & $cli -Project $dir -Action Info | ConvertFrom-Json
if ($summary.player.applicationId -cne $old.applicationId -or $summary.player.title -cne $game.title -or
    $summary.assets.texture -cne 'day' -or $summary.output -cne "dist/projects/$($old.applicationId)" -or
    $summary.presentation -cne 'sprites' -or [IO.Directory]::Exists("$dir/build")) { throw 'Read-only project inspection failed' }
$file="$dir/player.settings.json"
$source=[IO.File]::ReadAllText($file)
Reject { & $resolve -Project $dir -Initialize } 'already exists|已存在|exists'
if ($source -cne [IO.File]::ReadAllText($file)) { throw 'Re-initialization modified player settings' }
Reject { & $cli -Action Create -Id demo3d -Project "$out/invalid" -ApplicationId '../bad' } 'applicationId'
if ([IO.Path]::Exists("$out/invalid")) { throw 'Invalid project published' }
foreach ($invalid in 'UPPER.example.name','invalid','one.two','ok.bad.2d','a.b.c-','a.b.a_1','a.b..x','com.neko233.blackengine.game',
    'com.neko233.blackengine.player','android.bad.name','nul.bad.name','lpt1.bad.name','x.y.z/..','x.y.z ','a.b.你好',
    "a.b.c`n",("x.y."+('a'*33)),(('x.'*48)+'z')) {
    [IO.File]::WriteAllText($file,$source.Replace($old.applicationId,($invalid | ConvertTo-Json -Compress).Trim('"')))
    Reject { & $resolve -Project $dir } 'Invalid applicationId'
}
foreach ($version in '1.0','0.1.0','1.2.3.4','256.0.0','1.256.0','1.0.65536','01.0.0','1.01.0','1.0.01','1.2.3-beta','1.-1.1') {
    [IO.File]::WriteAllText($file,$source.Replace('1.0.0',$version))
    Reject { & $resolve -Project $dir } 'Invalid version'
}
foreach ($value in '0','10000','-1','"1"','1.5','true','null') {
    [IO.File]::WriteAllText($file,($source -replace '"build": 1',('"build": '+$value)))
    Reject { & $resolve -Project $dir } 'Invalid build|GetInt32'
}
foreach ($field in 'applicationId','APPLICATIONID','unknown','build','format','version','\u0062uild') {
    [IO.File]::WriteAllText($file,$source.Replace('{',('{"'+$field+'": "duplicate",')))
    Reject { & $resolve -Project $dir } 'Unexpected or duplicate'
}
[IO.File]::WriteAllText($file,$source.Replace('be.player/1','be.player/1\u0000'))
Reject { & $resolve -Project $dir } 'Expected be.player/1 fields'
[IO.File]::WriteAllText($file,$source.PadRight(4096))
if ((& $resolve -Project $dir).applicationId -cne $old.applicationId) { throw 'Valid 4096-byte file rejected' }
[IO.File]::WriteAllText($file,' ' * 4097)
Reject { & $resolve -Project $dir } 'oversize'
[IO.File]::Move($file,"$dir/saved.json")
Reject { & "$PSScriptRoot/player.ps1" ios -Project $dir -OutDir "$out/failed" } 'Missing player.settings.json'
if ([IO.Path]::Exists("$out/failed")) { throw 'Created output without valid identity' }
$null=New-Item -ItemType HardLink -Path $file -Target "$b/player.settings.json"
Reject { & $resolve -Project $dir } 'Linked'
[IO.File]::Delete($file)
$app=& $resolve -Initialize -Project $dir -ApplicationId org.example.moongarden
$new=Get-Content $file -Raw | ConvertFrom-Json
$new.version='255.255.65535'
$new.build=9999
$new|ConvertTo-Json|Set-Content $file
$checked=& $resolve -Project $dir
if ($checked.applicationId -cne $app.applicationId -or $checked.version -cne $new.version -or $checked.build -ne 9999) { throw 'Upper bound' }
. "$PSScriptRoot/wang.ps1"
$iosExport = 'passed'
$release = $env:BE_APPLE_EMBED_RELEASE
if (!$release) { $release = "$root/../wang/target/be-embed-release-1.0.0" }
if ($env:BE_WANG_EMBED_LIB -or $env:BE_APPLE_EMBED_RELEASE -or (Test-Path -LiteralPath "$release/be-embed-release.json")) {
    $null=& "$PSScriptRoot/player.ps1" ios -Project $dir -OutDir "$out/export" -Portrait
    $zip=[IO.Compression.ZipFile]::OpenRead("$out/export/BlackEngine-iOS.zip")
    try {
        foreach ($entry in "resolve-embed.ps1", "Embed/receipt.json", "Embed/iphoneos/libwang_embed.a", "Embed/iphonesimulator/libwang_embed.a") {
            if (!$zip.GetEntry($entry)) { throw "Missing platform payload $entry" }
        }
        $reader=[IO.StreamReader]::new($zip.GetEntry('project.yml').Open())
        try { $spec=$reader.ReadToEnd() } finally { $reader.Dispose() }
        if (!$spec.Contains('PRODUCT_BUNDLE_IDENTIFIER: "org.example.moongarden"') -or
            !$spec.Contains('MARKETING_VERSION: "255.255.65535"') -or !$spec.Contains('CURRENT_PROJECT_VERSION: "9999"') -or
            !$spec.Contains('UIInterfaceOrientationPortrait')) { throw 'iOS identity or orientation missing' }
        $title=[regex]::Match($spec,'INFOPLIST_KEY_CFBundleDisplayName: (.*)').Groups[1].Value|ConvertFrom-Json
        if (![string]::Equals($title,$game.title,[StringComparison]::Ordinal)) { throw 'Title mismatch' }
    } finally { $zip.Dispose() }
} else {
    $iosExport = 'skipped:wang-embed-simulator-lib-missing'
    Write-Host 'SKIP iOS zip export: wang-embed simulator library missing'
}
$game.title='$(PRODUCT_NAME)'
$game | ConvertTo-Json | Set-Content -LiteralPath "$dir/game.settings.json"
Reject { & "$PSScriptRoot/player.ps1" ios -Project $dir -OutDir "$out/rejected" } 'build setting substitutions'
if ($Installed) {
    $verify = "$PSScriptRoot/verify-project-build.ps1"
    Reject { & $verify -Project "$root/build/garden" -Installed } 'Mismatch: assets/player.identity.json version'
    $garden=& $verify -Project "$root/build/garden-v2" -Installed | ConvertFrom-Json
    $islands=& $verify -Project "$root/build/islands" -Installed | ConvertFrom-Json
    if ($garden.product -eq $islands.product -or $garden.identity.applicationId -eq $islands.identity.applicationId -or
        $garden.assets.texture.copies -ne 5 -or $islands.assets.texture.copies -ne 5) { throw 'Expected two complete independent builds' }
}
"PASS project identity: $rejected rejections; distinct projects, explicit migration, rename, iOS export=$iosExport. installed=$Installed; $out"
