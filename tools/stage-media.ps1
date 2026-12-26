#requires -Version 7.7
# Project media is opt-in. Copy only declared assets, never the settings file
# or arbitrary project paths. No network requests are made while staging.
function Get-BeMediaFile([string]$Project,[string]$Source,[long]$Limit) {
    if ($Source -cnotmatch '\Aassets/(?:[\p{L}\p{N}_-][\p{L}\p{N}._ -]*/)*[\p{L}\p{N}_-][\p{L}\p{N}._ -]*\z') {
        throw 'Expected a relative media path under assets/'
    }
    $path=$Project
    foreach ($part in $Source.Split('/')) {
        if ($part.EndsWith('.') -or $part.EndsWith(' ')) {throw 'Invalid media path'}
        $path=Join-Path $path $part
        $file=Get-Item -LiteralPath $path -Force
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Linked media input'}
    }
    if ($file.PSIsContainer -or $file.Length -lt 12 -or $file.Length -gt $Limit -or
        (!$IsWindows -and $file.UnixStat.ItemType -ne 'File')) {throw 'Invalid media file size or type'}
    Assert-BePlayerInput $file.FullName
    $file.FullName
}
function Copy-BePlayerMedia([string]$Project,[string]$Stage){
    if (!$Project) {return}
    $projectRoot=(Get-Item -LiteralPath $Project -Force)
    if (!$projectRoot.PSIsContainer -or $projectRoot.LinkType) {throw 'Expected a regular media project'}
    $settings=Join-Path $projectRoot.FullName 'media.settings.json'
    if (!(Test-Path -LiteralPath $settings)) {return}
    $inputFile=Get-Item -LiteralPath $settings -Force
    if ($inputFile.LinkType -or $inputFile.PSIsContainer -or $inputFile.Length -gt 16384) {throw 'Invalid media.settings.json'}
    $config=Get-Content -LiteralPath $settings -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if ($config.format -cne 'be.media/1' -or @($config.Keys | Where-Object {$_ -cnotin 'format','cursor','video'}).Count) {
        throw 'Expected be.media/1'
    }
    $out=[ordered]@{format='be.media/1'}
    if ($config.Contains('cursor')) {
        $c=$config.cursor
        if ($c -isnot [Collections.IDictionary] -or $c.source -isnot [string] -or
            @($c.Keys | Where-Object {$_ -cnotin 'source','x','y','fallback'}).Count) {throw 'Invalid cursor'}
        $ext=[IO.Path]::GetExtension($c.source).ToLowerInvariant()
        if ($ext -notin '.png','.webp') {throw 'Cursor must be PNG or WebP'}
        $path=Get-BeMediaFile $projectRoot.FullName $c.source 1MB
        $file="be-cursor$ext"
        $x=$c['x'] ?? 0; $y=$c['y'] ?? 0; $fallback=$c['fallback'] ?? 'default'
        if ($x -isnot [long] -and $x -isnot [int] -or $y -isnot [long] -and $y -isnot [int] -or
            $x -lt 0 -or $x -gt 127 -or $y -lt 0 -or $y -gt 127 -or
            $fallback -cnotin 'default','pointer','crosshair','grab','text','move') {throw 'Invalid cursor hotspot or fallback'}
        [IO.File]::Copy($path,"$Stage/$file")
        $out.cursor=@{source=$file;x=$x;y=$y;fallback=$fallback}
        $file
    }
    if ($config.Contains('video')) {
        $v=$config.video
        if ($v -isnot [Collections.IDictionary] -or $v.source -isnot [string] -or
            @($v.Keys | Where-Object {$_ -cnotin 'source','autoplay','loop','muted'}).Count) {throw 'Invalid video'}
        $source=$v.source
        if ($source -match '^https?://') {
            $url=[Uri]::new($source,[UriKind]::Absolute)
            if ($url.UserInfo -or $url.Query -or $url.Fragment -or !$url.AbsolutePath.EndsWith('.mp4',[StringComparison]::OrdinalIgnoreCase)) {
                throw 'Package only public .mp4 URLs without credentials or query parameters'
            }
            $source=$url.AbsoluteUri
        } else {
            if ($source -notmatch '\.mp4\z') {throw 'Expected MP4'}
            $path=Get-BeMediaFile $projectRoot.FullName $source 256MB
            $source='be-video.mp4'
            [IO.File]::Copy($path,"$Stage/$source")
            $f=[IO.File]::OpenRead("$Stage/$source")
            try { $head=[byte[]]::new(12); $f.ReadExactly($head) } finally {$f.Dispose()}
            if ([Text.Encoding]::ASCII.GetString($head,4,4) -cne 'ftyp') {throw 'Invalid MP4 container'}
            $source
        }
        $out.video=@{source=$source}
        foreach ($option in 'muted','autoplay','loop') {
            if ($v.Contains($option) -and $v[$option] -isnot [bool]) {throw "Expected boolean video.$option"}
            $out.video[$option]=$v[$option] ?? $false
        }
    }
    [IO.File]::WriteAllText("$Stage/be-media.json",($out|ConvertTo-Json -Depth 4 -Compress))
    'be-media.json'
}
