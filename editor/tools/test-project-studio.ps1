#requires -Version 7.7
# Exercise the native Editor protocol against a fresh template.
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot)
. "$root/scripts/guard.ps1"
$run=New-BeRunCache
try {
    $project="$($run.FullName)/game"
    & "$root/tools/templates.ps1" -Action Create -Id demo2d -Project $project | Out-Null
    Push-Location "$root/editor"
    try {
        $bin=Invoke-BeBuildBin -Wang (Get-Wang) -Entry src/main.wang -Root "$root/editor" -LockedEditor -RequireOwnership -OutDir "$($run.FullName)/bin" -TimeoutSeconds 420 -SlotWaitSeconds 30 -ExtraArgs @('--backend','native','--no-plugins')
    } finally { Pop-Location }
    function Invoke-StudioCase([string[]]$Options,[int]$Code=0) {
        $argv=@('--engine',$root,'--project',$project)+$Options
        Push-Location $project
        try {
            try {
                $lines=@(Invoke-BeProcess $bin.Exe.FullName $argv 60 -EditorShell)
            } catch {
                if ($Code -and $_.Exception.Data['BlackEngine.EditorExit'] -eq $Code) {return}
                throw
            }
            if ($Code -or $lines.Count -ne 1) {throw "Unexpected result for $Options"}
            $lines[0] | ConvertFrom-Json
        } finally {Pop-Location}
    }
    function Test-StudioWrite($Recipe) {
        $file="$project/$($Recipe.out)"
        $before=if(Test-Path -LiteralPath $file){(Get-FileHash -LiteralPath $file).Hash}else{'missing'}
        $params=@('studio','--recipe',($Recipe | ConvertTo-Json -Depth 10 -Compress))
        $plan=Invoke-StudioCase (@('--preview')+$params)
        $after=if(Test-Path -LiteralPath $file){(Get-FileHash -LiteralPath $file).Hash}else{'missing'}
        if (!$plan.preview -or $plan.revision -ne $before -or $before -ne $after) {throw "Preview changed $file"}
        $apply=@('--patch')+$params+@('--expect',$plan.revision,'--expect-next',$plan.nextRevision)
        $saved=Invoke-StudioCase $apply
        if ($saved.preview -or $saved.revision -ne $plan.nextRevision -or (Get-FileHash -LiteralPath $file).Hash -ne $plan.nextRevision) {throw "Unexpected bytes for $file"}
        if ($plan.revision -ne $plan.nextRevision) {Invoke-StudioCase $apply 3}
    }
    $catalog=Invoke-StudioCase @('--inspect','studio')
    if ($catalog.studios.Count -ne 7) {throw 'Missing Studio entry'}
    foreach($recipe in $catalog.examples){Test-StudioWrite $recipe}
    [IO.File]::WriteAllBytes("$project/assets/timed.gif",[Convert]::FromHexString('47494638396102000100800000ff0000ffffff21ff0b4e45545343415045322e30030100000021f90408050000002c000000000100010000020244010021f90400070000002c01000000010001000002024c01003b'))
    Test-StudioWrite @{studio='pixel';source='assets/timed.gif';frame=1;out='assets/frame.png'}
    Test-StudioWrite @{studio='atlas';source='assets/timed.gif';columns=2;out='assets/animation.png'}
    Invoke-StudioCase @('--preview','studio','--recipe','{"studio":"pixel","source":"assets/timed.gif","frame":2,"out":"assets/extra.png"}') 2
    Test-StudioWrite @{studio='pixel';source='assets/icon_star.png';out='assets/icon.svg'}
    Test-StudioWrite @{studio='tiled';tileset='assets/icon_star.png';tileSize=8;out='assets/tiles.tmj';ops=@(@{op='point';x=1;y=1;gid=3})}
    $map=Get-Content -Raw "$project/assets/tiles.tmj" | ConvertFrom-Json
    if ($map.tilesets[0].tilecount -ne 4 -or $map.layers[0].data[17] -ne 3) {throw 'Expected project tileset and painted tile'}
    $edit=@{studio='tiled';source='assets/tiles.tmj';out='assets/tiles.tmj';ops=@(@{op='erase';x=1;y=1})}
    Test-StudioWrite $edit
    $current=(Get-FileHash "$project/assets/tiles.tmj").Hash.ToLowerInvariant()
    Invoke-StudioCase @('--patch','studio','--recipe',($edit | ConvertTo-Json -Compress),'--expect',$current,'--expect-next',('0'*64)) 3
    foreach($bad in @(
        '{"studio":"pixel","out":"assets/../icon.png"}',
        '{"studio":"pixel","out":"assets/icon_star.png","opz":[]}',
        '{"studio":"pixel","out":"assets/icon_star.png","ops":[{"op":"point","x":-1,"y":0,"rgb":0}]}',
        '{"studio":"aseprite","out":"assets/star.aseprite"}',
        '{"studio":"tiled","out":"assets/game.graph.json"}'
    )) {Invoke-StudioCase @('--preview','studio','--recipe',$bad) 2}
    if ($current -ne (Get-FileHash "$project/assets/tiles.tmj").Hash) {throw 'Stale write changed the map'}
    if (!$IsWindows) {
        $outside=[IO.Directory]::CreateDirectory("$($run.FullName)/outside")
        $link=[IO.Directory]::CreateSymbolicLink("$project/assets/linked",$outside.FullName)
        try {
            Invoke-StudioCase @('--preview','studio','--recipe','{"studio":"pixel","out":"assets/linked/icon.png"}') 2
        } finally { $link.Delete() }
    }
    'Project Studio passed (7 tools, SVG, tileset, in-place edit, conflicts and invalid inputs)'
} finally {Close-BeRunCache $run}
