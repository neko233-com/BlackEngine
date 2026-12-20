#requires -Version 7.7
# Use real Build Settings commands on disposable projects; no browser/server.
param([switch]$Mobile,[string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..")
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$mode=$Mobile ? 'mobile' : 'browser'
$pass=$Mobile ? 'Mobile target PASS' : 'Browser target PASS'
$out=[IO.Directory]::CreateDirectory("$root/build/$mode-ui-$([guid]::NewGuid().ToString('N'))").FullName
"$mode target evidence: $out"
function SourceHashes($project) {
    Get-ChildItem -LiteralPath $project -Recurse -File -Force | Sort-Object FullName | ForEach-Object {
        $rel=[IO.Path]::GetRelativePath($project,$_.FullName).Replace('\','/')
        if (!$rel.StartsWith('build/') -and $rel -cne 'assets/post.json') {
            "$rel $((Get-FileHash -LiteralPath $_.FullName).Hash)"
        }
    }
}
$previous=$env:LOCALAPPDATA
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/DamageUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    Add-Type -AssemblyName System.Drawing
    foreach ($demo in 'demo2d','demo3d') {
        $dir=[IO.Directory]::CreateDirectory("$out/$demo").FullName
        $project="$dir/网页 QA"
        if ($demo -eq 'demo2d') { & "$Engine/tools/new-damage-game.ps1" -Project $project }
        else { & "$Engine/tools/templates.ps1" -Action Create -Id $demo -ScenePreset gameplay -Project $project }
        [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
        $before=@(SourceHashes $project)
        & "$out/bin/BlackEngine-Editor.exe" $project $Engine $dir $mode | Tee-Object -FilePath "$dir/ui.log" | Out-Host
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$dir/ui.log" -SimpleMatch $pass)) {
            throw "Native $mode build failed: $dir"
        }
        if (Compare-Object $before @(SourceHashes $project)) { throw 'Unexpected project changes' }
        if ($Mobile) {
            $shots=@()
            foreach ($target in 'apk','aab','ios') {
                $shots+=$target,"$target-done"
                $folders=@(Get-ChildItem -LiteralPath "$project/build" -Directory -Filter "$target-*")
                if ($folders.Count -ne 1 -or $folders[0].Name -cnotmatch "^$target-[0-9a-f]{32}$") { throw "Missing isolated $target output" }
                $entry=$target -eq 'ios' ? 'BlackEngine-iOS.zip' : "blackengine-game.$target"
                $path=Join-Path $folders[0].FullName $entry
                $hash=(Get-FileHash -LiteralPath $path).Hash
                if (!(Select-String -LiteralPath "$dir/ui.log" -SimpleMatch $hash)) { throw "Unverified file $entry" }
                $zip=[IO.Compression.ZipFile]::OpenRead($path)
                try {
                    $shader=@{ios='Player/Post.metal';apk='assets/post.frag';aab='base/assets/post.frag'}[$target]
                    if (!$zip.GetEntry($shader)) { throw "Missing post shader in $entry" }
                } finally { $zip.Dispose() }
            }
            if (Get-ChildItem -LiteralPath "$project/build" -Directory -Force -Filter '.be-*') { throw 'Staging folder left over' }
        } else {
            $shots="web","web-done"
            $web=@(Get-ChildItem -LiteralPath "$project/build" -Directory -Filter 'web-*')
            if ($web.Count -ne 1 -or $web[0].Name -cnotmatch '^web-[0-9a-f]{32}$') { throw 'Expected one isolated Web build' }
            $path=$web[0].FullName
            $html=[IO.File]::ReadAllText("$path/index.html")
            $canvas=[regex]::Match($html,'<canvas [^>]*>').Value
            if ($canvas -cnotmatch "data-post='([^']+)'" -or $canvas.Contains(' data-sprites ') -ne ($demo -eq 'demo2d')) {
                throw 'Wrong Web player type or missing volume'
            }
            $volume=$Matches[1] | ConvertFrom-Json
            if (!$volume.enabled -or !$volume.tonemap -or $volume.bloom_strength -ne 96) { throw 'Missing Cinema settings' }
            foreach ($file in 'post.mjs','player.mjs','gameplay.wasm','base.bemesh') {
                if (!(Test-Path -LiteralPath "$path/$file" -PathType Leaf)) { throw "Missing Web artifact: $file" }
            }
        }
        foreach ($shot in $shots) {
        $bmp=[Drawing.Bitmap]::new("$dir/$shot.bmp")
        try {
            if ($bmp.Width -ne 1920 -or $bmp.Height -ne 1080) { throw 'Expected native Full HD' }
            $bmp.Save("$dir/$shot.png",[Drawing.Imaging.ImageFormat]::Png)
        } finally { $bmp.Dispose() }
        }
    }
} finally { Pop-Location; $env:LOCALAPPDATA=$previous }
