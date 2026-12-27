#requires -Version 7.5
# Shared by the local Web and mobile exporters. Dot-source only from trusted tools.
. "$PSScriptRoot/player-boundary.ps1"
function Invoke-LocalExport([string]$Project,[string]$Format,[scriptblock]$BuildPlayer) {
    function Check-Directory([string]$Path) {
        for ($dir=$Path; $dir; $dir=[IO.Path]::GetDirectoryName($dir)) {
            $attr=[IO.File]::GetAttributes($dir)
            if ($attr -band [IO.FileAttributes]::ReparsePoint) { throw "Linked $Format export path: $dir" }
            if (!($attr -band [IO.FileAttributes]::Directory)) { throw "Expected a directory: $dir" }
        }
    }
    function Check-Stage {
        Check-Directory $stage
        foreach ($file in Get-ChildItem -LiteralPath $stage -Force) {
            if ($file.PSIsContainer -or $file.LinkType -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Unexpected item in $Format export: $($file.Name)"
            }
        }
    }

    $Project=(Get-Item -LiteralPath $Project -Force).FullName
    Check-Directory $Project
    foreach ($part in 'src','assets') {
        $dir=Join-Path $Project $part
        Check-Directory $dir
        foreach ($item in Get-ChildItem -LiteralPath $dir -Force -Recurse) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint -or $item.LinkType) {
                throw "Linked $Format export input: $($item.FullName)"
            }
        }
    }
    $identity=& "$PSScriptRoot/player-identity.ps1" -Project $Project -RequireGraph
    $meta=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable
    if ($meta['template'] -cnotin 'demo2d','demo3d' -or $meta['gameplay'] -cnotin @('src/gameplay.wang','src/GamePlay.wang')) {
        throw "$Format export requires a GPU gameplay project"
    }
    $digest=$null
    $post=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$digest)
    $build=Join-Path $Project 'build'
    if (![IO.Path]::Exists($build)) { [void][IO.Directory]::CreateDirectory($build) }
    Check-Directory $build
    $id=[guid]::NewGuid().ToString('N')
    $dest=Join-Path $build "$Format-$id"
    $stage=Join-Path $build ".be-$Format-$id"
    $null=New-Item -ItemType Directory -Path $stage
    try {
        $report=& $BuildPlayer
        if ($report -isnot [string]) { throw 'Expected one build report' }
        Check-Stage
        $confirmed=$null
        $null=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$confirmed)
        if ($confirmed -cne $digest) { throw "assets/post.json changed during $Format export" }
        Assert-BePlayerTree $stage -NoSources
        [IO.Directory]::Move($stage,$dest)
        $report
    } finally {
        if ([IO.Directory]::Exists($stage)) {
            # Only our unique, flat staging folder can be discarded after a failed build.
            Check-Stage
            foreach ($file in [IO.Directory]::EnumerateFiles($stage)) { [IO.File]::Delete($file) }
            [IO.Directory]::Delete($stage)
        }
    }
}
