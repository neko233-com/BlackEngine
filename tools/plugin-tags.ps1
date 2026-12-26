#requires -Version 7.7
# CSV-first plugin/authoring-tool tag registry: master index + per-plugin self tags.csv.
[CmdletBinding()]
param(
    [ValidateSet('list', 'search', 'group', 'check', 'sync', 'add')][string]$Action = 'list',
    [string]$Root = '',
    [string]$Master = '',
    [string]$Query = '',
    [string]$Group = '',
    [string]$Id = '',
    [string]$Name = '',
    [string]$Tags = '',
    [ValidateSet('true', 'false')][string]$EditorOnly = 'false',
    [string]$Status = 'active',
    [string]$PluginDir = '',
    [string]$Path = '',
    [switch]$GenerateMissing
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$script:TagSchema = 'blackengine.plugin-tags/1'
$script:MasterHeader = @('id', 'name', 'scope', 'group', 'tags', 'editor_only', 'path', 'status', 'notes')
$script:SidecarHeader = @('id', 'group', 'tags', 'editor_only', 'status')
$script:AllowedGroups = @('AI', 'core', 'render', 'physics', 'network', 'ui', 'asset', 'audio', 'tool', 'editor', 'platform', 'integration', 'gameplay', 'vfx', 'dcc', 'mcp')

function Get-BeTagRoot([string]$Explicit) {
    if ($Explicit) { return [IO.Path]::GetFullPath($Explicit).TrimEnd([IO.Path]::DirectorySeparatorChar) }
    return [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd([IO.Path]::DirectorySeparatorChar)
}

function Test-BeCsvQuoteBalance([string]$Text) {
    $inQuotes = $false
    for ($i = 0; $i -lt $Text.Length; $i++) {
        $c = $Text[$i]
        if ($c -eq '"') {
            if ($inQuotes -and $i + 1 -lt $Text.Length -and $Text[$i + 1] -eq '"') { $i++; continue }
            $inQuotes = -not $inQuotes
        }
    }
    return (-not $inQuotes)
}

function Import-BeTagCsv([string]$CsvPath, [string[]]$ExpectedHeader) {
    if (![IO.File]::Exists($CsvPath)) { throw "Missing CSV: $CsvPath" }
    $text = [IO.File]::ReadAllText($CsvPath, [Text.Encoding]::UTF8)
    if (!(Test-BeCsvQuoteBalance $text)) { throw "Unbalanced CSV quotes: $CsvPath" }
    $firstLine = ($text -split "`r?`n", 2)[0].TrimStart([char]0xFEFF)
    if ($firstLine -cne ($ExpectedHeader -join ',')) {
        throw "Invalid CSV header in $CsvPath (expected '$($ExpectedHeader -join ',')', got '$firstLine')"
    }
    $rows = @(ConvertFrom-Csv -InputObject $text)
    foreach ($row in $rows) {
        $names = @($row.PSObject.Properties.Name)
        if ($names.Count -ne $ExpectedHeader.Count) { throw "Malformed CSV row in ${CsvPath}: $($row | ConvertTo-Json -Compress)" }
        foreach ($h in $ExpectedHeader) {
            if ($h -cnotin $names) { throw "Missing CSV column '$h' in $CsvPath" }
            $val = [string]$row.$h
            if ($h -in @('id', 'group', 'tags', 'editor_only', 'status') -and [string]::IsNullOrWhiteSpace($val)) {
                throw "Empty required field '$h' in $CsvPath"
            }
        }
        if ($row.editor_only -cnotin @('true', 'false')) { throw "Invalid editor_only '$($row.editor_only)' in $CsvPath" }
        if ($row.group -cnotin $script:AllowedGroups) { throw "Unknown group '$($row.group)' in $CsvPath" }
        $tagList = @($row.tags -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        if ($tagList.Count -eq 0) { throw "Empty tags in $CsvPath" }
        foreach ($tag in $tagList) {
            if ($tag -cne $tag.ToLowerInvariant() -or $tag -match '[\s,]') { throw "Invalid tag '$tag' in $CsvPath" }
        }
    }
    return $rows
}

function Write-BeTagCsv([string]$CsvPath, [string[]]$Header, [object[]]$Rows) {
    $objects = @($Rows | ForEach-Object {
        $o = [ordered]@{}
        foreach ($h in $Header) { $o[$h] = [string]$_[$h] }
        [pscustomobject]$o
    })
    $csv = if ($objects.Count -gt 0) { @(($Header -join ',')) + @(@($objects | ConvertTo-Csv) | Select-Object -Skip 1) } else { @($Header -join ',') }
    $text = (($csv -join "`n") + "`n").Replace("`r`n", "`n")
    [IO.File]::WriteAllText($CsvPath, $text, [Text.UTF8Encoding]::new($false))
}

function Get-BeTokenTags([string]$Name) {
    $tokens = @($Name -split '[-_.\s]+' | ForEach-Object { $_.ToLowerInvariant().Trim() } |
        Where-Object { $_ -and $_ -notin @('blackengine', 'wang', 'be', 'src', 'tools', 'packages', 'ps1', 'wanglib') } |
        ForEach-Object { $_ -replace '[^a-z0-9]', '' } | Where-Object { $_ -and $_ -notmatch '^\d+$' })
    return $tokens
}

$script:ExactGroup = @{
    'blackengine-apv' = 'render'; 'blackengine-dungeon2d' = 'gameplay'
    'blackengine-dcc-blender' = 'dcc'; 'blackengine-mcp-suno' = 'mcp'; 'blackengine-mcp-tripo' = 'mcp'
    'blackengine-ide-common' = 'editor'; 'blackengine-ide-openidea' = 'editor'; 'blackengine-ide-vscode' = 'editor'
    'blackengine-lipsync' = 'audio'; 'blackengine-live2d' = 'render'; 'blackengine-occlusion' = 'render'
    'blackengine-postfx' = 'render'; 'blackengine-rendergraph' = 'render'; 'blackengine-srp' = 'render'
    'blackengine-shadergraph' = 'render'; 'blackengine-vfxgraph' = 'vfx'; 'blackengine-vegetation' = 'render'
    'desktoppetframework' = 'gameplay'; 'action-timing' = 'gameplay'
    'asset-audit' = 'asset'; 'asset-library' = 'asset'
    'blackengine-audiomixer' = 'audio'; 'blackengine-battlenumber' = 'vfx'; 'blackengine-buff' = 'gameplay'
    'blackengine-camera2d' = 'gameplay'; 'blackengine-damage' = 'gameplay'; 'blackengine-dialog' = 'ui'
    'blackengine-drawcardbox' = 'gameplay'; 'blackengine-fsm' = 'gameplay'; 'blackengine-i18n' = 'ui'
    'blackengine-input' = 'ui'; 'blackengine-inventory' = 'gameplay'; 'blackengine-loottable' = 'gameplay'
    'blackengine-pbr' = 'render'; 'blackengine-quest' = 'gameplay'; 'blackengine-savesystem' = 'gameplay'
    'blackengine-sceneflow' = 'gameplay'; 'blackengine-sdk' = 'integration'; 'blackengine-stat' = 'gameplay'
    'blackengine-story' = 'gameplay'; 'blackengine-teamvoice' = 'audio'
    'blackengine-template-cardbattle' = 'gameplay'; 'blackengine-template-npr' = 'render'; 'blackengine-template-pbr' = 'render'
    'blackengine-timer' = 'gameplay'; 'blackengine-tween' = 'gameplay'
    'damage-motion' = 'vfx'; 'hrouter-wang' = 'ui'; 'i18n' = 'ui'; 'image-view' = 'ui'
    'player-emitter' = 'vfx'; 'shader2d' = 'render'; 'skinned-mesh' = 'render'
    'spine' = 'render'; 'spine43' = 'render'; 'text-animation' = 'vfx'; 'touch-framework' = 'ui'
    'ui-presets' = 'ui'; 'vfx' = 'vfx'; 'vfx-render' = 'vfx'; 'video' = 'asset'
    'wang-aseprite' = 'asset'; 'wang-gltf' = 'asset'; 'wang-obj' = 'asset'; 'wang-tiled' = 'asset'
    'wang-font' = 'asset'; 'wang-image' = 'asset'; 'wang-av' = 'asset'; 'wang-audio' = 'audio'
    'wang-ocr' = 'asset'; 'wang-office' = 'asset'; 'wang-mmd' = 'asset'
    'wang-bloom' = 'render'; 'wang-noise' = 'render'; 'wang-spatial' = 'physics'; 'wang-pathfinding' = 'gameplay'
    'wang-behaviortree' = 'gameplay'; 'wang-replay' = 'gameplay'
    'wang-http' = 'network'; 'wang-websocket' = 'network'; 'wang-grpc' = 'network'; 'wang-kafka' = 'network'
    'wang-redis' = 'network'; 'wang-mysql' = 'network'; 'wang-pg' = 'network'; 'wang-mongo' = 'network'
    'wang-mail' = 'network'; 'wang-mime' = 'network'; 'wang-url' = 'network'; 'wang-otel' = 'network'
    'wang-prometheus' = 'network'; 'wang-bytemsg233' = 'network'; 'wang-protobuf' = 'network'
    'wang-msgpack' = 'network'; 'wang-jwt' = 'network'
    'wwise-wang' = 'audio'
    'src/agent' = 'tool'; 'src/animation' = 'gameplay'; 'src/assets' = 'asset'; 'src/audio' = 'audio'
    'src/business' = 'gameplay'; 'src/camera' = 'render'; 'src/core' = 'core'; 'src/editor' = 'editor'
    'src/game' = 'gameplay'; 'src/graphics' = 'render'; 'src/input' = 'ui'; 'src/lib' = 'core'
    'src/particles' = 'vfx'; 'src/physics' = 'physics'; 'src/platform' = 'platform'; 'src/render' = 'render'
    'src/runtime' = 'platform'; 'src/scene' = 'asset'; 'src/tools' = 'tool'; 'src/ui' = 'ui'
    'src/web' = 'platform'; 'src/webgpu' = 'render'
    'tools/android' = 'platform'; 'tools/bootstrap' = 'platform'; 'tools/d3d12' = 'render'
    'tools/demo-player' = 'tool'; 'tools/examples' = 'tool'; 'tools/icons' = 'asset'; 'tools/ide' = 'editor'
    'tools/ios' = 'platform'; 'tools/psd' = 'asset'; 'tools/tests' = 'tool'; 'tools/windows' = 'platform'
}

function Get-BeGroupFor([string]$Id, [string]$Name, [string]$Scope) {
    $key = $Id.ToLowerInvariant()
    if ($script:ExactGroup.ContainsKey($key)) { return $script:ExactGroup[$key] }
    $leaf = (Split-Path -Leaf ($Id.Replace('\', '/'))).ToLowerInvariant()
    if ($script:ExactGroup.ContainsKey($leaf)) { return $script:ExactGroup[$leaf] }
    $low = $Name.ToLowerInvariant()
    if ($Scope -eq 'tool') {
        if ($low -match 'vfx|studio|particle|damage') { return 'vfx' }
        if ($low -match 'audio|sound|wave|voice|music') { return 'audio' }
        if ($low -match 'shader|render|gpu|d3d12|post|lightmap|gi') { return 'render' }
        if ($low -match 'spine|model|gltf|mesh|psd|icon|font|texture|atlas') { return 'asset' }
        if ($low -match 'editor|dock|panel|window|layout|toolbar|ide') { return 'editor' }
        if ($low -match 'android|ios|windows|macos|linux|mobile|platform|web') { return 'platform' }
        if ($low -match 'sync|player|net|pack|sign|update|publish|bundle') { return 'integration' }
        if ($low -match 'physics|collision|spatial') { return 'physics' }
        if ($low -match 'ui|input|keyboard|gamepad|touch') { return 'ui' }
        return 'tool'
    }
    if ($low -match 'http|websocket|grpc|kafka|redis|sql|mongo|mail|url|mime|otel|prometheus|messaging') { return 'network' }
    if ($low -match 'vfx|particle|emitter|battlenumber|damage|motion') { return 'vfx' }
    if ($low -match 'audio|voice|sound|wwise|lipsync') { return 'audio' }
    if ($low -match 'shader|render|bloom|pbr|postfx|occlusion|srp|apv|vegetation|live2d|spine|skinned') { return 'render' }
    if ($low -match 'physics|spatial|collision') { return 'physics' }
    if ($low -match 'editor|ide|dock|panel') { return 'editor' }
    if ($low -match 'asset|aseprite|gltf|obj|tiled|font|image|av|video|ocr|office|import|cook') { return 'asset' }
    if ($low -match 'ui|dialog|input|touch|hrouter|i18n|locale') { return 'ui' }
    if ($low -match 'platform|android|ios|windows|web|mobile') { return 'platform' }
    if ($low -match 'game|quest|inventory|buff|fsm|story|dialogue|save|sceneflow|timer|tween|template|damage|stat|loot') { return 'gameplay' }
    return 'core'
}

function Get-BeKeywordTags([string]$Name, [string]$Group) {
    $low = $Name.ToLowerInvariant()
    $extra = [Collections.Generic.List[string]]::new()
    if ($low -match 'spine') { foreach ($t in @('spine', 'skeletal', 'animation')) { $extra.Add($t) } }
    if ($low -match 'vfx|particle|emitter') { foreach ($t in @('vfx', 'particle')) { $extra.Add($t) } }
    if ($low -match 'audio|sound|voice|music|wwise|lipsync') { foreach ($t in @('audio')) { $extra.Add($t) } }
    if ($low -match 'shader|shadergraph') { foreach ($t in @('shader', 'shadergraph')) { $extra.Add($t) } }
    if ($low -match 'physics|spatial|collision|pathfinding') { foreach ($t in @('physics')) { $extra.Add($t) } }
    if ($low -match 'ui|dialog|panel|dock|input|touch|hrouter') { foreach ($t in @('ui')) { $extra.Add($t) } }
    if ($low -match 'mcp|adapter') { foreach ($t in @('mcp', 'adapter')) { $extra.Add($t) } }
    if ($low -match 'blender|dcc') { foreach ($t in @('dcc', 'blender', '3d')) { $extra.Add($t) } }
    if ($low -match 'pixel|aseprite|sprite') { foreach ($t in @('2d', 'pixel')) { $extra.Add($t) } }
    if ($low -match 'render|postfx|pbr|bloom|srp|apv|occlusion|webgpu|d3d12') { foreach ($t in @('render', 'gpu')) { $extra.Add($t) } }
    if ($low -match 'editor|ide|studio') { foreach ($t in @('editor')) { $extra.Add($t) } }
    if ($low -match 'wang') { foreach ($t in @('wang', 'library')) { $extra.Add($t) } }
    $extra.Add($Group.ToLowerInvariant())
    return @($extra)
}

function Get-BeTagProposal([string]$DirPath, [string]$Root, [string]$Scope) {
    $full = [IO.Path]::GetFullPath($DirPath).TrimEnd([IO.Path]::DirectorySeparatorChar)
    $id = ([IO.Path]::GetRelativePath($Root, $full)).Replace('\', '/')
    $name = Split-Path -Leaf $full
    $group = Get-BeGroupFor $id $name $Scope
    $set = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($t in (Get-BeTokenTags $name)) { [void]$set.Add($t) }
    foreach ($t in (Get-BeKeywordTags $name $group)) { [void]$set.Add($t) }
    [void]$set.Add($Scope.ToLowerInvariant())
    $tags = @($set | Sort-Object | ForEach-Object { $_.ToLowerInvariant() }) -join ';'
    $editorOnly = ($Scope -eq 'authoring' -or $id -eq 'src/editor' -or $id -eq 'tools/ide' -or $name -like 'BlackEngine-IDE-*')
    return [ordered]@{
        id = $id
        name = $name
        scope = $Scope
        group = $group
        tags = $tags
        editor_only = if ($editorOnly) { 'true' } else { 'false' }
        path = $id
        status = 'active'
        notes = "scope=$Scope;self-tag=$id/tags.csv"
    }
}

function Get-BeAiToolRows {
    $rows = @(
        [ordered]@{
            id = 'BlackEngine-VfxStudio'; name = 'BlackEngine Vfx Studio'; scope = 'authoring'; group = 'AI'
            tags = 'ai;vfx;editor-only;texture-assets;prefab;particle;2d;3d;never-packaged'
            editor_only = 'true'; path = 'src/editor/VfxStudio.wang'; status = 'builtin'
            notes = 'tool=tools/vfx-studio.ps1;packaging=never;assets=builtin-editor-only-textures;prefab=vfx_world_{module}_{unique}.prefab;prefab=vfx_ui_{module}_{unique}.prefab;editorOnly=true'
        }
        [ordered]@{
            id = 'BlackEngine-PixelStudio'; name = 'BlackEngine Pixel Studio'; scope = 'authoring'; group = 'AI'
            tags = 'ai;2d;pixel;painting;editor-only;never-packaged'
            editor_only = 'true'; path = 'src/editor/PixelStudio.wang'; status = 'builtin'
            notes = 'tool=tools/pixel-studio.ps1;packaging=never;editorOnly=true'
        }
        [ordered]@{
            id = 'BlackEngine-AudioStudio'; name = 'BlackEngine Audio Studio'; scope = 'authoring'; group = 'AI'
            tags = 'ai;audio;editor-only;never-packaged'
            editor_only = 'true'; path = 'src/editor/AudioStudio.wang'; status = 'builtin'
            notes = 'tool=tools/audio-studio.ps1;packaging=never;editorOnly=true'
        }
        [ordered]@{
            id = 'BlackEngine-AtlasStudio'; name = 'BlackEngine Atlas Studio'; scope = 'authoring'; group = 'AI'
            tags = 'ai;2d;atlas;spritesheet;tileset;editor-only;never-packaged'
            editor_only = 'true'; path = 'src/editor/AtlasStudio.wang'; status = 'builtin'
            notes = 'tool=tools/atlas-studio.ps1;packaging=never;editorOnly=true'
        }
        [ordered]@{
            id = 'BlackEngine-TerrainStudio'; name = 'BlackEngine Terrain Studio'; scope = 'authoring'; group = 'AI'
            tags = 'ai;3d;terrain;heightfield;non-model;editor-only;never-packaged'
            editor_only = 'true'; path = 'src/editor/TerrainStudio.wang'; status = 'builtin'
            notes = 'tool=tools/terrain-studio.ps1;packaging=never;editorOnly=true'
        }
        [ordered]@{
            id = 'BlackEngine-DCC-Blender'; name = 'BlackEngine DCC Blender'; scope = 'authoring'; group = 'AI'
            tags = 'ai;dcc;blender;mcp;3d;adapter;large-3d;quick-install;editor-only'
            editor_only = 'true'; path = 'tools/dcc-blender.ps1'; status = 'adapter'
            notes = 'requires=Blender+MCP;packaging=never;delegates=blender;optional=quick-install;editorOnly=true'
        }
        [ordered]@{
            id = 'BlackEngine-MCP-Tripo'; name = 'BlackEngine MCP Tripo'; scope = 'authoring'; group = 'AI'
            tags = 'ai;mcp;3d;generation;adapter;tripo;editor-only'
            editor_only = 'true'; path = 'tools/mcp-adapters.ps1'; status = 'adapter'
            notes = 'requires=Tripo+MCP;packaging=never;category=3d-generation;editorOnly=true'
        }
        [ordered]@{
            id = 'BlackEngine-MCP-Suno'; name = 'BlackEngine MCP Suno'; scope = 'authoring'; group = 'AI'
            tags = 'ai;mcp;audio;music;generation;adapter;suno;editor-only'
            editor_only = 'true'; path = 'tools/mcp-adapters.ps1'; status = 'adapter'
            notes = 'requires=Suno+MCP;packaging=never;category=music-generation;editorOnly=true'
        }
        [ordered]@{
            id = 'vbuilder'; name = 'vbuilder'; scope = 'authoring'; group = 'AI'
            tags = 'ai;3d;large-3d;native;default-skill;external;skill'
            editor_only = 'false'; path = 'skills/agent-skills/skills/vbuilder/SKILL.md'; status = 'external'
            notes = 'github=https://github.com/neko233-com/vbuilder.git;entry=../vbuilder/src/main.wang;skill=.opencode/skills/vbuilder/SKILL.md;builtin=default-skill;module=BlackEngine-agent-skills'
        }
    )
    return $rows
}

function Get-BeSidecarDirs([string]$Root) {
    $dirs = [Collections.Generic.List[object]]::new()
    foreach ($scope in @('package', 'module', 'tool-dir')) {
        $relBase = switch ($scope) { 'package' { 'packages' } 'module' { 'src' } 'tool-dir' { 'tools' } }
        $base = Join-Path $Root $relBase
        if (!(Test-Path -LiteralPath $base -PathType Container)) { continue }
        foreach ($d in (Get-ChildItem -LiteralPath $base -Directory | Sort-Object Name)) {
            if ($scope -eq 'tool-dir' -and $d.Name -in @('tests', 'examples')) { continue }
            $dirs.Add([ordered]@{ dir = $d.FullName; scope = $scope })
        }
    }
    return @($dirs)
}

function Get-BeDerivedRows([string]$Root) {
    $rows = [Collections.Generic.List[object]]::new()
    foreach ($item in (Get-BeSidecarDirs $Root)) {
        $sidecar = Join-Path $item.dir 'tags.csv'
        $prop = Get-BeTagProposal $item.dir $Root ([string]$item.scope)
        if ([IO.File]::Exists($sidecar)) {
            $s = @(Import-BeTagCsv $sidecar $script:SidecarHeader)[0]
            $prop.group = [string]$s.group
            $prop.tags = [string]$s.tags
            $prop.editor_only = [string]$s.editor_only
            $prop.status = [string]$s.status
            $prop.id = [string]$s.id
            $prop.notes = "scope=$($item.scope);self-tag=$($prop.id)/tags.csv"
        }
        $rows.Add($prop)
    }
    $toolsDir = Join-Path $Root 'tools'
    if (Test-Path -LiteralPath $toolsDir -PathType Container) {
        foreach ($f in (Get-ChildItem -LiteralPath $toolsDir -File -Filter '*.ps1' | Sort-Object Name)) {
            $id = 'tools/' + $f.Name
            $group = Get-BeGroupFor $id $f.BaseName 'tool'
            $set = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            foreach ($t in (Get-BeTokenTags $f.BaseName)) { [void]$set.Add($t) }
            foreach ($t in (Get-BeKeywordTags $f.BaseName $group)) { [void]$set.Add($t) }
            [void]$set.Add('tool'); [void]$set.Add('pwsh')
            $tags = @($set | Sort-Object | ForEach-Object { $_.ToLowerInvariant() }) -join ';'
            $editorOnly = ($f.BaseName -match 'studio|ide|editor|dcc-blender|mcp-adapters')
            $rows.Add([ordered]@{
                id = $id; name = $f.BaseName; scope = 'tool'; group = $group; tags = $tags
                editor_only = if ($editorOnly) { 'true' } else { 'false' }
                path = "tools/$($f.Name)"; status = 'active'
                notes = 'scope=tool;derived-from=tools/*.ps1'
            })
        }
    }
    foreach ($ai in (Get-BeAiToolRows)) { $rows.Add($ai) }
    $sorted = @($rows | Sort-Object -Property @{ Expression = { [string]$_.id } })
    return $sorted
}

function Get-BeMasterPath([string]$Root, [string]$Explicit) {
    if ($Explicit) { return [IO.Path]::GetFullPath($Explicit) }
    return Join-Path $Root 'tools/plugin-tags.csv'
}

function Test-BeRuntimeRefs([string]$Root, [object[]]$Rows) {
    $files = [Collections.Generic.List[string]]::new()
    $main = Join-Path $Root 'src/main.wang'
    if ([IO.File]::Exists($main)) { $files.Add($main) }
    foreach ($rel in @('src/runtime', 'src/core')) {
        $d = Join-Path $Root $rel
        if (Test-Path -LiteralPath $d -PathType Container) {
            foreach ($f in (Get-ChildItem -LiteralPath $d -Filter '*.wang' -File)) { $files.Add($f.FullName) }
        }
    }
    $templates = Join-Path $Root 'templates/sources'
    if (Test-Path -LiteralPath $templates -PathType Container) {
        foreach ($f in (Get-ChildItem -LiteralPath $templates -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -lt 1048576 })) {
            $files.Add($f.FullName)
        }
    }
    $texts = @($files | ForEach-Object { [IO.File]::ReadAllText($_) }) -join "`n"
    $errors = [Collections.Generic.List[string]]::new()
    foreach ($row in $Rows) {
        if ($row.editor_only -cne 'true') { continue }
        $needles = @([string]$row.path, [string]$row.id)
        foreach ($n in $needles) {
            if ($n -and $n.Length -ge 6 -and $texts.Contains($n)) {
                $errors.Add("runtime references editor_only=$($row.id) via '$n'")
            }
        }
    }
    return @($errors)
}

function Invoke-BeTagCheck([string]$Root, [string]$MasterPath) {
    $errors = [Collections.Generic.List[string]]::new()
    if (![IO.File]::Exists($MasterPath)) { return [ordered]@{ ok = $false; errors = @("Missing master CSV: $MasterPath") } }
    try { $master = @(Import-BeTagCsv $MasterPath $script:MasterHeader) }
    catch { return [ordered]@{ ok = $false; errors = @($_.Exception.Message) } }
    $ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($row in $master) {
        if (!$ids.Add([string]$row.id)) { $errors.Add("duplicate id: $($row.id)") }
    }
    try { $derived = @(Get-BeDerivedRows $Root) }
    catch { $derived = @(); $errors.Add($_.Exception.Message) }
    $byId = @{}
    foreach ($row in $master) { $byId[[string]$row.id] = $row }
    $derivedById = @{}
    foreach ($row in $derived) { $derivedById[[string]$row.id] = $row }
    $expectedIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($row in $derived) { [void]$expectedIds.Add([string]$row.id) }

    foreach ($id in $ids) {
        if (!$expectedIds.Contains($id)) { $errors.Add("stale master id: $id") }
    }
    foreach ($id in $expectedIds) {
        if (!$ids.Contains($id)) { $errors.Add("missing master id: $id") }
    }
    foreach ($row in $derived) {
        $id = [string]$row.id
        if (!$byId.ContainsKey($id)) { continue }
        $m = $byId[$id]
        foreach ($field in $script:MasterHeader) {
            if ([string]$m.$field -cne [string]$row.$field) {
                $errors.Add("mismatch $id.$field (master='$($m.$field)', expected='$($row.$field)')")
            }
        }
    }
    foreach ($item in (Get-BeSidecarDirs $Root)) {
        $sc = Join-Path $item.dir 'tags.csv'
        if (![IO.File]::Exists($sc)) { $errors.Add("missing self-tag file: $sc") }
        else {
            try { $null = @(Import-BeTagCsv $sc $script:SidecarHeader)[0] }
            catch { $errors.Add($_.Exception.Message) }
        }
    }
    $aiIds = @(Get-BeAiToolRows | ForEach-Object { $_.id })
    foreach ($aiId in $aiIds) {
        if (!$byId.ContainsKey($aiId)) { $errors.Add("missing AI group entry: $aiId") }
        elseif ($byId[$aiId].group -cne 'AI') { $errors.Add("AI entry group tampered: $aiId") }
    }
    $errors.AddRange([string[]]@(Test-BeRuntimeRefs $Root $master))
    return [ordered]@{
        ok = ($errors.Count -eq 0)
        master = $MasterPath
        count = $master.Count
        packages = @(Get-ChildItem -LiteralPath (Join-Path $Root 'packages') -Directory -ErrorAction SilentlyContinue).Count
        srcDirs = @(Get-ChildItem -LiteralPath (Join-Path $Root 'src') -Directory -ErrorAction SilentlyContinue).Count
        toolScripts = @(Get-ChildItem -LiteralPath (Join-Path $Root 'tools') -File -Filter '*.ps1' -ErrorAction SilentlyContinue).Count
        ai = $aiIds.Count
        errors = @($errors)
    }
}

$root = Get-BeTagRoot $Root
$masterPath = Get-BeMasterPath $root $Master

switch ($Action) {
    'list' {
        $rows = if ([IO.File]::Exists($masterPath)) { @(Import-BeTagCsv $masterPath $script:MasterHeader) } else { @() }
        [ordered]@{ schema = $script:TagSchema; action = 'list'; master = 'tools/plugin-tags.csv'; count = $rows.Count } | ConvertTo-Json -Compress
    }
    'search' {
        if ([string]::IsNullOrWhiteSpace($Query)) { throw '-Action search requires -Query.' }
        $rows = @(Import-BeTagCsv $masterPath $script:MasterHeader)
        $q = $Query.ToLowerInvariant()
        $hits = @($rows | Where-Object {
            ([string]$_.id).ToLowerInvariant().Contains($q) -or
            ([string]$_.name).ToLowerInvariant().Contains($q) -or
            ([string]$_.group).ToLowerInvariant().Contains($q) -or
            ([string]$_.tags).ToLowerInvariant().Contains($q)
        })
        [ordered]@{ schema = $script:TagSchema; action = 'search'; query = $Query; count = $hits.Count; rows = $hits } | ConvertTo-Json -Compress -Depth 6
    }
    'group' {
        if ([string]::IsNullOrWhiteSpace($Group)) { throw '-Action group requires -Group.' }
        $rows = @(Import-BeTagCsv $masterPath $script:MasterHeader)
        $hits = @($rows | Where-Object { [string]$_.group -ieq $Group })
        [ordered]@{ schema = $script:TagSchema; action = 'group'; group = $Group; count = $hits.Count; rows = $hits } | ConvertTo-Json -Compress -Depth 6
    }
    'check' {
        Invoke-BeTagCheck $root $masterPath | ConvertTo-Json -Compress -Depth 6
    }
    'sync' {
        if ($GenerateMissing) {
            foreach ($item in (Get-BeSidecarDirs $root)) {
                $sc = Join-Path $item.dir 'tags.csv'
                if (![IO.File]::Exists($sc)) {
                    $prop = Get-BeTagProposal $item.dir $root ([string]$item.scope)
                    Write-BeTagCsv $sc $script:SidecarHeader @($prop)
                }
            }
        }
        $rows = Get-BeDerivedRows $root
        Write-BeTagCsv $masterPath $script:MasterHeader $rows
        [ordered]@{ ok = $true; action = 'sync'; master = $masterPath; count = $rows.Count } | ConvertTo-Json -Compress
    }
    'add' {
        $target = if ($PluginDir) { $PluginDir } elseif ($Path) { $Path } else { '' }
        if (!$target) { throw '-Action add requires -PluginDir.' }
        $dir = if ([IO.Path]::IsPathRooted($target)) { $target } else { Join-Path $root $target }
        $dir = [IO.Path]::GetFullPath($dir).TrimEnd([IO.Path]::DirectorySeparatorChar)
        if (![IO.Directory]::Exists($dir)) { throw "Plugin directory missing: $dir" }
        $rel = ([IO.Path]::GetRelativePath($root, $dir)).Replace('\', '/')
        $scope = switch -Regex ($rel) { '^packages/' { 'package' } '^src/' { 'module' } default { 'tool-dir' } }
        $prop = Get-BeTagProposal $dir $root $scope
        $sid = if ($Id) { $Id } else { [string]$prop.id }
        $sgroup = if ($Group) { $Group } else { [string]$prop.group }
        $stags = if ($Tags) { $Tags } else { [string]$prop.tags }
        $seditor = $EditorOnly
        $sstatus = if ($Status) { $Status } else { 'active' }
        if ($sgroup -cnotin $script:AllowedGroups) { throw "Unknown group: $sgroup" }
        $tagArr = @($stags -split ';' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })
        if ($tagArr.Count -eq 0) { throw 'Tags must not be empty' }
        $sidecar = [ordered]@{ id = $sid; group = $sgroup; tags = ($tagArr -join ';'); editor_only = $seditor; status = $sstatus }
        Write-BeTagCsv (Join-Path $dir 'tags.csv') $script:SidecarHeader @($sidecar)
        $derived = Get-BeDerivedRows $root
        Write-BeTagCsv $masterPath $script:MasterHeader $derived
        [ordered]@{ ok = $true; action = 'add'; sidecar = (Join-Path $rel 'tags.csv'); master = $masterPath; count = $derived.Count } | ConvertTo-Json -Compress
    }
}
