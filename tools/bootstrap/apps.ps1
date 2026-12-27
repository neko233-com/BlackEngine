#requires -Version 7.7
# Source resolve-gui.ps1 and bootstrap/runtime.ps1 first. No process is launched here.
function Get-BeAppFile([string]$Name) {
    $base=switch -CaseSensitive ($Name) {
        'editor' { 'Editor' }
        'agent' { 'AgentCli' }
        'gltf-inspect' { 'GltfInspect' }
        'package-inspect' { 'PackageInspect' }
        'module-pack' { 'ModulePack' }
        'cinematic' { 'CinematicTimelineCli' }
        'probe' { 'DesktopRuntimeProbe' }
        'reef' { 'Reef' }
        'dungeon' { 'Dungeon' }
        'pet' { 'Pet' }
        'model' { 'Model' }
        'mmd-inspect' { 'MmdInspect' }
        'fetch' { 'WangFetch' }
        default { throw "Unknown desktop application: $Name" }
    }
    if ($IsWindows) { return "$base.exe" }
    $base
}

function Assert-BeNativeTarget([string]$File) {
    # Desktop releases are single-architecture 64-bit executables. Validate the
    # machine field before accepting even a correctly hashed staging input.
    $cpu=[Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    $reader=[IO.BinaryReader]::new([IO.File]::OpenRead($File))
    try {
        if ($reader.BaseStream.Length -lt 64) { throw 'Invalid native target header' }
        $magic=$reader.ReadUInt32()
        if ($IsMacOS) {
            $machine=if ($cpu -eq 'Arm64') { 0x0100000c } else { 0x01000007 }
            if ($magic -eq 4277009103 -and $reader.ReadUInt32() -eq $machine) {
                $reader.BaseStream.Position=12
                if ($reader.ReadUInt32() -eq 2) { return } # MH_EXECUTE
            }
        } elseif ($IsLinux) {
            $machine=if ($cpu -eq 'Arm64') { 183 } else { 62 }
            if ($magic -eq 0x464c457f -and $reader.ReadUInt16() -eq 0x0102) {
                $reader.BaseStream.Position=16
                if ($reader.ReadUInt16() -in 2,3 -and $reader.ReadUInt16() -eq $machine) { return }
            }
        } elseif ($IsWindows -and ($magic -band 65535) -eq 0x5a4d) {
            $machine=if ($cpu -eq 'Arm64') { 0xaa64 } else { 0x8664 }
            $reader.BaseStream.Position=60
            $offset=$reader.ReadUInt32()
            if ($offset -ge 64 -and $offset -le $reader.BaseStream.Length-26) {
                $reader.BaseStream.Position=$offset
                if ($reader.ReadUInt32() -eq 0x4550 -and $reader.ReadUInt16() -eq $machine) {
                    $reader.BaseStream.Position=$offset+22
                    if (($reader.ReadUInt16() -band 0x2002) -eq 2 -and $reader.ReadUInt16() -eq 0x20b) { return }
                }
            }
        }
        throw "Unexpected desktop executable target: $(Get-BeBootstrapTarget)"
    } finally { $reader.Dispose() }
}

function Read-BeAppInputs([Collections.IDictionary]$Apps) {
    $inputs=[ordered]@{}
    if (!$Apps) { return $inputs }
    foreach ($name in $Apps.Keys) {
        $file=Get-BeAppFile $name
        $item=$Apps[$name]
        if (!$item.path -or $item.sha256 -isnot [string] -or $item.sha256 -notmatch '\A[0-9a-f]{64}\z') {
            throw "Expected trusted path and SHA256 for $name"
        }
        $path=(Get-Item -LiteralPath $item.path).FullName
        Assert-BeRuntimePath $path
        $length=([IO.FileInfo]$path).Length
        if ($length -gt 512MB) { throw "Oversized application: $name" }
        if ((Get-BeRuntimeHash $path) -cne $item.sha256.ToLowerInvariant()) { throw "Untrusted application hash: $name" }
        Assert-BeNativeTarget $path
        $inputs[$name]=[ordered]@{path=$path;asset=[ordered]@{file=$file;bytes=$length;sha256=$item.sha256.ToLowerInvariant()}}
    }
    $inputs
}

function Read-BeRuntimeApp([string]$Bundle,$Lock,[string]$Name) {
    $file=Get-BeAppFile $Name
    if (!$Lock.Contains('apps')) { return $null }
    if ($Lock.apps -isnot [Collections.IDictionary]) { throw 'Invalid bootstrap app inventory' }
    if (!$Lock.apps.Contains($Name)) { return $null }
    $app=$Lock.apps[$Name]
    if ($app.file -isnot [string] -or $app.file -cne $file -or $app.sha256 -isnot [string] -or
        $app.sha256 -cnotmatch '\A[a-f0-9]{64}\z' -or $app.bytes -isnot [long] -or $app.bytes -lt 1 -or $app.bytes -gt 512MB) {
        throw "Invalid bootstrap application record: $Name"
    }
    $path=Join-Path $Bundle 'bin' $file
    Assert-BeRuntimePath $path
    if (![IO.File]::Exists($path) -or ([IO.FileInfo]$path).Length -ne $app.bytes -or (Get-BeRuntimeHash $path) -cne $app.sha256) {
        throw "Installed application missing or hash mismatch: $Name"
    }
    Assert-BeNativeTarget $path
    if (!$IsWindows -and !([IO.File]::GetUnixFileMode($path) -band [IO.UnixFileMode]::UserExecute)) {
        throw "Installed application is not executable: $Name"
    }
    [pscustomobject]@{path=$path;sha256=$app.sha256;target=$Lock.target}
}

function Get-BeBundledApp {
    param([Parameter(Mandatory)][string]$Name,[string]$Bundle)
    $dir=Get-BeRuntimeBundle $Bundle
    if (!$Bundle -and ![IO.File]::Exists("$dir/runtime.json")) { return $null }
    $manifest=Read-BeRuntimeLock $dir "$PSScriptRoot/../../editor"
    Read-BeRuntimeApp $dir $manifest $Name
}
