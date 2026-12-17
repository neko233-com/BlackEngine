#requires -Version 7.5
# Read back actual packages, not just packer logs. -MuMu launches the already installed app.
param([Parameter(Mandatory)][string]$Project,[switch]$Installed,[switch]$MuMu,[string]$AssetGroup,
    [switch]$AppBundle,[string]$Bundletool,[string]$Jdk,[ValidatePattern('^[0-9a-fA-F]{64}$')][string]$SignerSha256)
$ErrorActionPreference='Stop'
if (!$IsWindows) { throw 'MSI readback requires Windows Installer' }
$engine=Split-Path $PSScriptRoot
$identity=& "$PSScriptRoot/player-identity.ps1" -Project $Project
$id=$identity.applicationId
$base="$engine/dist/projects/$id"
$projectInfo=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable
$sprites=$projectInfo.template -ceq 'demo2d'
$settings=& "$PSScriptRoot/read-game-settings.ps1" -Project $Project
if (!$AssetGroup -and $settings.palette -eq 1) { $AssetGroup='night' }
$plan=& "$PSScriptRoot/read-graph.ps1" -Graph "$Project/assets/game.graph.json" -AssetGroup $AssetGroup
$apk="$base/android/blackengine-game.apk"
$apple="$base/ios/BlackEngine-iOS.zip"
$msi="$base/windows/blackengine-player-$($identity.version)-windows-x64.msi"

function Archive-Text([string]$Path,[string]$Entry) {
    $zip=[IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $files=@($zip.Entries | Where-Object FullName -CEQ $Entry)
        if ($files.Count -ne 1 -or $files[0].Length -gt 65536) { throw "Invalid $Entry in $Path" }
        $reader=[IO.StreamReader]::new($files[0].Open(),[Text.UTF8Encoding]::new($false,$true))
        try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
    } finally { $zip.Dispose() }
}
function Assert-Equal($Actual,$Expected,$Field) {
    if ($null -eq $Actual -or ![string]::Equals([string]$Actual,[string]$Expected,[StringComparison]::Ordinal)) {
        throw "Mismatch: $Field"
    }
}
function Check-Identity($Path,$Entry) {
    $record=Archive-Text $Path $Entry | ConvertFrom-Json -AsHashtable -DateKind String
    $record=& "$PSScriptRoot/player-identity.ps1" -Identity $record
    foreach ($field in $identity.Keys) { Assert-Equal $record[$field] $identity[$field] "$Entry $field" }
}
Check-Identity $apk 'assets/player.identity.json'
if (!$AppBundle -and ($Bundletool -or $Jdk -or $SignerSha256)) { throw 'AAB verification options require -AppBundle' }
if ($AppBundle) {
    . "$PSScriptRoot/android/build-tooling/bundle.ps1"
    $embedded=Get-ChildItem "$env:ProgramFiles/Unity/Hub/Editor/*/Editor/Data/PlaybackEngines/AndroidPlayer" -Directory -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
    $jar=Resolve-Bundletool $Bundletool $embedded
    if (!$Jdk) { $Jdk=$embedded ? "$embedded/OpenJDK" : $env:JAVA_HOME }
    $java="$Jdk/bin/java.exe"
    $aab="$base/android/blackengine-game.aab"
    $initialDigest=(Get-FileHash -LiteralPath $aab).Hash
    Check-Identity $aab 'base/assets/player.identity.json'
    $signature=& $java "$PSScriptRoot/android/build-tooling/BundleCheck.java" $aab inspect
    if ($LASTEXITCODE -or $signature -isnot [string] -or $signature -cnotmatch '^SIGNER_SHA256=([a-f0-9]{64})$') { throw 'AAB signature verification failed' }
    $signer=$Matches[1]
    if ($SignerSha256 -and $signer -ne $SignerSha256) { throw 'Unexpected AAB signer' }
    $null=Test-BundleManifest $aab $java $jar $id $identity.build $identity.version
}
Check-Identity $apple 'player-identity.json'
if (!(Archive-Text $apple 'Player/SceneBuild.swift').Contains('static let applicationID = "' + $id + '"')) {
    throw 'iOS signature domain mismatch'
}
foreach ($file in 'UpdateSignature.swift','Feed.swift','BundleFeed.swift','Player.swift') {
    Assert-Equal (Archive-Text $apple "Player/$file") ([IO.File]::ReadAllText("$PSScriptRoot/ios/$file")) "iOS $file"
}
$spec=Archive-Text $apple 'project.yml'
$fields=@{PRODUCT_BUNDLE_IDENTIFIER=$id;MARKETING_VERSION=$identity.version;CURRENT_PROJECT_VERSION=$identity.build
    INFOPLIST_KEY_CFBundleDisplayName=$identity.title}
foreach ($field in $fields.Keys) {
    $lines=@($spec -split '\r?\n' | Where-Object { $_.TrimStart().StartsWith($field+':',[StringComparison]::Ordinal) })
    if ($lines.Count -ne 1) { throw "iOS setting count: $field" }
    $value=$lines[0].Split(':',2)[1].Trim() | ConvertFrom-Json -DateKind String
    Assert-Equal $value $fields[$field] "iOS $field"
}
$html=[IO.File]::ReadAllText("$base/web/index.html")
$tag=[regex]::Matches($html,'<canvas\s[^>]*>')
if ($tag.Count -ne 1) { throw 'Expected one WebGPU canvas' }
$web=@{'data-application-id'=$id;'data-app-version'=$identity.version;'data-app-build'=$identity.build
    'data-game'=(Get-FileHash "$base/web/gameplay.wasm").Hash.ToLowerInvariant()
    'data-base-scene'=(Get-FileHash "$base/web/base.bemesh").Hash.ToLowerInvariant()}
foreach ($key in $web.Keys) {
    $attr=[regex]::Matches($tag[0].Value,('\s'+$key+'="([^"]*)"'))
    if ($attr.Count -ne 1) { throw "Web attribute count: $key" }
    Assert-Equal $attr[0].Groups[1].Value $web[$key] "Web $key"
}
Assert-Equal ([Net.WebUtility]::HtmlDecode([regex]::Match($html,'<title>([^<]*)</title>').Groups[1].Value)) $identity.title 'Web title'
if (($tag[0].Value -cmatch '\sdata-sprites\b') -ne $sprites) { throw 'Wrong Web renderer' }

. "$PSScriptRoot/windows/identity.ps1"
$layout=Get-PlayerLayout $identity
$installer=New-Object -ComObject WindowsInstaller.Installer
$db=$installer.OpenDatabase($msi,0)
function Read-Value($Table,$Column,$Name) {
    $view=$db.OpenView("SELECT Value FROM $Table WHERE $Column = '$Name'")
    try {
        [void]$view.Execute()
        $row=$view.Fetch()
        if (!$row -or $view.Fetch()) { throw "Expected one MSI $Name" }
        return $row.StringData(1)
    } finally { [void]$view.Close() }
}
$product=Read-Value Property Property ProductCode
Assert-Equal ([guid](Read-Value Property Property UpgradeCode)) ([guid]$layout.Upgrade) 'MSI upgrade identity'
Assert-Equal (Read-Value Property Property ProductName) $layout.Display 'MSI display name'
Assert-Equal (Read-Value Property Property ProductVersion) $identity.version 'MSI version'
foreach ($field in 'Id','Version','Build') {
    Assert-Equal (Read-Value Registry Name $field) $layout[$field] "MSI $field"
}
if ($Installed) {
    if ($installer.ProductState($product) -ne 5) { throw 'The MSI is not installed' }
    $dest=Join-Path $env:LOCALAPPDATA $layout.Install
    $reg=Get-ItemProperty -LiteralPath ('HKCU:\'+$layout.Registry)
    foreach ($field in 'Id','Version','Build') { Assert-Equal $reg.$field $layout[$field] "Installed $field" }
    $link=Join-Path ([Environment]::GetFolderPath('Programs')) $layout.Link
    if (![IO.File]::Exists($link)) { throw 'Missing game shortcut' }
    $target=(New-Object -ComObject WScript.Shell).CreateShortcut($link).TargetPath
    Assert-Equal $target (Join-Path $dest 'BlackEnginePlayer.exe') 'Installed launch path'
    foreach ($f in 'BlackEnginePlayer.exe','update-bundle.ps1','update-player.ps1') {
        Assert-Equal (Get-FileHash -LiteralPath "$dest/$f").Hash (Get-FileHash -LiteralPath "$base/windows/$f").Hash "Installed $f"
    }
}
$verify="$PSScriptRoot/verify-player-texture.ps1"
$argsVerify=@{Project=$Project;Summary=$true;Installed=$Installed;AppBundle=$AppBundle}
$assets=[ordered]@{}
$assets.scene=& $verify -Scene $plan.Selected.scene -Tint $plan.Selected.rgb @argsVerify
$assets.texture=& $verify -Texture $plan.Selected.texture @argsVerify
if ($plan.Selected.audio) { $assets.audio=& $verify -Audio $plan.Selected.audio @argsVerify }
$device=$null
if ($MuMu) {
    $evidence="$engine/build/project-verify/$id/mumu"
    $null=& "$PSScriptRoot/android/verify-mumu.ps1" -Installed -Apk $apk -Package $id -Game -Sprites:$sprites -EvidenceDir $evidence -Label $identity.title -VersionName $identity.version -VersionCode $identity.build
    $report=Get-Content -LiteralPath "$evidence/report.json" -Raw | ConvertFrom-Json
    if (!$report.launchedInstalled -or $report.installedSha256 -ne (Get-FileHash $apk).Hash) { throw 'Installed Android digest differs' }
    $device=[ordered]@{android=$report.android;uid=$report.identity.uid;pid=$report.processId;readbacks=$report.readbacks}
}
$result=[ordered]@{format='be.project-verification/1';identity=$identity;group=$plan.Group;windowsInstalled=[bool]$Installed
    mumu=$device;iosDeviceVerified=$false;product=$product;assets=$assets
    sha256=[ordered]@{msi=(Get-FileHash $msi).Hash;apk=(Get-FileHash $apk).Hash;iosSource=(Get-FileHash $apple).Hash
        webModule=$web['data-game']}}
if ($AppBundle) {
    Assert-Equal (Get-FileHash -LiteralPath $aab).Hash $initialDigest 'AAB changed during verification'
    $result.sha256.aab=$initialDigest
    $result.aabSignerSha256=$signer
}
$result | ConvertTo-Json -Depth 6
