#requires -Version 7.5
# Package each variant, then drive the shipped EXE's own hidden HWND. No MSI
# installation, synthetic desktop input, preview player or test-only shader.
param(
    [ValidateSet('both','demo2d','demo3d')][string]$Template='both',
    [ValidateSet('all','wgl','d3d12')][string]$GraphicsBackend='all'
)
$ErrorActionPreference='Stop'
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Windows x64 hardware player required' }
$null=Get-Command node -CommandType Application
. "$PSScriptRoot/renderer-probe.ps1"
. "$PSScriptRoot/read-frame.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
$run=[IO.Directory]::CreateDirectory("$root/build/post-volume/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Post evidence=$run"
$frameWidth,$frameHeight=960,540
$game=$true
$volume=[ordered]@{
    format='be.post/1'; enabled=$true; brightness=13; contrast=272; saturation=181
    vignette_strength=144; vignette_radius=83; bloom_threshold=122; bloom_strength=117; tonemap=$true
}

function Read-Player([string]$dir,[string]$backend,[string]$id) {
    $exe="$dir/windows/BlackEnginePlayer.exe"
    $msi=@(Get-ChildItem -LiteralPath "$dir/windows" -File -Filter '*.msi')
    if ($msi.Count -ne 1) { throw "Missing or ambiguous MSI: $dir" }
    $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.WindowStyle='Hidden'
    $start.WorkingDirectory=$dir
    $start.Environment['LOCALAPPDATA']=[IO.Directory]::CreateDirectory("$dir/profile").FullName
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    try {
        $initial=Read-Frame initial 0 -Png
        [IO.File]::WriteAllBytes("$dir/initial.bgra",$frame)
        if ((Read-Frame focus 65) -cne $initial) { throw 'Focus alone changed initial frame' }
        $null=Read-Frame right -VirtualKey 68 -Press
        $null=Read-Frame tick8 -ElapsedNs 133333334
        $null=Read-Frame tick16 -ElapsedNs 133333334
        $moved=Read-Frame tick24 -ElapsedNs 133333334 -Png
        [IO.File]::WriteAllBytes("$dir/tick24.bgra",$frame)
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(5000) -or $proc.ExitCode) { throw "Player failed to exit: $dir" }
        $playerLog=$trace.GetAwaiter().GetResult()
        $renderer=Get-PlayerRenderer $playerLog $backend
        Get-GameTrace 0
    } finally {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $trace.GetAwaiter().GetResult() | Set-Content -LiteralPath "$dir/renderer.txt"
        $proc.Dispose()
    }
    $expectedX=$id -eq 'demo2d' ? 82.4 : 1.92
    if ($initial -ceq $moved -or [Math]::Abs($states.tick24.x-$expectedX) -gt 0.001) {
        throw "Missing movement after 24 ticks: $dir"
    }
    $metrics | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$dir/frames.json"
    [ordered]@{
        adapter=$renderer.Adapter; exe=(Get-FileHash -LiteralPath $exe).Hash
        msi=(Get-FileHash -LiteralPath $msi[0].FullName).Hash
        frames=@($metrics.sha256); states=($metrics.state | ConvertTo-Json -Compress)
    }
}

# Independent double-precision reference over *all* displayed RGB pixels.
# Work in the native bottom-up BGRA order; blur and radial falloff are
# symmetric about the horizontal axis. Neither backend's alpha is displayed.
function Compare-Post([string]$folder) {
    $json=@'
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
const [root, width, height] = process.argv.slice(2);
const w=Number(width), h=Number(height), n=w*h;
const read=(mode,file)=>readFileSync(join(root,mode,file));
const p=JSON.parse(read('enabled','post.json').toString('utf8'));
const clamp=(v,hi)=>Math.max(0,Math.min(v,hi));
const luma=(b,g,r)=>(19*b+183*g+54*r)/256;
const r2=(p.vignette_radius/256)**2;
const results=[];
for (const tag of ['initial','tick24']) {
    const src=read('missing',tag+'.bgra'), dst=read('enabled',tag+'.bgra');
    if (src.length!==4*n || dst.length!==4*n) throw Error('Incomplete image: '+tag);
    const bright=new Uint8Array(n);
    let brightPixels=0, changed=0, sum=0, peak=0;
    for (let j=0;j<n;j++) {
        const i=4*j;
        if (luma(src[i],src[i+1],src[i+2])>p.bloom_threshold) {
            bright[j]=1;
            brightPixels++;
        }
    }
    const rgb=[0,0,0];
    for (let y=0;y<h;y++) for (let x=0;x<w;x++) {
        const i=4*(y*w+x);
        rgb.fill(0);
        for (let dy=-2;dy<=2;dy++) for (let dx=-2;dx<=2;dx++) {
            const j=clamp(y+dy,h-1)*w+clamp(x+dx,w-1);
            if (!bright[j]) continue;
            const weight=(3-Math.abs(dx))*(3-Math.abs(dy));
            for (let c=0;c<3;c++) rgb[c]+=src[4*j+c]*weight;
        }
        for (let c=0;c<3;c++) {
            let v=Math.min(255,src[i+c]+rgb[c]*p.bloom_strength/(81*256));
            if (p.tonemap) v=v*255/(v+255);
            rgb[c]=clamp((v-128)*p.contrast/256+128+p.brightness,255);
        }
        const grey=luma(rgb[0],rgb[1],rgb[2]);
        const d2=((2*x+1-w)**2+(2*y+1-h)**2)/(w*w+h*h);
        const factor=1-clamp((d2-r2)/(1-r2),1)*p.vignette_strength/256;
        let different=false;
        for (let c=0;c<3;c++) {
            const expected=Math.round((grey+(rgb[c]-grey)*p.saturation/256)*factor);
            const error=Math.abs(dst[i+c]-expected);
            if (!(error<=1)) throw Error(tag+' at '+x+','+y+' BGR['+c+']: expected '+expected+', got '+dst[i+c]);
            peak=Math.max(peak,error);
            sum+=error;
            if (Math.abs(dst[i+c]-src[i+c])>4) different=true;
        }
        if (different) changed++;
    }
    if (!brightPixels || brightPixels===n || changed<n/4) throw Error('Insufficient post coverage: '+tag);
    results.push({tag,pixels:n,brightPixels,changedOver4:changed,meanAbsRGB:sum/(n*3),maxChannel:peak});
}
console.log(JSON.stringify(results));
'@ | & node --input-type=module - $folder $frameWidth $frameHeight
    if ($LASTEXITCODE -or !$json) { throw "Post reference failed: $folder" }
    $json | ConvertFrom-Json
}

$results=foreach ($id in 'demo2d','demo3d') {
    if ($Template -notin 'both',$id) { continue }
    foreach ($backend in 'wgl','d3d12') {
        if ($GraphicsBackend -notin 'all',$backend) { continue }
        $folder=[IO.Directory]::CreateDirectory("$run/$id-$backend").FullName
        $project="$folder/game"
        $meta=& "$root/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project | ConvertFrom-Json
        $asset="$project/assets/post.json"
        if ($meta.template -cne $id -or $meta.gameplay -cne 'src/gameplay.wang' -or (Test-Path -LiteralPath $asset)) {
            throw 'Expected a fresh gameplay template without a post asset'
        }
        $variants=[ordered]@{}
        foreach ($mode in 'missing','enabled','disabled') {
            $dir=[IO.Directory]::CreateDirectory("$folder/$mode").FullName
            if ($mode -ne 'missing') {
                $volume.enabled=$mode -eq 'enabled'
                $volume | ConvertTo-Json | Set-Content -LiteralPath $asset -Encoding utf8NoBOM
                Copy-Item -LiteralPath $asset -Destination $dir
            }
            Write-Host "Packaging $id $backend $mode"
            & "$root/tools/player.ps1" windows -Project $project -GraphicsBackend $backend -OutDir "$dir/windows" *> "$dir/build.log"
            $variants[$mode]=Read-Player $dir $backend $id
        }
        foreach ($mode in 'enabled','disabled') {
            if ($variants[$mode].states -cne $variants.missing.states -or $variants[$mode].adapter -cne $variants.missing.adapter) {
                throw "Gameplay trace or graphics adapter changed: $folder/$mode"
            }
        }
        if (($variants.disabled.frames -join ',') -cne ($variants.missing.frames -join ',')) {
            throw "Disabled post changed native readback: $folder"
        }
        $rgb=@(Compare-Post $folder)
        if ($rgb.Count -ne 2) { throw 'Missing post reference evidence' }
        foreach ($v in $variants.Values) { $v.Remove('states') }
        $row=[ordered]@{template=$id; backend=$backend; variants=$variants; rgb=$rgb}
        $row | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$folder/report.json"
        Write-Host "PASS $id $backend missing/enabled/disabled: $folder/report.json"
        $row
    }
}
[ordered]@{format='be.windows-post-test/1';results=@($results)} |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$run/summary.json"
Write-Host "Post results: $run/summary.json"
