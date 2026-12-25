#requires -Version 7.7
# Offline deterministic verification for the CSV plugin/authoring-tool tag system.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path $PSScriptRoot -Parent
$script = Join-Path $PSScriptRoot 'plugin-tags.ps1'
$master = Join-Path $PSScriptRoot 'plugin-tags.csv'
$base = Join-Path $root ('build/plugin-tags-tests/' + [Guid]::NewGuid().ToString('N'))
$fixture = Join-Path $base 'repo'
[void][IO.Directory]::CreateDirectory($fixture)
$passed = 0

function Invoke-Tags([string[]]$TagArgs) {
    $pwshBin = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    $out = @(& $pwshBin -NoProfile -NonInteractive -File $script @TagArgs 2>&1 | ForEach-Object { [string]$_ })
    $json = @($out | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
    if ($LASTEXITCODE -ne 0 -or $json.Count -ne 1) { throw "plugin-tags.ps1 $($TagArgs -join ' ') failed: $($out -join ' | ')" }
    return $json[0] | ConvertFrom-Json -DateKind String
}
function Invoke-TagsExpectFailure([string[]]$TagArgs, [string]$Pattern) {
    $pwshBin = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    $out = @(& $pwshBin -NoProfile -NonInteractive -File $script @TagArgs 2>&1 | ForEach-Object { [string]$_ })
    if ($LASTEXITCODE -eq 0) { throw "Expected failure matching $Pattern for: $($TagArgs -join ' ')" }
    $text = $out -join "`n"
    if ($text -notmatch $Pattern) { throw "Unexpected failure (wanted $Pattern): $text" }
}
function Read-CsvRows([string]$Path) {
    return @(Import-Csv -LiteralPath $Path)
}
function Set-CsvField([string]$CsvPath, [string]$RowId, [string]$Field, [string]$Value) {
    $lines = [IO.File]::ReadAllLines($CsvPath)
    $rows = @(Import-Csv -LiteralPath $CsvPath)
    foreach ($r in $rows) {
        if ($r.id -ceq $RowId) { $r.$Field = $Value }
    }
    $out = [Collections.Generic.List[string]]::new()
    $out.Add($lines[0])
    foreach ($r in $rows) {
        $vals = @($r.PSObject.Properties | ForEach-Object { '"' + ([string]$_.Value).Replace('"', '""') + '"' })
        $out.Add($vals -join ',')
    }
    [IO.File]::WriteAllText($CsvPath, (($out -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
}

try {
    # 1. Live master CSV schema, size, unique ids, AI group entries.
    $list = Invoke-Tags @('-Action', 'list')
    if ($list.schema -cne 'blackengine.plugin-tags/1' -or $list.master -cne 'tools/plugin-tags.csv' -or $list.count -lt 200) {
        throw "Master list mismatch: $($list | ConvertTo-Json -Compress)"
    }
    $header = (@([IO.File]::ReadAllLines($master))[0]).TrimStart([char]0xFEFF)
    if ($header -cne 'id,name,scope,group,tags,editor_only,path,status,notes') { throw "Master header mismatch: $header" }
    $rows = Read-CsvRows $master
    $ids = @($rows | ForEach-Object { $_.id })
    if (@($ids | Select-Object -Unique).Count -ne $rows.Count) { throw 'Duplicate ids in master CSV' }
    foreach ($row in $rows) {
        if ($row.editor_only -cnotin @('true', 'false')) { throw "Invalid editor_only for $($row.id)" }
        if ($row.tags -notmatch '^[a-z0-9;._-]+$') { throw "Invalid tags for $($row.id): $($row.tags)" }
        if ($row.group -eq 'misc' -or [string]::IsNullOrWhiteSpace($row.group)) { throw "Bad group for $($row.id)" }
    }
    $passed += 2

    # 2. AI group entries + search/group commands on live repo.
    $ai = Invoke-Tags @('-Action', 'group', '-Group', 'AI')
    $aiIds = @($ai.rows | ForEach-Object { $_.id })
    foreach ($need in @('BlackEngine-VfxStudio', 'BlackEngine-PixelStudio', 'BlackEngine-AudioStudio',
            'BlackEngine-DCC-Blender', 'BlackEngine-MCP-Tripo', 'BlackEngine-MCP-Suno', 'vbuilder')) {
        if ($need -cnotin $aiIds) { throw "Missing AI group entry: $need" }
    }
    if ($ai.count -ne 9) { throw "AI group count mismatch: $($ai.count)" }
    $vfx = @($ai.rows | Where-Object { $_.id -ceq 'BlackEngine-VfxStudio' })[0]
    if ($vfx.editor_only -cne 'true' -or $vfx.status -cne 'builtin' -or
        !$vfx.notes.Contains('vfx_world_{module}_{unique}.prefab') -or
        !$vfx.notes.Contains('vfx_ui_{module}_{unique}.prefab')) {
        throw 'BlackEngine-VfxStudio metadata mismatch'
    }
    $spineHits = Invoke-Tags @('-Action', 'search', '-Query', 'spine')
    if ($spineHits.count -lt 2 -or @($spineHits.rows | Where-Object { $_.id -eq 'packages/spine43' }).Count -ne 1) {
        throw "Search spine mismatch: $($spineHits.count)"
    }
    $passed += 3

    # 3. All live packages/* have self tags.csv and matching master row.
    $pkgDirs = @(Get-ChildItem -LiteralPath (Join-Path $root 'packages') -Directory)
    if ($pkgDirs.Count -lt 100) { throw "Unexpectedly few packages: $($pkgDirs.Count)" }
    foreach ($d in $pkgDirs) {
        $sc = Join-Path $d.FullName 'tags.csv'
        if (![IO.File]::Exists($sc)) { throw "Missing self-tag file: $sc" }
        $s = @(Import-Csv -LiteralPath $sc)[0]
        if ((@($s.PSObject.Properties.Name) -join ',') -cne 'id,group,tags,editor_only,status') {
            throw "Bad self-tag header: $sc"
        }
        $m = @($rows | Where-Object { $_.id -ceq $s.id })
        if ($m.Count -ne 1 -or $m[0].group -cne $s.group -or $m[0].tags -cne $s.tags -or
            $m[0].editor_only -cne $s.editor_only -or $m[0].status -cne $s.status) {
            throw "Master/self mismatch for $($s.id)"
        }
    }
    $passed++

    # 4. Build isolated structural fixture from live layout (empty dirs/files only).
    foreach ($d in (Get-ChildItem -LiteralPath (Join-Path $root 'packages') -Directory)) {
        [void][IO.Directory]::CreateDirectory((Join-Path $fixture ('packages/' + $d.Name)))
    }
    foreach ($d in (Get-ChildItem -LiteralPath (Join-Path $root 'src') -Directory)) {
        [void][IO.Directory]::CreateDirectory((Join-Path $fixture ('src/' + $d.Name)))
    }
    foreach ($d in (Get-ChildItem -LiteralPath (Join-Path $root 'tools') -Directory)) {
        [void][IO.Directory]::CreateDirectory((Join-Path $fixture ('tools/' + $d.Name)))
    }
    foreach ($f in (Get-ChildItem -LiteralPath (Join-Path $root 'tools') -File -Filter '*.ps1')) {
        [IO.File]::WriteAllText((Join-Path $fixture ('tools/' + $f.Name)), '', [Text.UTF8Encoding]::new($false))
    }
    $fixMaster = Join-Path $fixture 'tools/plugin-tags.csv'
    $synced = Invoke-Tags @('-Action', 'sync', '-GenerateMissing', '-Root', $fixture, '-Master', $fixMaster)
    if (!$synced.ok -or $synced.count -lt 200) { throw "Fixture sync count too low: $($synced.count)" }
    $checked = Invoke-Tags @('-Action', 'check', '-Root', $fixture, '-Master', $fixMaster)
    if (!$checked.ok -or $checked.errors.Count -ne 0) { throw "Fixture check failed: $($checked.errors -join ' | ')" }
    $syncRows = Read-CsvRows $fixMaster
    $sortedIds = (@($syncRows | Sort-Object id | ForEach-Object { $_.id }) -join "`n")
    $actualIds = (@($syncRows | ForEach-Object { $_.id }) -join "`n")
    if ($sortedIds -cne $actualIds) { throw 'Master CSV is not sorted by id' }
    $passed += 3

    # 5. add creates/updates one plugin self-tag and syncs master.
    $added = Invoke-Tags @('-Action', 'add', '-Root', $fixture, '-Master', $fixMaster,
        '-PluginDir', (Join-Path $fixture 'packages/vfx'), '-Group', 'AI', '-Tags', 'ai;vfx;particle', '-EditorOnly', 'true')
    if (!$added.ok) { throw "add failed: $($added | ConvertTo-Json -Compress)" }
    $scText = [IO.File]::ReadAllText((Join-Path $fixture 'packages/vfx/tags.csv'))
    $scRow = @(Import-Csv -LiteralPath (Join-Path $fixture 'packages/vfx/tags.csv'))[0]
    if ((($scText -split "`n")[0]) -cne 'id,group,tags,editor_only,status' -or
        $scRow.id -cne 'packages/vfx' -or $scRow.group -cne 'AI' -or $scRow.tags -cne 'ai;vfx;particle' -or
        $scRow.editor_only -cne 'true' -or $scRow.status -cne 'active') {
        throw "add wrote wrong sidecar: $scText"
    }
    $checkAfterAdd = Invoke-Tags @('-Action', 'check', '-Root', $fixture, '-Master', $fixMaster)
    if (!$checkAfterAdd.ok) { throw "check after add failed: $($checkAfterAdd.errors -join ' | ')" }
    $passed += 2

    # 6. CSV-safe quoting and parsing of commas inside fields.
    $origMasterText = [IO.File]::ReadAllText($fixMaster)
    $origSidecarText = [IO.File]::ReadAllText((Join-Path $fixture 'packages/vfx/tags.csv'))
    $quotePath = Join-Path $base 'quote-test.csv'
    $quoteCsv = 'id,name,scope,group,tags,editor_only,path,status,notes' + "`n" +
        '"id,with,comma",Name,authoring,AI,ai;vfx,true,src/editor/VfxStudio.wang,builtin,"notes,with,comma"' + "`n"
    [IO.File]::WriteAllText($quotePath, $quoteCsv, [Text.UTF8Encoding]::new($false))
    $quotedRows = Read-CsvRows $quotePath
    if ($quotedRows.Count -ne 1 -or $quotedRows[0].id -cne 'id,with,comma' -or $quotedRows[0].notes -cne 'notes,with,comma') {
        throw 'CSV quoted comma did not round-trip'
    }
    $passed++

    # 7. Tamper rejection on temp fixture.

    Set-CsvField $fixMaster 'BlackEngine-VfxStudio' 'group' 'ui'
    $tamperAi = Invoke-Tags @('-Action', 'check', '-Root', $fixture, '-Master', $fixMaster)
    if ($tamperAi.ok -or ($tamperAi.errors -join ' ') -notmatch 'AI entry group tampered') { throw 'Tampered AI group was accepted' }
    [IO.File]::WriteAllText($fixMaster, $origMasterText, [Text.UTF8Encoding]::new($false))

    [IO.File]::WriteAllText((Join-Path $fixture 'packages/vfx/tags.csv'), "id,wrong,header`n", [Text.UTF8Encoding]::new($false))
    $tamperHeader = Invoke-Tags @('-Action', 'check', '-Root', $fixture, '-Master', $fixMaster)
    if ($tamperHeader.ok -or ($tamperHeader.errors -join ' ') -notmatch 'Invalid CSV header') { throw 'Malformed sidecar CSV was accepted' }
    [IO.File]::WriteAllText((Join-Path $fixture 'packages/vfx/tags.csv'), $origSidecarText, [Text.UTF8Encoding]::new($false))

    Set-CsvField (Join-Path $fixture 'packages/vfx/tags.csv') 'packages/vfx' 'group' 'render'
    $tamperSidecar = Invoke-Tags @('-Action', 'check', '-Root', $fixture, '-Master', $fixMaster)
    if ($tamperSidecar.ok -or ($tamperSidecar.errors -join ' ') -notmatch 'mismatch packages/vfx.group') { throw 'Tampered sidecar group was accepted' }
    [IO.File]::WriteAllText((Join-Path $fixture 'packages/vfx/tags.csv'), $origSidecarText, [Text.UTF8Encoding]::new($false))

    [IO.File]::WriteAllText($fixMaster, $origMasterText + ($origMasterText -split "`n")[1] + "`n", [Text.UTF8Encoding]::new($false))
    $tamperDup = Invoke-Tags @('-Action', 'check', '-Root', $fixture, '-Master', $fixMaster)
    if ($tamperDup.ok -or ($tamperDup.errors -join ' ') -notmatch 'duplicate id') { throw 'Duplicate master id was accepted' }
    [IO.File]::WriteAllText($fixMaster, $origMasterText, [Text.UTF8Encoding]::new($false))

    [IO.File]::WriteAllText($fixMaster, $origMasterText + '"unclosed,group' + "`n", [Text.UTF8Encoding]::new($false))
    $tamperQuotes = Invoke-Tags @('-Action', 'check', '-Root', $fixture, '-Master', $fixMaster)
    if ($tamperQuotes.ok -or ($tamperQuotes.errors -join ' ') -notmatch 'Unbalanced CSV quotes') { throw 'Unbalanced CSV quotes were accepted' }
    [IO.File]::WriteAllText($fixMaster, $origMasterText, [Text.UTF8Encoding]::new($false))

    [IO.File]::WriteAllText((Join-Path $fixture 'src/main.wang'), '// uses src/editor/VfxStudio.wang' + "`n", [Text.UTF8Encoding]::new($false))
    $tamperRuntime = Invoke-Tags @('-Action', 'check', '-Root', $fixture, '-Master', $fixMaster)
    if ($tamperRuntime.ok -or ($tamperRuntime.errors -join ' ') -notmatch 'runtime references editor_only') {
        throw 'Runtime reference to editor_only path was accepted'
    }
    $passed += 6

    # 8. Live check after deterministic sync (headless, no writes outside owned files).
    $null = Invoke-Tags @('-Action', 'sync')
    $live = Invoke-Tags @('-Action', 'check')
    if (!$live.ok -or $live.packages -lt 100 -or $live.ai -ne 9 -or $live.errors.Count -ne 0) {
        throw "Live check failed: $($live | ConvertTo-Json -Compress)"
    }
    if ((Test-Path -LiteralPath (Join-Path $root 'tools/ai-tools.json')) -or
        (Test-Path -LiteralPath (Join-Path $root 'tools/ai-tools.ps1'))) {
        throw 'Deprecated AI JSON registry files must not be created'
    }
    $passed += 2

    [ordered]@{ ok = $true; passed = $passed; entries = $live.count; packages = $live.packages; ai = $live.ai; suite = 'plugin-tags' } | ConvertTo-Json -Compress
} finally {
    if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }
}
