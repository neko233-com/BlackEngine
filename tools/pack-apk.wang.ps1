# BlackEngine game APK packer. Builds a BE game's wasm bundle and packages it
# with a private Android host copy (temp only, never written into the repo).
param(
  [string]$Entry = "",
  [string]$Name = "blackengine-game",
  [string]$Package = "com.neko233.blackengine.game",
  [string]$Label = "BlackEngine Game",
  [string]$OutDir = ""
)

$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
$wangRepo = Join-Path $env:USERPROFILE "Desktop\Code\neko233-Projects\wang"
$wangExe = Join-Path $wangRepo "target\debug\wang.exe"
$jdk = Join-Path $env:LOCALAPPDATA "Programs\jdk-27"
$sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk"
$bt = Join-Path $sdk "build-tools\35.0.0"
if (-not (Test-Path -LiteralPath $wangExe)) { throw "wang.exe missing" }
if (-not (Test-Path -LiteralPath $jdk)) { throw "JDK 27 missing" }
if (-not $OutDir) { $OutDir = Join-Path $root "dist" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$work = Join-Path $env:TEMP "be-apk-$Name"
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item -ItemType Directory -Force -Path $work | Out-Null
$bundle = Join-Path $work "bundle"
$src = if ($Entry) { $Entry } else { (Join-Path $root "src\main.wang") }
& $wangExe build $src --target wasm -o $bundle 2>&1 | Out-String | Write-Output
if ($LASTEXITCODE -ne 0) { throw "wasm bundle failed" }

# Private Android host skeleton copied from the wang repo into temp only.
$hostDir = Join-Path $work "host"
New-Item -ItemType Directory -Force -Path $hostDir | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $hostDir "scripts") | Out-Null
Copy-Item -LiteralPath (Join-Path $wangRepo "scripts\build-apk.ps1") -Destination (Join-Path $hostDir "scripts") -Force
$apkScriptPath = Join-Path $hostDir "scripts\build-apk.ps1"
$apkScriptText = [IO.File]::ReadAllText($apkScriptPath).Replace('$ErrorActionPreference = "Stop"', '$ErrorActionPreference = "Continue"')
$apkScriptText = $apkScriptText.Replace('src\com\neko233\wang\playground\MainActivity.java', ('src\' + $Package.Replace('.', '\') + '\MainActivity.java'))
[IO.File]::WriteAllText($apkScriptPath, $apkScriptText)
Copy-Item -LiteralPath (Join-Path $wangRepo "mobile\android\playground") -Destination (Join-Path $hostDir "mobile\android\playground") -Recurse -Force
$manifest = Join-Path $hostDir "mobile\android\playground\AndroidManifest.xml"
$mtext = [IO.File]::ReadAllText($manifest)
$mtext = $mtext.Replace("com.neko233.wang.playground", $Package).Replace("Wang Playground", $Label)
[IO.File]::WriteAllText($manifest, $mtext)

$javaOld = Join-Path $hostDir "mobile\android\playground\src\com\neko233\wang\playground\MainActivity.java"
$javaDir = Join-Path $hostDir "mobile\android\playground\src"
$javaNewDir = Join-Path $javaDir ($Package.Replace('.', '\'))
New-Item -ItemType Directory -Force -Path $javaNewDir | Out-Null
$javaText = [IO.File]::ReadAllText($javaOld).Replace("com.neko233.wang.playground", $Package)
[IO.File]::WriteAllText((Join-Path $javaNewDir "MainActivity.java"), $javaText)
Remove-Item -LiteralPath (Join-Path $javaDir "com\neko233\wang\playground") -Recurse -Force

# Turn the generated playground page into a fullscreen game shell.
$indexPath = Join-Path $bundle "index.html"
$gameHtml = [IO.File]::ReadAllText($indexPath)
$gameCss = "<style>header,.panel:first-child,.toolbar{display:none!important}body{overflow:hidden}main{grid-template-columns:1fr!important;height:100vh!important;padding:8px!important}.panel-head{justify-content:center}pre{font-size:16px}</style>"
$gameHtml = $gameHtml.Replace("</head>", $gameCss + "</head>")
$gameHtml = $gameHtml.Replace("load();", "window.run = run; load().then(() => setTimeout(run, 3000));")
$gameHtml = $gameHtml.Replace("setStatus('runtime failed', 'failed');", "setStatus('runtime failed', 'failed'); append('LOAD FAIL: ' + error.message + '\n', true);")
[IO.File]::WriteAllText((Join-Path $bundle "game.html"), $gameHtml)

$javaHost = Join-Path $javaNewDir "MainActivity.java"
$javaHostText = [IO.File]::ReadAllText($javaHost).Replace("/playground/index.html", "/playground/game.html")
$javaHostText = $javaHostText.Replace("private final class LocalAssetClient", "private class LocalAssetClient")
$javaHostText = $javaHostText.Replace("webView.setWebViewClient(new LocalAssetClient());", 'webView.setWebViewClient(new LocalAssetClient() { @Override public void onPageFinished(WebView view, String url) { super.onPageFinished(view, url); view.evaluateJavascript("if (typeof window.run === ''function'') { setTimeout(run, 3000); }", null); } });')
[IO.File]::WriteAllText($javaHost, $javaHostText)

$assetDir = Join-Path $hostDir "mobile\android\playground\assets\playground"
New-Item -ItemType Directory -Force -Path $assetDir | Out-Null
foreach ($f in @("index.html","game.html","wang_wasm.wasm","bundle.json","wang.pack.json")) {
  Copy-Item -LiteralPath (Join-Path $bundle $f) -Destination $assetDir -Force
}

$apkOut = Join-Path $work "apk-out"
New-Item -ItemType Directory -Force -Path $apkOut | Out-Null
$script = Join-Path $hostDir "scripts\build-apk.ps1"
& powershell -NoProfile -ExecutionPolicy Bypass -Command "Add-Type -AssemblyName System.IO.Compression.FileSystem; & '$script' -Jdk '$jdk' -AndroidSdk '$sdk' -OutDir '$apkOut' -SkipAssets" 2>&1 | Out-String | Write-Output
$raw = Join-Path $apkOut "wang-playground.apk"
if (-not (Test-Path -LiteralPath $raw)) { throw "APK not produced" }

# targetSdk 35 requires STORED + aligned resources.arsc and re-signing.
$content = Join-Path $work "content"
New-Item -ItemType Directory -Force -Path $content | Out-Null
[IO.Compression.ZipFile]::ExtractToDirectory($raw, $content)
$stored = Join-Path $work "stored.apk"
& "$jdk\bin\jar.exe" -0cf $stored -C $content .
if ($LASTEXITCODE -ne 0) { throw "jar store failed" }
$aligned = Join-Path $work "aligned.apk"
& "$bt\zipalign.exe" -f -p 4 $stored $aligned
if ($LASTEXITCODE -ne 0) { throw "zipalign failed" }
$ks = Join-Path $hostDir "build\wang-debug.keystore"
$final = Join-Path $OutDir "$Name.apk"
$env:JAVA_HOME = $jdk
$env:PATH = "$jdk\bin;$env:PATH"
& "$bt\apksigner.bat" sign --ks $ks --ks-pass pass:android --key-pass pass:android --out $final $aligned 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { throw "apksigner failed" }
& "$bt\apksigner.bat" verify $final 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { throw "apksigner verify failed" }

$sha = (Get-FileHash -LiteralPath $final -Algorithm SHA256).Hash
"APK=$final"
"BYTES=$((Get-Item -LiteralPath $final).Length)"
"PACKAGE=$Package LABEL=$Label"
"SHA256=$sha"