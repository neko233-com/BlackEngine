#requires -Version 7.5
param([string]$Svg="$PSScriptRoot/../assets/branding/app.svg",[string]$CacheRoot,
      [string]$OutDir="$PSScriptRoot/../build/icons")
$ErrorActionPreference='Stop'
$file=Get-Item -LiteralPath $Svg
if ($file.PSIsContainer -or $file.Length -gt 262144) { throw 'Expected SVG <= 256 KiB' }
$settings=[Xml.XmlReaderSettings]::new()
$settings.DtdProcessing='Prohibit'
$settings.XmlResolver=$null
$settings.MaxCharactersInDocument=262144
$xml=[Xml.XmlDocument]::new()
$xml.XmlResolver=$null
$source=[IO.File]::OpenRead($file.FullName)
try {
    $reader=[Xml.XmlReader]::Create($source,$settings)
    try { $xml.Load($reader) } finally { $reader.Dispose() }
} finally { $source.Dispose() }
if ($xml.DocumentElement.Name -cne 'svg' -or $xml.SelectSingleNode('//processing-instruction()')) { throw 'Expected plain SVG' }
$elements=$xml.SelectNodes('//*')
if ($elements.Count -gt 2048) { throw 'Too many SVG elements' }
foreach ($el in $elements) {
    if ($el.NamespaceURI -cne 'http://www.w3.org/2000/svg' -or
        $el.Name -cnotin 'svg','g','defs','rect','circle','ellipse','line','path','polygon','polyline','linearGradient','radialGradient','stop','title','desc') {
        throw "Unsupported SVG element: $($el.Name)"
    }
    if ($el.Name -ceq 'svg' -and $el -ne $xml.DocumentElement) { throw 'Nested SVG' }
    foreach ($attr in $el.Attributes) {
        if ($attr.Name -cnotin 'xmlns','id','viewBox','x','y','width','height','cx','cy','r','rx','ry','d','points','transform','x1','x2','y1','y2','fx','fy','gradientUnits','gradientTransform','offset','stop-color','stop-opacity','opacity','fill','fill-rule','fill-opacity','stroke','stroke-width','stroke-opacity','stroke-linecap','stroke-linejoin','stroke-miterlimit','stroke-dasharray','stroke-dashoffset','version') {
            throw "Unsupported SVG attribute: $($attr.Name)"
        }
        if ($attr.Value -match 'url|\\' -and $attr.Value -cnotmatch '^url\(#[a-zA-Z_][a-zA-Z0-9_.-]*\)$') { throw 'Non-local SVG resource' }
    }
}
if ($CacheRoot) {
    # All targets consume the same validated icon set. Avoid running the
    # rasterizer again on a platform switch. Do not trust manifest paths.
    $svgHash=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($xml.DocumentElement.OuterXml)))
    $recipe=$svgHash+(Get-FileHash "$PSScriptRoot/icons/render.mjs").Hash+(Get-FileHash "$PSScriptRoot/icons/package-lock.json").Hash
    $key=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::ASCII.GetBytes($recipe)))
    $folder=[IO.Directory]::CreateDirectory($CacheRoot)
    if ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Linked icon cache root'}
    $OutDir=Join-Path $folder.FullName $key
    if ([IO.Directory]::Exists($OutDir)) {
        if ([IO.File]::GetAttributes($OutDir) -band [IO.FileAttributes]::ReparsePoint) {throw 'Linked icon cache entry'}
        $manifest=Get-Item -LiteralPath "$OutDir/icons.json" -Force
        if ($manifest.LinkType -or $manifest.Length -gt 8192) {throw 'Invalid icon cache manifest'}
        $record=Get-Content -LiteralPath $manifest.FullName -Raw | ConvertFrom-Json -AsHashtable
        $names=@('apple-1024.png','app.ico')+@(16,24,32,48,64,72,96,128,144,192,256,512,1024 | ForEach-Object {"icon-$_.png"})
        if ($record.format -cne 'be.icons/1' -or $record.source -cne $svgHash -or
            $record.files.Count -ne $names.Count -or [IO.Directory]::GetFileSystemEntries($OutDir).Count -ne 1+$names.Count) {
            throw 'Invalid icon cache inventory'
        }
        foreach($name in $names){
            $cached=Get-Item -LiteralPath "$OutDir/$name" -Force
            if($cached.PSIsContainer -or $cached.LinkType -or (Get-FileHash $cached.FullName).Hash -ne $record.files[$name]){
                throw "Invalid cached icon: $name"
            }
        }
        return $OutDir
    }
}
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
$parent=[IO.Directory]::CreateDirectory((Split-Path -Parent $dest)).FullName
$tmp=Join-Path $parent ('.be-icons-'+[guid]::NewGuid().ToString('N'))
$backup="$tmp-old"
$published=$false
[void][IO.Directory]::CreateDirectory($tmp)
try {
    # Render the validated document, never reopen an untrusted source path.
    [IO.File]::WriteAllText("$tmp/source.svg",$xml.DocumentElement.OuterXml)
    $renderer="$PSScriptRoot/icons/render.mjs"
    if ([IO.File]::Exists("$PSScriptRoot/../distribution.json")) {
        . "$PSScriptRoot/wang.ps1"
        . "$PSScriptRoot/bootstrap/runtime.ps1"
        . "$PSScriptRoot/player-host.ps1"
        $renderer=Get-BeIconRenderer $PSScriptRoot
    }
    node $renderer $tmp
    if ($LASTEXITCODE) { throw 'Icon render failed. Run npm ci --prefix tools/icons --ignore-scripts with Node 22.15+.' }
    Remove-Item -LiteralPath "$tmp/source.svg"
    if (Test-Path -LiteralPath $dest) {
        $old=Get-Item -LiteralPath $dest
        if (!$old.PSIsContainer -or $old.LinkType) { throw 'Invalid icon output folder' }
        $entries=@(Get-ChildItem -LiteralPath $dest -Force)
        if ($entries.Count) {
            $previous=Get-Content -Raw -LiteralPath "$dest/icons.json" | ConvertFrom-Json -AsHashtable
            if ($previous.format -cne 'be.icons/1') { throw 'Not an icon folder' }
            foreach ($entry in $entries) {
                if ($entry.LinkType -or $entry.PSIsContainer -or !(Test-Path -LiteralPath "$tmp/$($entry.Name)") -or
                    ($entry.Name -cne 'icons.json' -and (Get-FileHash -LiteralPath $entry.FullName).Hash -ne $previous.files[$entry.Name])) {
                    throw 'Refusing to replace unrelated or modified output'
                }
            }
        }
        [IO.Directory]::Move($old.FullName,$backup)
    }
    try { [IO.Directory]::Move($tmp,$dest) } catch {
        if (Test-Path -LiteralPath $backup) { [IO.Directory]::Move($backup,$dest) }
        throw
    }
    $published=$true
    if ($CacheRoot) {return $dest}
    "Icons: $dest"
} finally {
    foreach ($path in @($tmp,$backup)) {
        if ($path -eq $backup -and !$published) { continue }
        if (Test-Path -LiteralPath $path) {
            $dir=Get-Item -LiteralPath $path
            if (!$dir.LinkType -and $dir.Parent.FullName -eq $parent -and $dir.Name -match '^\.be-icons-[0-9a-f]{32}(-old)?$') {
                Get-ChildItem -LiteralPath $dir.FullName -File | ForEach-Object { Remove-Item -LiteralPath $_.FullName }
                [IO.Directory]::Delete($dir.FullName)
            }
        }
    }
}
