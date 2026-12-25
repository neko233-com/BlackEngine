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


function Assert-BeEmbedHostRequired {
    param([string]$Target)
    throw "[retired] $Target host now requires a wang-embed bridge; the Wang C++ emitter backend has been removed."
}

# Capability probe for the current Wang release wasm host (wang-embed bundle).
# Runs a minimal build and verifies the wasm runtime + pack format before a
# Web package is staged; never falls back to another compiler.
function Assert-BeWasmHost {
    param([Parameter(Mandatory)][string]$WangExe)
    $probe = Join-Path ([IO.Path]::GetTempPath()) ("be-wasm-host-" + [guid]::NewGuid().ToString('N'))
    try {
        [IO.Directory]::CreateDirectory($probe) | Out-Null
        $src = Join-Path $probe 'probe.wang'
        [IO.File]::WriteAllText($src, "@Version(`"1`")`nfn main() { Io.Println(`"ok`"); }`n")
        $out = Join-Path $probe 'out'
        $log = & $WangExe build $src --target wasm --mode app -o $out 2>&1
        if ($LASTEXITCODE -ne 0) { throw "wang wasm build failed: $($log -join ' ')" }
        $wasm = Join-Path $out 'wang_wasm.wasm'
        $pack = Join-Path $out 'wang.pack.json'
        if (!(Test-Path -LiteralPath $wasm -PathType Leaf) -or !(Test-Path -LiteralPath $pack -PathType Leaf)) {
            throw 'wang wasm host missing wang_wasm.wasm or wang.pack.json'
        }
        $head = [byte[]]::new(4)
        $fs = [IO.File]::OpenRead($wasm)
        try { $null = $fs.ReadExactly($head, 0, 4) } finally { $fs.Dispose() }
        if ($head[0] -ne 0 -or $head[1] -ne 97 -or $head[2] -ne 115 -or $head[3] -ne 109) {
            throw 'wang wasm runtime is not a WebAssembly module'
        }
        $meta = Get-Content -Raw -LiteralPath $pack | ConvertFrom-Json
        if ($meta.format -cne 'wang-pack/1' -or $meta.target -cne 'wasm') {
            throw "unexpected wang pack metadata: $($meta.format)/$($meta.target)"
        }
    } catch {
        throw "[blocked] Web host requires the current Wang wasm bridge: $_"
    } finally {
        if (Test-Path -LiteralPath $probe) { Remove-Item -LiteralPath $probe -Recurse -Force }
    }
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
