#requires -Version 7.5
# Single source of truth for host-platform selection. Scripts must resolve
# `auto` here instead of assuming Windows as the default build/verify host.

function Get-BeHostPlatform {
    if ($IsWindows) { return 'windows' }
    if ($IsMacOS) { return 'macos' }
    if ($IsLinux) { return 'linux' }
    return 'unknown'
}

function Get-BeHostArchitecture {
    $arch = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
    switch ($arch) {
        'x64' { return 'x64' }
        'arm64' { return 'arm64' }
        'x86' { return 'x86' }
        'arm' { return 'arm' }
        default { return $arch }
    }
}

function Get-BeHostTriple {
    $platform = Get-BeHostPlatform
    $arch = Get-BeHostArchitecture
    if ($platform -eq 'unknown') { return "unknown-$arch" }
    return "$platform-$arch"
}

function Resolve-BePlatform {
    param([string]$Platform = 'auto')
    if ([string]::IsNullOrWhiteSpace($Platform) -or $Platform.Trim().ToLowerInvariant() -in 'auto', 'host', 'current') {
        return Get-BeHostPlatform
    }
    switch ($Platform.Trim().ToLowerInvariant()) {
        'win' { return 'windows' }
        'win32' { return 'windows' }
        'windows' { return 'windows' }
        'mac' { return 'macos' }
        'darwin' { return 'macos' }
        'osx' { return 'macos' }
        'macos' { return 'macos' }
        'linux' { return 'linux' }
        default { return $Platform.Trim().ToLowerInvariant() }
    }
}

function Get-BeExecutableName {
    param([string]$Name)
    if ($IsWindows -and $Name -notmatch '\.(exe|cmd|bat|ps1)$') { return "$Name.exe" }
    return $Name
}

function Test-BeHostPlatform {
    param([string]$Platform)
    $resolved = Resolve-BePlatform $Platform
    return ($resolved -eq (Get-BeHostPlatform))
}


function Get-BeBuiltExecutable {
    param([string]$Directory,[string]$Name='')
    if (!(Test-Path -LiteralPath $Directory -PathType Container)) { return $null }
    if ($Name) {
        foreach ($candidate in @((Get-BeExecutableName $Name), $Name, "$Name.exe")) {
            $path = Join-Path $Directory $candidate
            if (Test-Path -LiteralPath $path -PathType Leaf) { return (Get-Item -LiteralPath $path) }
        }
        return $null
    }
    $files = @(Get-ChildItem -LiteralPath $Directory -File -ErrorAction SilentlyContinue | Where-Object {
        $_.Extension -notin '.o', '.obj', '.json', '.pdb', '.log', '.txt'
    })
    if ($IsWindows) { $files = @($files | Where-Object { $_.Extension -ieq '.exe' }) }
    return ($files | Select-Object -First 1)
}


function Test-BeWangCppEmitter {
    param([string]$Wang)
    if (!$Wang) { $Wang = Get-Wang }
    if (!(Test-Path variable:script:BeWangCppEmitterCache)) { $script:BeWangCppEmitterCache = @{} }
    $key = (Get-Item -LiteralPath $Wang).FullName
    if ($script:BeWangCppEmitterCache.ContainsKey($key)) { return $script:BeWangCppEmitterCache[$key] }
    $help = (& $Wang build --help 2>&1 | Out-String)
    $has = [bool]($help -match '(?m)(^|\s)--emit-cpp(\s|,|$)')
    $script:BeWangCppEmitterCache[$key] = $has
    return $has
}

function Test-BeWangGuiHostBackend {
    param([string]$GuiRoot,[string]$Platform='auto')
    $resolved=Resolve-BePlatform $Platform
    if(Test-Path -LiteralPath (Join-Path $GuiRoot "src/$resolved.wang") -PathType Leaf){return $true}
    # Current wang-gui keeps all OS boundaries in src/windows.wang while the
    # public module keeps its historical name. Detect the host implementation
    # before declaring the native backend unavailable.
    $single=Join-Path $GuiRoot 'src/windows.wang'
    if(!(Test-Path -LiteralPath $single -PathType Leaf)){return $false}
    $source=[IO.File]::ReadAllText($single)
    switch($resolved){
        'windows' { return $source -match 'CreateWindowExW' }
        'macos' { return $source -match '(?m)^fn mac_open\(' }
        'linux' { return $source -match '(?m)^fn linux_open\(' }
    }
    return $false
}
