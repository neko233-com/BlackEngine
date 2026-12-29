#requires -Version 7.5
# Catalog, Hub and agent CLI share one implementation. No execution on List/Create.
[CmdletBinding()]
param(
    [ValidateSet('List','Create','Info','Check','Test','Replay','Build','Play','Verify')][string]$Action='List',
    [ValidateSet('demo2d','demo3d')][string]$Id,
    [string]$Project,
    [string]$ApplicationId,
    [ValidateSet('behavior','models','gameplay')][string]$ScenePreset='behavior',
    [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($Action -ne 'Create' -and $PSBoundParameters.ContainsKey('ScenePreset')) { throw 'ScenePreset is only valid for Create' }
if ($PSBoundParameters.ContainsKey('GraphicsBackend') -and $Action -notin 'Build','Play','Verify') {
    throw 'GraphicsBackend requires a gameplay Build, Play or Verify action'
}
$ScenePreset=$ScenePreset.ToLowerInvariant()
$identityOptions = @{}
if ($PSBoundParameters.ContainsKey('ApplicationId')) {
    if ($Action -ne 'Create') { throw 'ApplicationId is only valid for Create' }
    $identityOptions.ApplicationId = $ApplicationId
}
$engine = Split-Path $PSScriptRoot
. "$PSScriptRoot/wang.ps1"
$catalog = Get-Content -LiteralPath "$engine/templates/catalog.json" -Raw | ConvertFrom-Json -DateKind String
if ($catalog.format -cne 'blackengine.templates/1') { throw 'Unsupported catalog' }
function Get-Template($row) {
    $source = [IO.Path]::GetFullPath($row.source,$engine)
    $preview = "$engine/templates/previews/$($row.id).png"
    if ($row.source -cnotmatch '^demos/BlackEngine-Demo[23]D$' -or $row.id -cnotin 'demo2d','demo3d' -or
        $row.revision -cnotmatch '^[a-f0-9]{40}$') { throw 'Invalid template record' }
    $ready = [IO.File]::Exists($preview) -and [IO.File]::Exists("$source/.git") -and
        [IO.File]::Exists("$source/wang.toml") -and (Get-Command git -CommandType Application -ErrorAction Ignore)
    if ($ready) {
        $pin = & git -C $engine ls-files --stage -- $row.source
        $ready = !$LASTEXITCODE -and $pin -cmatch "^160000 $($row.revision) 0\s"
        if ($ready) {
            & git -C $source cat-file -e "$($row.revision)^{commit}" 2>$null
            $ready = !$LASTEXITCODE
        }
    }
    [ordered]@{id=$row.id;name=$row.name;description=$row.description;revision=$row.revision
        source=$source;preview=[IO.Path]::GetFullPath($preview);available=[bool]$ready}
}
function New-TemplateProject($Template,[string]$Path) {
    if (!$Template.available) { throw 'Initialize the pinned demo first: git -c submodule.recurse=false submodule update --init -- demos/BlackEngine-Demo2D demos/BlackEngine-Demo3D' }
    $name = [IO.Path]::GetFileName($Path)
    $parent = [IO.Path]::GetDirectoryName($Path)
    if (!$parent -or ![IO.Directory]::Exists($parent)) { throw 'Choose an existing project parent folder' }
    if (!$name.Trim() -or $name.Length -gt 80 -or $name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or
        $name -match '[. ]$|^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)') { throw 'Invalid project name' }
    if ([IO.Path]::Exists($Path)) { throw "Destination already exists: $Path" }
    $relative = [IO.Path]::GetRelativePath($engine,$Path).Replace('\','/')
    if (![IO.Path]::IsPathRooted($relative) -and $relative -notlike '../*' -and $relative -notlike 'build/*') {
        throw 'Create projects outside the engine and its demo submodules'
    }
    $ancestor = [IO.DirectoryInfo]::new($parent)
    while ($ancestor) {
        if ($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Project parent links are not allowed' }
        if ([IO.File]::Exists("$($ancestor.FullName)/blackengine.project.json")) { throw 'Nested projects are not allowed' }
        $ancestor = $ancestor.Parent
    }
    $staging = Join-Path $parent ('.be-create-'+[guid]::NewGuid().ToString('N'))
    $tmp = New-Item -Path $staging -ItemType Directory
    try {
        $archive = "$staging/source.zip"
        # Read just the pinned object, never the developer's working tree, branch, or build/ directory.
        $items = & git -C $Template.source ls-tree -r $Template.revision -- src tests docs wang.toml README.md
        if ($LASTEXITCODE -or !$items) { throw 'Cannot inspect demo commit' }
        foreach ($entry in $items) {
            if ($entry -cnotmatch '^100644 blob [a-f0-9]{40}\t(?:(?:src|docs|tests)/[a-zA-Z0-9_-]+\.(?:wang|test\.wang|md)|README\.md|wang\.toml)$') {
                throw "Unexpected file in demo tree: $entry"
            }
        }
        & git -C $Template.source archive --format=zip "--output=$archive" $Template.revision -- src tests docs wang.toml README.md
        if ($LASTEXITCODE) { throw 'Demo export failed' }
        [IO.Compression.ZipFile]::ExtractToDirectory($archive,$staging)
        [IO.File]::Delete($archive)
        if (![IO.File]::Exists("$staging/src/main.wang")) { throw 'Missing template entry' }
        & "$engine/templates/prepare.ps1" -Stage $staging -Id $Template.id
        $assets = [IO.Directory]::CreateDirectory("$staging/assets").FullName
        foreach ($file in 'player.audio.json','player.texture.json','warm.layers.json','stone.texture.json') {
            [IO.File]::Copy("$engine/assets/$file","$assets/$file")
        }
        $sprites = $ScenePreset -eq 'gameplay' -and $Template.id -eq 'demo2d'
        if ($ScenePreset -eq 'gameplay') {
            $play = if ($sprites) { 'sprites' } else { 'gameplay' }
            [IO.File]::Copy("$engine/templates/$play.wang.in","$staging/src/gameplay.wang")
            [IO.File]::Copy("$engine/templates/$play.test.wang.in","$staging/tests/gameplay.test.wang")
        }
        if (!$sprites -and $ScenePreset -in 'models','gameplay') {
            [void][IO.Directory]::CreateDirectory("$assets/models")
            foreach ($modelFile in 'orbit.glb','lunar.glb') {
                [IO.File]::Copy("$engine/assets/models/$modelFile","$assets/models/$modelFile")
            }
        }
        if ($sprites) {
            & "$engine/templates/prepare-hit.ps1" -Stage $staging
            foreach ($file in 'sprites.png','sprites-night.png') { [IO.File]::Copy("$engine/assets/$file","$assets/$file") }
            [IO.File]::Copy("$engine/assets/player.scene.json","$assets/main.scene")
            [IO.File]::Copy("$engine/templates/sprites.graph.json","$assets/game.graph.json")
        } else {
            [IO.File]::Copy("$engine/assets/$ScenePreset.scene.json","$assets/main.scene")
            [IO.File]::Copy("$engine/assets/$ScenePreset-night.scene.json","$assets/night.scene.json")
            $graph = [IO.File]::ReadAllText("$engine/assets/$ScenePreset.graph.json")
            [IO.File]::WriteAllText("$assets/game.graph.json",$graph.Replace("$ScenePreset.scene.json",'main.scene').Replace("$ScenePreset-night.scene.json",'night.scene.json'))
        }
        # Adapt only Wang files from the two pinned historical demos after
        # the reviewed overlays have checked their original input hashes.
        foreach ($item in $items) {
            $relative=$item.Split([char]9)[1]
            if (!$relative.EndsWith('.wang')) { continue }
            $file=Join-Path $staging $relative
            $code=[IO.File]::ReadAllText($file)
            $code=$code -creplace '(?m)^@version\(', '@Version(' -creplace '(?m)^@test\b','@Test'
            $code=$code -creplace '\blet\b','const'
            $code=$code -creplace '\b(if|while) ([^{}\r\n]+(?:\r?\n[ \t]+&& [^{}\r\n]+)*) \{','$1 ($2) {'
            [IO.File]::WriteAllText($file,$code)
        }
        $preview = if ($ScenePreset -eq 'gameplay') { "$engine/templates/previews/$play.png" } else { $Template.preview }
        [IO.File]::Copy($preview,"$assets/preview.png")
        [IO.File]::Copy("$engine/templates/devices.json","$assets/devices.json")
        [IO.File]::Copy("$engine/assets/branding/app.svg","$assets/icon.svg")
        [IO.File]::Copy("$engine/templates/PROJECT-AGENTS.md","$staging/AGENTS.md")
        [IO.File]::WriteAllLines("$staging/.gitignore",[string[]]@('/build/','/dist/','/target/','/.wang-tmp/','*.exe','*.obj','*.pdb'))
        $projectInfo = [ordered]@{format='blackengine.project/1';name=$name;template=$Template.id;revision=$Template.revision
            entry='src/main.wang';scene='assets/main.scene';graph='assets/game.graph.json';preview='assets/preview.png'}
        if ($ScenePreset -eq 'gameplay') { $projectInfo.gameplay = 'src/gameplay.wang' }
        $projectInfo | ConvertTo-Json | Set-Content -LiteralPath "$staging/blackengine.project.json" -Encoding utf8NoBOM
        [ordered]@{format='be.game/1';title=$name;palette=0;speed=1;width=1920;height=1080} | ConvertTo-Json |
            Set-Content -LiteralPath "$staging/game.settings.json" -Encoding utf8NoBOM
        $null = & "$engine/tools/player-identity.ps1" -Project $staging -Initialize @identityOptions
        [IO.Directory]::Move($staging,$Path)
        $projectInfo | ConvertTo-Json -Compress
    } finally {
        if ([IO.Directory]::Exists($staging)) {
            $actual = Get-Item -LiteralPath $staging -Force
            if ($actual.FullName -eq $tmp.FullName -and $actual.Parent.FullName -eq $parent -and
                $actual.Name -cmatch '^\.be-create-[a-f0-9]{32}$' -and !$actual.LinkType) {
                Remove-Item -LiteralPath $actual.FullName -Recurse -Force
            }
        }
    }
}
if ($Action -eq 'List') {
    $rows = @(foreach ($row in $catalog.templates) { Get-Template $row })
    ConvertTo-Json -InputObject $rows -Compress
    exit 0
}
if ([string]::IsNullOrWhiteSpace($Project)) { throw '-Project is required' }
$path = [IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
if ($Action -eq 'Create') {
    if (!$Id) { throw 'Create requires -Id demo2d or demo3d' }
    $item = $catalog.templates | Where-Object id -eq $Id
    New-TemplateProject (Get-Template $item) $path
    exit 0
}
$manifest = Get-Item -LiteralPath "$path/blackengine.project.json" -Force
if ($manifest.PSIsContainer -or $manifest.LinkType -or $manifest.Length -gt 16384) { throw 'Invalid project manifest' }
$meta = Get-Content -LiteralPath $manifest.FullName -Raw | ConvertFrom-Json -DateKind String
if ($meta.format -cne 'blackengine.project/1' -or $meta.template -cnotin 'demo2d','demo3d' -or $meta.entry -cne 'src/main.wang') {
    throw 'Expected a BlackEngine game project'
}
$entryPlan = & "$PSScriptRoot/project-graph.ps1" -Project $path
$gameEntry = [IO.File]::Exists("$path/src/gameplay.wang")
if (!$gameEntry -and $PSBoundParameters.ContainsKey('GraphicsBackend')) {
    throw 'GraphicsBackend requires a GPU gameplay project, not a software demo'
}
if ($meta.PSObject.Properties['gameplay'] -and (!$gameEntry -or $meta.gameplay -cne 'src/gameplay.wang')) {
    throw 'Missing or invalid project gameplay entry; refusing software fallback'
}
if ($Action -eq 'Info') {
    $identity = & "$PSScriptRoot/player-identity.ps1" -Project $path
    $settings = & "$PSScriptRoot/read-game-settings.ps1" -Project $path
    $group = if ($settings.palette -eq 1) { 'night' } else { '' }
    $plan = if ($group) { & "$PSScriptRoot/project-graph.ps1" -Project $path -AssetGroup $group } else { $entryPlan }
    $mode = if (!$gameEntry) { 'software' } elseif ($meta.template -ceq 'demo2d') { 'sprites' } else { 'actors' }
    $assets = [ordered]@{}
    foreach ($key in 'rgb','scene','texture','audio') {
        if ($plan.Slots[$plan.Group][$key]) { $assets[$key] = $plan.Slots[$plan.Group][$key] }
    }
    [ordered]@{format='be.project-info/1';scene=[IO.Path]::GetRelativePath($path,$entryPlan.MainScene).Replace('\','/');template=$meta.template;presentation=$mode;player=$identity
        resolution=@($settings.width,$settings.height);speed=$settings.speed;palette=$settings.palette;group=$plan.Group
        assets=$assets;output=if ($gameEntry) { "dist/projects/$($identity.applicationId)" } else { $null }
    } | ConvertTo-Json -Depth 4 -Compress
    return
}
$wang = Get-Wang
Push-Location -LiteralPath $path
try {
    function Invoke-Wang([string[]]$Arguments) {
        & $wang @Arguments | ForEach-Object {
            if ($_ -match '^native: .*\b[1-9]\d* unsupported\b') { throw "Incomplete native suite: $_" }
            $_
        }
        if ($LASTEXITCODE) { throw "Wang $($Arguments[0]) failed ($LASTEXITCODE)" }
    }
    if ($Action -eq 'Check') {
        if ($gameEntry) { $null = & "$engine/tools/player-identity.ps1" -Project $path }
        Invoke-Wang @('check','src/main.wang')
        if ($gameEntry) { Invoke-Wang @('check','src/gameplay.wang') }
        return
    }
    foreach ($dir in 'build','build/player','build/replay','build/shots') {
        if ([IO.Path]::Exists("$path/$dir") -and ([IO.File]::GetAttributes("$path/$dir") -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Refusing a linked build directory'
        }
    }
    if ($Action -in 'Replay','Test') {
        [void][IO.Directory]::CreateDirectory("$path/build/shots")
        # Demo3D's tests read pre-existing frames. Produce fresh ones in an
        # isolated working directory, never use files tracked in the demo.
        $work = [IO.Directory]::CreateTempSubdirectory('be-replay-')
        try {
            $dest = $work.FullName
            Invoke-Wang @('build-bin','src/main.wang','--backend','native','--no-plugins','-o',$dest)
            $exe = @(Get-ChildItem -LiteralPath $dest -Filter '*.exe' -File)
            if ($exe.Count -ne 1) { throw 'Expected one native replay executable' }
            [void][IO.Directory]::CreateDirectory("$dest/build/shots")
            Push-Location -LiteralPath $dest
            try {
                & $exe[0].FullName
                if ($LASTEXITCODE) { throw "Replay failed: $LASTEXITCODE" }
            } finally { Pop-Location }
            $shots = foreach ($tag in 'start','mid','end') { "$($meta.template)-$tag.png" }
            & node "$PSScriptRoot/check-replay.mjs" "$dest/build/shots" $meta.template
            if ($LASTEXITCODE) { throw 'Replay frames failed validation' }
            foreach ($shot in $shots) {
                [IO.File]::Move("$dest/build/shots/$shot","$path/build/shots/$shot",$true)
            }
        } finally {
            $actual = Get-Item -LiteralPath $work.FullName
            if ($actual.Parent.FullName -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -and
                $actual.Name.StartsWith('be-replay-') -and !$actual.LinkType) {
                Remove-Item -LiteralPath $actual.FullName -Recurse -Force
            }
        }
        if ($Action -eq 'Test') {
            Invoke-Wang @('test','tests','-j','1')
            Invoke-Wang @('test','tests','-j','1','--native')
        }
        return
    }
    if ($gameEntry) {
        & "$PSScriptRoot/windows/preview.ps1" -Project $path -GraphicsBackend $GraphicsBackend -NoLaunch:($Action -ne 'Play')
        return
    }
    $game = "$path/build/player/Game.exe"
    [void][IO.Directory]::CreateDirectory("$path/build/player")
    & "$PSScriptRoot/demo-player/build.ps1" -Project $path -Id $meta.template -OutFile $game -Verify:($Action -eq 'Verify')
    if ($LASTEXITCODE -or ![IO.File]::Exists($game)) { throw 'Game build failed' }
    if ($Action -eq 'Play') {
        $start = [Diagnostics.ProcessStartInfo]::new($game)
        $start.WorkingDirectory = $path
        $start.UseShellExecute = $false
        $process = [Diagnostics.Process]::Start($start)
        try {
            $process.WaitForExit()
            if ($process.ExitCode) { throw "Game exited with status $($process.ExitCode)" }
        } finally { $process.Dispose() }
    }
} finally { Pop-Location }
