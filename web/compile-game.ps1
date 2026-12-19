#requires -Version 7.5
# No handwritten simulation: export the staged project's
# Wang-generated unit via the same ABI as the native hosts.
param([Parameter(Mandatory)][string]$Wang,
      [Parameter(Mandatory)][string]$Entry,
      [Parameter(Mandatory)][string]$Stage,
      [switch]$Sprites,
      [switch]$MiniGame,
      [ValidatePattern('\A[0-9a-f]{64}\z')][string]$HotSchema)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/tools/wang.ps1"
$local="$root/build/web/emsdk-4.0.23"
$output="$Stage/gameplay.mjs"
$platform=@('-O2','-sENVIRONMENT=web,node','-sEXPORT_ES6')
if ($MiniGame) {
    if (!$Sprites -or $HotSchema) { throw 'Mini-games require the offline sprite ABI' }
    # wasm2js produces a single local CommonJS factory; no DOM or Wasm loader.
    $output="$Stage/gameplay.js"
    $platform=@('-Oz','-sENVIRONMENT=shell','-sWASM=0','-sWASM_ASYNC_COMPILATION=0',
                '-sSINGLE_FILE','-sTEXTDECODER=1','-sEXPORT_NAME=createBlackEngineGame')
}
$baseFlags=@('-std=c++20','-fexceptions','-Wno-pragma-once-outside-header','-Dmain=be_unused_entry','--no-entry','-sMODULARIZE') +
       $platform + @('-sDYNAMIC_EXECUTION=0','-sALLOW_MEMORY_GROWTH=1','-sMAXIMUM_MEMORY=268435456','-sSTACK_SIZE=2097152',
                     '-sEXPORTED_RUNTIME_METHODS=HEAPF32','-sEXPORTED_FUNCTIONS=_BEGameInit,_BEGameCreate,_BEGameDestroy,_BEGameFrame,_BEGameSpeed,_malloc,_free')
function Invoke-WebCompiler([string]$Compiler,[string[]]$Options) {
    try {
        if ([IO.Path]::GetExtension($Compiler) -in '.cmd','.bat','.ps1') {
            # Windows SDK launchers require a shell. Pass the arguments as data.
            $launch = '$tool=$args[0]; $options=$args[1..($args.Length-1)]; & $tool @options; exit $LASTEXITCODE'
            Invoke-BeProcess "$PSHOME/pwsh.exe" (@('-NoProfile','-NonInteractive','-CommandWithArgs',$launch,$Compiler)+$Options) 900
        } else {
            Invoke-BeProcess $Compiler $Options 900
        }
    } catch { throw "Web gameplay compilation failed: $_" }
}
function Build-WebGameplay([string]$Scratch) {
    # += inside a function would otherwise shadow the outer defaults.
    $flags=$baseFlags.Clone()
    if (!(Test-BeWangCppEmitter $Wang)) { throw 'Current Wang compiler lacks --emit-cpp; web gameplay export requires the C++ emitter.' }
    try { Invoke-BeProcess $Wang @('build',$Entry,'--emit-cpp','-o',$Scratch) 600 }
    catch { throw "Wang C++ generation failed: $_" }
    $units=@(Get-ChildItem -LiteralPath $Scratch -File -Filter '*.cpp')
    if ($units.Count -ne 1) {throw 'Expected one Wang translation unit'}
    $unit=$units[0].FullName
    $emit=@{}
    if ($HotSchema) {
        if ($HotSchema -cnotmatch '\A[0-9a-f]{64}\z') { throw 'Invalid local reload schema' }
        $emit.HotSchema=$HotSchema
        # Stable, non-minified wasm import/export names in local development.
        # Only the initial JS glue is served; a candidate contains no scripts.
        $flags[$flags.IndexOf('-O2')]='-O1'
        $flags[-2]+=',HEAPU8'
        $flags[-1]+=',_BEGameSnapshot,_BEGameRestore'
    }
    & "$root/tools/emit-game.ps1" -Unit $unit @emit
    if ([bool](Select-String -LiteralPath $unit -SimpleMatch '#define BE_PROJECT_SPRITES 1' -Quiet) -ne $Sprites.IsPresent) {
        throw 'Staged project ABI does not match -Sprites'
    }
    if ($Sprites) { $flags[-1] += ',_BEGameSprites' }
    if (Select-String -LiteralPath $unit -SimpleMatch 'static WValue fn_m0__project_vfx_create(' -Quiet) {
        if ($MiniGame) { throw 'Mini-game particle emitters are not supported' }
        & "$root/tools/emit-mobile-particles.ps1" -Unit $unit
        $flags[-1] += ',_BEParticlesMode,_BEParticlesCreate,_BEParticlesCandidate,_BEParticlesSpace,_BEParticlesDestroy,_BEParticlesAdvance,_BEParticlesDraw,_BEParticlesTick,_BEParticlesHash'
        $flags += '-sWASM_BIGINT=1'
        Copy-Item -LiteralPath "$PSScriptRoot/particles.mjs" -Destination $Stage
    }
    Add-Content -LiteralPath $unit -Encoding utf8NoBOM -Value @'

extern "C" void BEGameInit() {
    w_register_interfaces();
    w_register_readonly_fields();
    w_init_globals();
}
'@
    $flags+=@($unit,'-o',$output)
    if ($env:BE_EMXX) {
        Invoke-WebCompiler (Get-Item -LiteralPath $env:BE_EMXX).FullName $flags
    } elseif ($IsWindows -and (Test-Path -LiteralPath "$local/install/emscripten/em++.py")) {
        $oldConfig=$env:EM_CONFIG
        $oldNode=$env:EM_NODE_JS
        $oldPy=$env:EMSDK_PYTHON
        try {
            $env:EM_CONFIG="$local/install/emscripten_config"
            $env:EM_NODE_JS=(Get-Command node.exe -CommandType Application | Select-Object -First 1).Source
            $env:EMSDK_PYTHON="$local/py/python.exe"
            & $env:EMSDK_PYTHON "$local/install/emscripten/em++.py" @flags
            if ($LASTEXITCODE -ne 0) { throw "Emscripten compilation failed: exit $LASTEXITCODE" }
        } finally {
            $env:EM_CONFIG=$oldConfig
            $env:EM_NODE_JS=$oldNode
            $env:EMSDK_PYTHON=$oldPy
        }
    } else {
        $em=Get-Command 'em++' -ErrorAction SilentlyContinue | Select-Object -First 1
        if (!$em) {throw 'Emscripten em++ missing. Set BE_EMXX or run web/setup-emsdk.ps1 on Windows x64.'}
        Invoke-WebCompiler $em.Source $flags
    }
}
$run=New-BeRunCache
try { Build-WebGameplay (Join-Path $run.FullName 'cpp') }
finally { Close-BeRunCache $run }
