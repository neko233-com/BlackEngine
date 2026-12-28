#requires -Version 7.7
# BE main workspace. -PmProject uses a disposable copy of the FlyPet3D PM fixture.
param([string]$PmProject)
$ErrorActionPreference='Stop'
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/editor/tools/resolve-compiler.ps1"
. "$engine/tools/resolve-gui.ps1"
. "$engine/scripts/bmp.ps1"
$wang=Resolve-EditorCompiler
$gui=Get-BeGuiRoot
$work=[IO.Directory]::CreateDirectory("$engine/build/window-$([guid]::NewGuid())").FullName
$project="$work/CDN Studio"
$old=$env:LOCALAPPDATA
$oldSigning=$env:BLACKENGINE_FEED_PEM
$oldWorkers=$env:BLACKENGINE_WORKERS_DIR
try {
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$work/profile").FullName
    if ($PmProject) {
        $project="$work/FlyPet3D"
        [void][IO.Directory]::CreateDirectory("$project/legacy/Editor")
        foreach ($file in 'blackengine.project.json','game.settings.json','player.settings.json','wang.toml','assets','src','PM') {
            $source=Get-Item -LiteralPath "$PmProject/$file" -Force
            if ($source.LinkType -or ($source.PSIsContainer -and (Get-ChildItem $source.FullName -Recurse -Force | Where-Object LinkType))) {throw 'Linked PM fixture input'}
            Copy-Item -LiteralPath $source.FullName -Destination $project -Recurse
        }
        [IO.File]::WriteAllText("$project/.pm-qa",'fixture')
        [IO.File]::WriteAllText("$project/legacy/Editor/production.tsv",'BEPROD1')
    } else {
        $null=& "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
        [void][IO.Directory]::CreateDirectory("$project/Editor")
        $env:BLACKENGINE_WORKERS_DIR="$work/workers"
        $env:BLACKENGINE_FEED_PEM="$work/qa.pem"
        $signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
        try {[IO.File]::WriteAllText($env:BLACKENGINE_FEED_PEM,$signer.ExportPkcs8PrivateKeyPem())}finally{$signer.Dispose()}
        Copy-Item "$engine/editor/examples/build-variants.json" "$project/Editor/"
        Copy-Item -Recurse "$engine/editor/examples/BuildConfigs" "$project/Editor/"
        Copy-Item "$engine/editor/examples/cdn/cdn.json" "$project/Editor/"
        $remote=[IO.Directory]::CreateDirectory("$project/.local-cdn-server/bundles").FullName
        [IO.File]::WriteAllText("$remote/main.assetbundle",'BEAB')
        $row=@{name='main';path='bundles/main.assetbundle';sha256=(Get-FileHash "$remote/main.assetbundle").Hash.ToLowerInvariant();size=4;files=@('atlas.bin')}
        @{format='be.remote-manifest/1';version=('a'*64);files=@{'atlas.bin'=@{size=1;sha256=('b'*64)}};bundles=@($row)} |
            ConvertTo-Json -Depth 6 | Set-Content "$remote/../manifest.json"
    }
    Push-Location "$engine/editor"
    try {
        $build=Invoke-BeBuildBin -Wang $wang -Entry tests/CdnUploadProbe.wang -Root "$engine/editor" -LockedEditor -RequireOwnership -OutDir "$work/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally {Pop-Location}
    $fonts=[IO.Directory]::CreateDirectory("$($build.Exe.DirectoryName)/fonts")
    Copy-Item -LiteralPath "$gui/fonts/private/NotoSansSC-Regular.ttf" -Destination $fonts.FullName
    $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $listener.Start();$port=$listener.LocalEndpoint.Port;$listener.Stop()
    $keys=@('cdn-upload','cdn-local','build-config','build-nodes','build-first','search-all','build-hot','build-workers','build-source','build-variant')
    if ($PmProject) {$port='pm';$keys=@('pm-board','pm-pin','pm-task')}
    Push-Location $project
    try {Invoke-BeProcess $build.Exe.FullName @($project,$engine,"$port") 120 -SlotWaitSeconds 30 -EditorShell}
    finally {Pop-Location}
    $shots=[IO.Directory]::CreateDirectory("$engine/build/shots")
    foreach ($key in $keys) {
        $bmp="$project/$key.bmp"
        $frame=Read-BeBmpInfo $bmp
        if ($frame.Width -ne 1920 -or $frame.Height -ne 1080 -or (Get-BeBmpSampleColors $frame 7) -lt 12) {throw 'Incomplete capture'}
        $png="$($shots.FullName)/editor-$key.png"
        if (!(Convert-BeBmpToPng $bmp $png)) {throw 'PNG conversion'}
        $png
    }
} finally {
    $env:LOCALAPPDATA=$old
    $env:BLACKENGINE_FEED_PEM=$oldSigning
    $env:BLACKENGINE_WORKERS_DIR=$oldWorkers
    [IO.Directory]::Delete($work,$true)
}
