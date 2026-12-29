#requires -Version 7.7
# Compile a Wang gameplay entry for the wang-embed Web ABI (BE-GAME/1).
# Produces gameplay.wasm = verified Wang browser runtime + BEWANG-BUNDLE/1
# marker + compiled Wang source bundle, plus the JS host ABI adapter.
param(
    [Parameter(Mandatory)][string]$Wang,
    [Parameter(Mandatory)][string]$Entry,
    [Parameter(Mandatory)][string]$Stage,
    [switch]$Sprites,
    [switch]$ProjectGameplay,
    [switch]$MiniGame,
    [switch]$DebugConsole,
    [ValidateRange(0,15)][int]$LoggerMask=14,
    [ValidateRange(1,8192)][int]$Width=1920,
    [ValidateRange(1,8192)][int]$Height=1080,
    [ValidatePattern('\A[0-9a-f]{64}\z')][string]$ExpectedRuntimeSha256,
    [ValidatePattern('\A[0-9a-f]{64}\z')][string]$HotSchema
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. "$root/tools/wang.ps1"
Assert-BeWasmHost $Wang
$entryItem = Get-Item -LiteralPath $Entry -Force
if ($entryItem.PSIsContainer -or $entryItem.LinkType -or $entryItem.Length -lt 1 -or $entryItem.Length -gt 1048576) {
    throw 'Invalid Wang gameplay entry'
}
if (!(Test-Path -LiteralPath $Stage -PathType Container)) {
    throw "Stage directory missing: $Stage"
}
$work = Join-Path ([IO.Path]::GetTempPath()) ("be-game-wasm-" + [guid]::NewGuid().ToString('N'))
$savedImports=[Collections.Generic.List[object]]::new()
try {
    [void][IO.Directory]::CreateDirectory($work)
    $compileEntry = $entryItem.FullName
    # The Web source bundle has no package alias table. Bind the verified
    # Live2D sources in the private gameplay snapshot only. WBC keeps the
    # original import and its archive link.
    $webRoot=$entryItem.Directory.Parent.FullName
    $liveRoot="$webRoot/vendor/BlackEngine-Live2D"
    if(($ProjectGameplay -or $MiniGame) -and [IO.Directory]::Exists($liveRoot)){
        foreach($rel in 'wang.toml','src/Live2D.wang','src/Document.wang'){
            if((Get-BeSha256File "$liveRoot/$rel") -cne (Get-BeSha256File "$root/packages/BlackEngine-Live2D/$rel")){
                throw "Unverified staged Live2D file: $rel"
            }
        }
        foreach($file in Get-ChildItem -LiteralPath "$webRoot/src/project" -File -Filter '*.wang' -Recurse){
            $body=[IO.File]::ReadAllText($file.FullName)
            $relative=[IO.Path]::GetRelativePath($file.DirectoryName,"$liveRoot/src/Live2D.wang").Replace('\','/')
            $resolved=[regex]::Replace($body,'(?m)^([ \t]*)import[ \t]+live2d(?:[ \t]+as[ \t]+([A-Za-z_]\w*))?[ \t]*;',{
                param($hit)
                $alias=if($hit.Groups[2].Success){$hit.Groups[2].Value}else{'live2d'}
                $hit.Groups[1].Value+'import "'+$relative+'" as '+$alias+';'
            })
            if($body -cne $resolved){
                $savedImports.Add(@{path=$file.FullName;bytes=[IO.File]::ReadAllBytes($file.FullName);staged=$resolved})
                [IO.File]::WriteAllText($file.FullName,$resolved)
            }
        }
    }
    $apiFile = 'PlayerGeometry.wang'
    if (($ProjectGameplay -or $MiniGame) -and [IO.File]::Exists("$($entryItem.DirectoryName)/WebSession.wang")) {
        $apiFile='WebSession.wang'
    }
    function Add-GameLogs([string]$Body) {
        if ($apiFile -ne 'WebSession.wang' -or !([IO.File]::ReadAllText("$($entryItem.DirectoryName)/$apiFile").Contains('pub fn project_logs('))) { return $Body }
        # Never forward the historical prefix of a replayed input tape.
        $mask=if ($DebugConsole) { 15 } else { $LoggerMask }
        $count=if ($MiniGame) { 'protocol.DecodeTape().Len()' } else { '1' }
        $startup=@"
api.project_logs($mask);
    const session = api.project_create();
    Io.Print(api.project_logs($mask));
    Io.Println("BE-LOG-FRAME/1");
    const history = steps.Len() - $count;
"@
        $Body=$Body.Replace('const session = api.project_create();',$startup)
        $Body=$Body.Replace('const step = steps.Get(i);',"if (history > 0 && i == history) { api.project_logs($mask); }`n        const step = steps.Get(i);")
        return $Body.TrimEnd().TrimEnd('}')+"`n    Io.Print(api.project_logs($mask));`n}`n"
    }
    if ($ProjectGameplay) {
        if ($MiniGame) { throw 'ProjectGameplay and MiniGame are separate entry modes' }
        $projectSourceDir = $entryItem.DirectoryName
        Copy-Item -LiteralPath "$root/src/game/GameProtocol.wang" -Destination "$projectSourceDir/WebGameProtocol.wang" -Force
        $apiText = [IO.File]::ReadAllText($entryItem.FullName)
        $versioned = $apiText -cmatch '(?m)^[ \t]*pub\s+fn\s+project_frame_api\s*\('
        $idleSafe = $apiText -cmatch '(?m)^[ \t]*pub\s+fn\s+project_idle_cache_safe\s*\('
        $frameBody = if ($versioned) {
@'
    var i: int32 = 0;
    while (i < steps.Len()) {
        const step = steps.Get(i);
        api.project_frame(session, step.ticks, step.buttons);
        i += 1;
    }
    if (steps.Len() == 0) { api.project_frame(session, 0, 0); }
    const poses = protocol.ZeroPose();
    i = 0;
    while (i < 68) { poses.Set(i, api.project_frame_value(session, i)); i += 1; }
'@
        } else {
@'
    var i: int32 = 0;
    var poses = protocol.ZeroPose();
    while (i < steps.Len()) {
        const step = steps.Get(i);
        poses = api.project_frame(session, step.ticks, step.buttons);
        i += 1;
    }
    if (steps.Len() == 0) { poses = api.project_frame(session, 0, 0); }
'@
        }
        $spriteBody = ''
        if ($Sprites -and $versioned) {
            $spriteBody = @'
    const batchLen = api.project_sprites(session, 1920, 1080);
    var line = "BE-SPRITES/1 " + ToString(batchLen / 8);
    i = 0;
    while (i < batchLen) { line = line + " " + ToString(api.project_sprite_value(session, i)); i += 1; }
    Io.Println(line);
'@
        } elseif ($Sprites) {
            $spriteBody = @'
    const batch = api.project_sprites(session, 1920, 1080);
    var line = "BE-SPRITES/1 " + ToString(batch.Len() / 8);
    i = 0;
    while (i < batch.Len()) { line = line + " " + ToString(batch.Get(i)); i += 1; }
    Io.Println(line);
'@
        }
        $idleBody = if ($idleSafe) {
@'
    var idleSafe = "0";
    if (api.project_idle_cache_safe(session)) { idleSafe = "1"; }
    Io.Println("BE-IDLE-CACHE/1 " + idleSafe);
'@
        } else { '' }
        $body = @"
import "PlayerGeometry.wang" as api;
import "WebGameProtocol.wang" as protocol;
@Version("1")
fn main() {
    const input = protocol.ReadInput();
    const added: List<protocol.GameStep> = [new protocol.GameStep { ticks: input.ticks, buttons: input.buttons }];
    const steps = protocol.AppendFrameTape("be-game.tape", added);
    const session = api.project_create();
$frameBody
    Io.Println(protocol.PoseLine(poses));
$idleBody
$spriteBody
}
"@
        $body=Add-GameLogs $body
        $body=$body.Replace('PlayerGeometry.wang',$apiFile).Replace('session, 1920, 1080',"session, $Width, $Height")
        if(!$Sprites -and [IO.File]::ReadAllText("$projectSourceDir/$apiFile").Contains('pub fn project_hud_open(')){
            # Rebuild UI state during Web session replay. The upper bits of
            # a tape step carry a tap and never reach gameplay.frame.
            $view=@"
    var ticks=input.ticks%256;
    var click=input.ticks/256;
    if(input.ticks>1000000000000){
        Sys.FsWriteText("be-hud.date",ToString(input.ticks/2));
        ticks=0;click=0;
    }
    const seed=Json.AsString(Json.Get(Sys.FsReadText("be-hud.date"),"value")).ToI64();
    const hud=api.project_hud_open(seed/4);
    const extent=((seed%4*16384+$Width)*16384+$Height)*268435456;
    var commands="";
    const added: List<protocol.GameStep> = [new protocol.GameStep { ticks:ticks,buttons:input.buttons+click*256 }];
"@
            $body=$body.Replace('    const added: List<protocol.GameStep> = [new protocol.GameStep { ticks: input.ticks, buttons: input.buttons }];',$view)
            $body=$body.Replace('step.ticks, step.buttons);',@'
step.ticks, step.buttons%256);
        if(step.buttons>=256 || i+1==steps.Len()){
            commands=api.project_hud(session,hud,extent+step.buttons/256);
        }
'@)
            if($idleBody){$body=$body.Replace($idleBody,'')}
            $body=$body.Replace('Io.Println(protocol.PoseLine(poses));',@"
Io.Println(protocol.PoseLine(poses));
    Io.Println("BE-HUD/1 $Width $Height");
    Io.Println(commands);
    Io.Println("BE-HUD-END");
"@)
        }
        [IO.File]::WriteAllText("$projectSourceDir/WangWasmEntry.wang", $body)
        Push-Location $projectSourceDir
        try {
            $log = & $Wang build 'WangWasmEntry.wang' '--strip-editor' '--target' 'wasm' '--mode' 'app' '-o' $work 2>&1
            if ($LASTEXITCODE -ne 0) { throw "Wang project wasm build failed: $($log -join ' ')" }
        } finally { Pop-Location }
    } elseif ($MiniGame) {
        Copy-Item -LiteralPath "$root/src/game/GameProtocol.wang" -Destination "$Stage/protocol.wang" -Force
        $apiText = [IO.File]::ReadAllText($entryItem.FullName)
        $body = @'
import "PlayerGeometry.wang" as api;
import "../protocol.wang" as protocol;
@Version("1")
fn main() {
    const steps = protocol.AppendTape("be-game.tape", protocol.DecodeTape());
    const session = api.project_create();
    var i: int32 = 0;
    while (i < steps.Len()) {
        const step = steps.Get(i);
        api.project_frame(session, step.ticks, step.buttons);
        i += 1;
    }
    if (steps.Len() == 0) { api.project_frame(session, 0, 0); }
    const poses = protocol.ZeroPose();
    i = 0;
    while (i < 68) { poses.Set(i, api.project_frame_value(session, i)); i += 1; }
    Io.Println(protocol.PoseLine(poses));
    const batchLen = api.project_sprites(session, 1920, 1080);
    var line = "BE-SPRITES/1 " + ToString(batchLen / 8);
    i = 0;
    while (i < batchLen) { line = line + " " + ToString(api.project_sprite_value(session, i)); i += 1; }
    Io.Println(line);
}
'@
        $body=Add-GameLogs $body
        $body=$body.Replace('PlayerGeometry.wang',$apiFile).Replace('session, 1920, 1080',"session, $Width, $Height")
        [IO.File]::WriteAllText("$Stage/src/WangWasmEntry.wang", $body)
        Push-Location $Stage
        try {
            $log = & $Wang build 'src/WangWasmEntry.wang' '--strip-editor' '--target' 'wasm' '--mode' 'app' '-o' $work 2>&1
            if ($LASTEXITCODE -ne 0) { throw "Wang mini-game wasm build failed: $($log -join ' ')" }
        } finally { Pop-Location }
    } else {
        $log = & $Wang build $compileEntry '--strip-editor' '--target' 'wasm' '--mode' 'app' '-o' $work 2>&1
        if ($LASTEXITCODE -ne 0) { throw "Wang wasm gameplay build failed: $($log -join ' ')" }
    }
    $runtimePath = Join-Path $work 'wang_wasm.wasm'
    $bundlePath = Join-Path $work 'bundle.json'
    if (!(Test-Path -LiteralPath $runtimePath -PathType Leaf) -or !(Test-Path -LiteralPath $bundlePath -PathType Leaf)) {
        throw 'Wang wasm build missing wang_wasm.wasm or bundle.json'
    }
    $runtime = [IO.File]::ReadAllBytes($runtimePath)
    if ($ExpectedRuntimeSha256 -and [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($runtime)) -cne $ExpectedRuntimeSha256) {
        throw 'The gameplay compiler output differs from the reviewed Web SDK'
    }
    if ($runtime.Length -lt 8 -or $runtime[0] -ne 0 -or $runtime[1] -ne 97 -or $runtime[2] -ne 115 -or $runtime[3] -ne 109) {
        throw 'Runtime is not WebAssembly'
    }
    $bundle = [IO.File]::ReadAllBytes($bundlePath)
    $marker = [Text.Encoding]::UTF8.GetBytes("`nBEWANG-BUNDLE/1`n")
    $combined = [byte[]]::new($runtime.Length + $marker.Length + $bundle.Length)
    [Buffer]::BlockCopy($runtime, 0, $combined, 0, $runtime.Length)
    [Buffer]::BlockCopy($marker, 0, $combined, $runtime.Length, $marker.Length)
    [Buffer]::BlockCopy($bundle, 0, $combined, $runtime.Length + $marker.Length, $bundle.Length)
    $dest = Join-Path $Stage 'gameplay.wasm'
    $temp = "$dest.$([guid]::NewGuid().ToString('N')).tmp"
    [IO.File]::WriteAllBytes($temp, $combined)
    [IO.File]::Move($temp, $dest, $true)
    if (![IO.File]::Exists("$Stage/logger.mjs")) { Copy-Item -LiteralPath "$PSScriptRoot/logger.mjs" -Destination $Stage }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'gameplay.mjs') -Destination (Join-Path $Stage 'gameplay.mjs') -Force
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'game.mjs') -Destination (Join-Path $Stage 'game.mjs') -Force
    if ($MiniGame) {
        $gen = @(node "$root/minigame/package-gameplay.mjs" $Stage $LoggerMask ([int]$DebugConsole.IsPresent) 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "Mini-game gameplay.js generation failed: $($gen -join ' ')" }
    }
    $meta = Get-Content -Raw -LiteralPath (Join-Path $work 'wang.pack.json') | ConvertFrom-Json
    if ($meta.target -cne 'wasm') { throw 'Unexpected wang pack target' }
    [ordered]@{
        ok = $true
        target = 'wang-embed-wasm/1'
        abi = 'BE-GAME/1'
        wasmBytes = $combined.Length
        bundleBytes = $bundle.Length
        glueSha256 = (Get-FileHash -LiteralPath (Join-Path $Stage 'gameplay.mjs') -Algorithm SHA256).Hash.ToLowerInvariant()
        sprites = [bool]$Sprites
        miniGame = [bool]$MiniGame
        projectGameplay = [bool]$ProjectGameplay
    } | ConvertTo-Json -Compress
} finally {
    foreach($snapshot in $savedImports){
        if([IO.File]::Exists($snapshot.path) -and [IO.File]::ReadAllText($snapshot.path) -ceq $snapshot.staged){
            [IO.File]::WriteAllBytes($snapshot.path,$snapshot.bytes)
        }
    }
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
