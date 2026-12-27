#requires -Version 7.7
# Native Windows readback from the formally packaged D3D12 Player. The hidden
# --verify transport deliberately does not contact the presentation endpoint.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
    [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'The presentation readback requires a native Windows x64 host and D3D12 hardware'
}
. "$PSScriptRoot/renderer-probe.ps1"
. "$PSScriptRoot/read-frame.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
$fixture=[guid]::NewGuid().ToString('N')
$run=[IO.Directory]::CreateDirectory("$root/build/windows-presentation-render/$fixture").FullName
$project="$run/game"
$package="$run/player"
$application="com.blackengine.presentationproof.p$($fixture.Substring(0,26))"
$channel='main'
$local=[Environment]::GetFolderPath('LocalApplicationData')
if (!$local -or ![IO.Path]::IsPathFullyQualified($local)) { throw 'LocalAppData unavailable' }
foreach ($path in (Join-Path $local 'BlackEngine'),(Join-Path $local 'BlackEngine/Presentation')) {
    if ([IO.Directory]::Exists($path) -and ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Presentation fixture parent must not redirect: $path"
    }
}
$publisherState=$null
# The released 3D player's hidden native readback protocol uses a 960x540
# client. Normal launch follows the screen; every read here is on hardware.
$frameWidth,$frameHeight=960,540
$game=$true
$utf8=[Text.UTF8Encoding]::new($false)
$timeline='assets/proof.cinematic.json'

function Render-Proof([string]$Label,[int]$Accepted=0,[switch]$Rejected) {
    $dir=[IO.Directory]::CreateDirectory("$run/$Label").FullName
    $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $start=[Diagnostics.ProcessStartInfo]::new("$package/BlackEnginePlayer.exe",'--verify')
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.WindowStyle='Hidden'
    $start.WorkingDirectory=$dir
    # Isolate ordinary Player assets too. The presentation receipt instead
    # uses the fixture's unique ID under Windows Known Folder LocalAppData.
    $start.Environment['LOCALAPPDATA']=[IO.Directory]::CreateDirectory("$dir/profile").FullName
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::Start($start)
    $errors=$proc.StandardError.ReadToEndAsync()
    try {
        $hash=Read-Frame frame 0 -Png
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(12000) -or $proc.ExitCode) { throw "Player did not exit cleanly: $Label" }
        if (!$errors.Wait(3000)) { throw "Player diagnostics did not complete: $Label" }
        $playerLog=$errors.Result
        $adapter=Get-PlayerRenderer $playerLog d3d12
        $revision=[regex]::Matches($playerLog,'(?m)^Presentation accepted revision ([0-9]+)\r?$')
        if ($Accepted) {
            if ($revision.Count -ne 1 -or [int]$revision[0].Groups[1].Value -ne $Accepted) {
                throw "Player did not accept signed revision $Accepted"
            }
        } elseif ($revision.Count) { throw "Unexpected accepted presentation in $Label" }
        if ($Rejected -and $playerLog -notmatch 'Windows presentation receipt rejected') {
            throw 'Altered signed object did not trigger the native rejection path'
        }
        [IO.File]::WriteAllBytes("$dir/frame.bgra",$frame)
        return [ordered]@{ pixels=$frame; hash=$hash; adapter=$adapter.Adapter }
    } finally {
        if (!$proc.HasExited) { $proc.Kill($true); $proc.WaitForExit() }
        if ($errors.Wait(3000)) { [IO.File]::WriteAllText("$dir/player.log",$errors.Result,$utf8) }
        $proc.Dispose()
    }
}

function Stage-Receipt([int]$Revision,[switch]$AlterPost) {
    $head=[IO.File]::ReadAllBytes("$run/feed/presentation.txt")
    $fields=[Text.Encoding]::ASCII.GetString($head).Split(':')
    if ($fields.Length -ne 10 -or [int]$fields[2] -ne $Revision) { throw 'Unexpected signed fixture manifest' }
    $documents=@(4,6,8 | ForEach-Object { ,([IO.File]::ReadAllBytes("$run/feed/$($fields[$_]).bepres")) })
    if ($AlterPost) { $documents[2][0]=$documents[2][0] -bxor 1 }
    $memory=[IO.MemoryStream]::new()
    try {
        $memory.Write([Text.Encoding]::ASCII.GetBytes('BEPWIN1'))
        $memory.Write([BitConverter]::GetBytes([uint32]$head.Length))
        foreach ($document in $documents) { $memory.Write([BitConverter]::GetBytes([uint32]$document.Length)) }
        $memory.Write($head)
        foreach ($document in $documents) { $memory.Write([byte[]]$document) }
        [IO.File]::WriteAllBytes($receipt,$memory.ToArray())
    } finally { $memory.Dispose() }
}

function Publish-Proof([int]$Revision,[int]$Brightness,[switch]$Fade) {
    $lesson=Get-Content -LiteralPath "$root/examples/cinematic-lessons/signal-pursuit/main.cinematic.json" -Raw | ConvertFrom-Json -AsHashtable
    $lesson.captions=@()
    $lesson.fades=@()
    if ($Fade) {
        $lesson.captions=@(@{startMs=0;endMs=1000;en='Signed timeline';zhCN='签名时间轴';zhTW='簽名時間軸'})
        $lesson.fades=@(@{startMs=0;endMs=1000;from=256;to=256;color=0x123456})
    }
    $volume=[ordered]@{format='be.post/1';enabled=($Brightness -ne 0);brightness=$Brightness;contrast=256;saturation=256
        vignette_strength=0;vignette_radius=256;bloom_threshold=180;bloom_strength=0;tonemap=$false}
    [IO.File]::WriteAllText("$project/$timeline",($lesson | ConvertTo-Json -Depth 12 -Compress),$utf8)
    [IO.File]::WriteAllText("$project/assets/post.json",($volume | ConvertTo-Json -Compress),$utf8)
    $null=& "$root/tools/publish-presentation.ps1" -Project $project -Timeline $timeline -Signer $key `
        -Version $Revision -Channel $channel -OutDir "$run/feed"
    Stage-Receipt $Revision
}

$key=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve]::CreateFromFriendlyName('nistP256'))
try {
    $spki=$key.ExportSubjectPublicKeyInfo()
    [IO.File]::WriteAllBytes("$run/publisher.der",$spki)
    # Match bePresentationDirectory, including the exact binary SPKI bytes.
    $scope=[Text.Encoding]::ASCII.GetBytes("BEPRES1:${application}:${channel}:")
    $publisher=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([byte[]]($scope+$spki)))
    $candidate=Join-Path $local "BlackEngine/Presentation/feed-$publisher"
    if ([IO.Path]::Exists($candidate)) { throw 'Disposable presentation channel is already in use' }
    $publisherState=[IO.Directory]::CreateDirectory($candidate).FullName
    $receipt=Join-Path $publisherState 'accepted'
    $null=& "$root/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project -ApplicationId $application
    Copy-Item -LiteralPath "$root/examples/cinematic-lessons/signal-pursuit/main.director.json" `
        -Destination "$project/assets/proof.director.json"
    & "$root/tools/player.ps1" windows -Project $project -GraphicsBackend d3d12 -OutDir $package `
        -PresentationUrl 'https://example.invalid/presentation' -PresentationPublicKey "$run/publisher.der" `
        -PresentationChannel $channel *> "$run/build.log"
    $msi=@(Get-ChildItem -LiteralPath $package -Filter '*.msi' -File)
    if ($msi.Count -ne 1) { throw 'Missing or ambiguous formal Player MSI' }

    $plain=Render-Proof plain
    Publish-Proof 1 0
    $camera=Render-Proof camera 1
    if ($camera.hash -ceq $plain.hash) { throw 'Timeline camera did not change the rendered geometry' }
    Publish-Proof 2 24
    $grade=Render-Proof grade 2
    $changed=0
    for ($i=0;$i -lt $grade.pixels.Length;$i+=4*61) {
        for ($c=0;$c -lt 3;$c++) {
            $src=[int]$camera.pixels[$i+$c]
            $actual=[int]$grade.pixels[$i+$c]
            if ([Math]::Abs($actual-[Math]::Min($src+24,255)) -gt 1) { throw "Unexpected dynamic grade channel $c at byte $i" }
            if ($src -ne $actual) { $changed++ }
        }
    }
    if (!$changed) { throw 'Signed dynamic grade did not affect the GPU frame' }
    Publish-Proof 3 0 -Fade
    $fade=Render-Proof fade 3
    $center=4*(($frameHeight/2)*$frameWidth+$frameWidth/2)
    if ($fade.pixels[$center] -ne 0x56 -or $fade.pixels[$center+1] -ne 0x34 -or $fade.pixels[$center+2] -ne 0x12) {
        throw 'Unexpected signed timeline full-opacity fade color'
    }
    $glyphs=0
    for ($i=0;$i -lt $frameWidth*120*4;$i+=4) {
        if ($fade.pixels[$i] -ge 245 -and $fade.pixels[$i+1] -ge 245 -and $fade.pixels[$i+2] -ge 245) { $glyphs++ }
    }
    if ($glyphs -lt 32) { throw 'Expected visible subtitle glyph coverage over the fade' }

    Stage-Receipt 3 -AlterPost
    $rejected=Render-Proof rejected -Rejected
    if ($rejected.hash -cne $plain.hash) { throw 'Corrupt presentation modified the D3D12 frame' }
    if (@($plain.adapter,$camera.adapter,$grade.adapter,$fade.adapter,$rejected.adapter | Sort-Object -Unique).Count -ne 1) {
        throw 'D3D12 adapter changed between readbacks'
    }
    $report=[ordered]@{format='be.windows-presentation-readback/1';hardware=$plain.adapter;client=@(960,540)
        proof='offline-signed-cohort';revisions=@(1,2,3);changedChannels=$changed;captionPixels=$glyphs
        frames=@($plain.hash,$camera.hash,$grade.hash,$fade.hash,$rejected.hash)
        exe=(Get-FileHash "$package/BlackEnginePlayer.exe").Hash;msi=(Get-FileHash $msi[0].FullName).Hash}
    [IO.File]::WriteAllText("$run/summary.json",($report | ConvertTo-Json -Depth 6),$utf8)
    $report | ConvertTo-Json -Depth 6
    "Windows D3D12 signed presentation evidence: $run"
} finally {
    $key.Dispose()
    if ($publisherState) {
        foreach ($file in $receipt,(Join-Path $publisherState 'channel.lock')) { [IO.File]::Delete($file) }
        if ([IO.Directory]::Exists($publisherState)) { [IO.Directory]::Delete($publisherState) }
    }
}
