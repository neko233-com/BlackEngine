#requires -Version 7.7
# Asset import uses an existing recent Node or an isolated, verified release.
function Get-BePlayerNode([switch]$Ensure) {
    $candidate=Get-Command node -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($candidate) {
        $version=& $candidate.Source --version
        if ($LASTEXITCODE -eq 0 -and $version -match '^v(\d+\.\d+\.\d+)$' -and [version]$Matches[1] -ge [version]'22.15.0') { return $candidate.Source }
    }
    $hashes=@{
        'darwin-arm64'='5ed4db0fcf1eaf84d91ad12462631d73bf4576c1377e192d222e48026a902640'
        'win-x64'='c97fa376d2becdc8863fcd3ca2dd9a83a9f3468ee7ccf7a6d076ec66a645c77a'
        'linux-x64'='c33c39ed9c80deddde77c960d00119918b9e352426fd604ba41638d6526a4744'
        'linux-arm64'='25ba95dfb96871fa2ef977f11f95ea90818c8fa15c0f2110771db08d4ba423be'
    }
    $target=(Get-BeBootstrapTarget).Replace('windows','win').Replace('macos','darwin')
    if (!$hashes.ContainsKey($target)) {throw "Node is not available for $target"}
    $id="node-v22.22.0-$target"
    $name=if ($IsWindows) {"$id.zip"} else {"$id.tar.gz"}
    $parent=Join-Path (Get-BeInstalledData) 'host'
    $homeDir=Join-Path $parent $id
    $path=if ($IsWindows) {'node.exe'} else {'bin/node'}
    Assert-BeRuntimePath $homeDir
    if ([IO.Directory]::Exists($homeDir)) {
        if ((Get-BeRuntimeHash "$homeDir/$path") -cne [IO.File]::ReadAllText("$homeDir/be-node.sha256")) {throw 'Damaged managed Node runtime'}
        return "$homeDir/$path"
    }
    if (!$Ensure) {return ''}
    if ($env:BLACKENGINE_OFFLINE -eq '1') {throw 'Install Node 22.15+ or prepare desktop support online first'}
    $work=[IO.Directory]::CreateDirectory("$parent/.node-$([guid]::NewGuid().ToString('N'))").FullName
    try {
        Save-BeRuntimeAsset ([uri]'https://nodejs.org/dist/v22.22.0/') @{file=$name;bytes=0} "$work/$name" $false
        if ((Get-BeRuntimeHash "$work/$name") -cne $hashes[$target]) {throw 'Node release checksum mismatch'}
        if ($IsWindows) { [IO.Compression.ZipFile]::ExtractToDirectory("$work/$name",$work) }
        else {
            & /usr/bin/tar -xzf "$work/$name" -C $work
            if ($LASTEXITCODE) {throw 'Node extraction failed'}
        }
        [IO.File]::WriteAllText("$work/$id/be-node.sha256",(Get-BeRuntimeHash "$work/$id/$path"))
        [IO.Directory]::Move("$work/$id",$homeDir)
    } finally {[IO.Directory]::Delete($work,$true)}
    return "$homeDir/$path"
}

function Get-BeXcodeGen([switch]$Ensure) {
    if (!$IsMacOS) {throw 'XcodeGen requires macOS'}
    $asset=@{file='xcodegen.zip';bytes=5801222;sha256='85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b'}
    $binary='d89afcc689615bfd22b84f36c429d873a636884f5c5576db8b1004d2d3c3f663'
    $parent=Join-Path (Get-BeInstalledData) 'host'
    $dir="$parent/xcodegen-2.49.1"
    $exe="$dir/bin/xcodegen"
    Assert-BeRuntimePath $exe
    if (![IO.Directory]::Exists($dir)) {
        if (!$Ensure) {return ''}
        if ($env:BLACKENGINE_OFFLINE -eq '1') {throw 'Prepare iOS support online before working offline'}
        $work=[IO.Directory]::CreateDirectory("$parent/.xcodegen-$([guid]::NewGuid().ToString('N'))").FullName
        try {
            $base=[uri]'https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/'
            Save-BeRuntimeAsset $base $asset "$work/tool.zip" $true
            Assert-BeRuntimeAsset "$work/tool.zip" $asset
            [IO.Compression.ZipFile]::ExtractToDirectory("$work/tool.zip",$work)
            $tool="$work/xcodegen/bin/xcodegen"
            if ((Get-BeRuntimeHash $tool) -cne $binary) {throw 'Unexpected XcodeGen binary'}
            [IO.File]::SetUnixFileMode($tool,[IO.UnixFileMode]::UserRead -bor [IO.UnixFileMode]::UserExecute)
            [IO.Directory]::Move("$work/xcodegen",$dir)
        } finally {[IO.Directory]::Delete($work,$true)}
    }
    if ((Get-BeRuntimeHash $exe) -cne $binary) {throw 'Damaged XcodeGen cache'}
    return $exe
}

function Get-BeIconRenderer([string]$Tools) {
    if ([IO.File]::Exists("$Tools/icons/node_modules/@resvg/resvg-js/package.json")) {return "$Tools/icons/render.mjs"}
    $key=(Get-BeRuntimeHash "$Tools/icons/package-lock.json")+(Get-BeRuntimeHash "$Tools/icons/render.mjs")
    $path=Join-Path (Get-BeInstalledData) "icons/$key"
    Assert-BeRuntimePath $path
    if (![IO.File]::Exists("$path/render.mjs")) {
        if ($env:BLACKENGINE_OFFLINE -eq '1') {throw 'Custom SVG rendering requires npm dependencies. Run be platform install desktop online.'}
        $work=[IO.Directory]::CreateDirectory("$path-$([guid]::NewGuid().ToString('N'))").FullName
        try {
            foreach ($file in 'package.json','package-lock.json','render.mjs') {[IO.File]::Copy("$Tools/icons/$file","$work/$file")}
            $npm=if ($IsWindows) {'npm.cmd'} else {'npm'}
            & $npm ci --prefix $work --ignore-scripts --no-audit --no-fund | Out-Host
            if ($LASTEXITCODE -or ![IO.File]::Exists("$work/node_modules/@resvg/resvg-js/package.json")) {throw 'Icon renderer setup failed'}
            [IO.Directory]::Move($work,$path)
        } finally {if ([IO.Directory]::Exists($work)) {[IO.Directory]::Delete($work,$true)}}
    }
    return "$path/render.mjs"
}
