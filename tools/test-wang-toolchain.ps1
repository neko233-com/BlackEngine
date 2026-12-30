#requires -Version 7.4
# Tiny deterministic metadata-only checks; no compiler, network, build or release.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$guard=Join-Path $PSScriptRoot 'verify-wang-toolchain.ps1'
$root=Join-Path ([IO.Path]::GetTempPath()) ('be-toolchain-test-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $root
$root=(Get-Item -LiteralPath $root).FullName
# Resolve the real temp parent on Mac before invoking the strict root guard.
$git=(Get-Command git -CommandType Application | Select-Object -First 1).Source
$utf8=[Text.UTF8Encoding]::new($false)
function Put([string]$Relative,[string]$Text){
    $path=Join-Path $root $Relative
    $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    [IO.File]::WriteAllText($path,$Text,$utf8)
}
$decl="schema = `"wang-toolchain/1`"`n`n[wang]`nversion = `"1.0.11`"`ntag = `"v1.0.11`"`n"
function Pins([string]$Editor,[string]$Platform){
    Put 'editor/wang-release.json' (@{schema='be.editor-wang-release/1';version=$Editor;tag="v$Editor"}|ConvertTo-Json -Compress)
    Put 'platforms/runtime.lock.json' (@{format='be.platform-runtime/1';version=$Platform}|ConvertTo-Json -Compress)
}
function ExpectRefusal([string]$Label,[string]$Message){
    try{$null=& $guard -Root $root}catch{
        if($_.Exception.Message -notlike "$Message*"){throw}
        Write-Host "PASS refusal $Label";return
    }
    throw "Unexpected acceptance: $Label"
}
try {
    & $git -C $root init --quiet
    if($LASTEXITCODE -ne 0){throw 'Fixture git init failed'}
    $root=(& $git -C $root rev-parse --show-toplevel)
    foreach($dir in @('','editor/','packages/Leaf/')){Put ($dir+'wang.toml') "[package]`nname = `"Fixture`"`n";Put ($dir+'wang-toolchain.toml') $decl}
    Pins '1.0.11' '1.0.11'
    & $git -C $root add -- .
    if($LASTEXITCODE -ne 0){throw 'Fixture git add failed'}
    if((& $guard -Root $root) -cne '1.0.11'){throw 'Expected exact version'}
    Write-Host 'PASS exact matching declaration and pins'
    Pins '1.0.10' '1.0.11';ExpectRefusal 'old editor pin' 'Wang packaging pin mismatch:'
    Pins '1.0.11' '1.0.10';ExpectRefusal 'old platform pin' 'Wang packaging pin mismatch:'
    Pins '1.0.11' '1.0.11'
    Put 'packages/Leaf/wang-toolchain.toml' ($decl.Replace('1.0.11','1.0.10'));ExpectRefusal 'other declared version' 'Wang toolchain declaration mismatch:'
    Put 'packages/Leaf/wang-toolchain.toml' ($decl+"extra = true`n");ExpectRefusal 'unknown declaration key' 'Wang toolchain declaration mismatch:'
    Put 'packages/Leaf/wang-toolchain.toml' $decl
    Put 'wang-toolchain.toml' ($decl.Replace('1.0.11','01.0.11'));ExpectRefusal 'noncanonical root' 'Invalid root Wang toolchain declaration'
    Put 'wang-toolchain.toml' $decl
    & $git -C $root rm --cached --force -- 'packages/Leaf/wang-toolchain.toml'|Out-Null
    if($LASTEXITCODE -ne 0){throw 'Fixture index mutation failed'}
    ExpectRefusal 'untracked required declaration' 'Missing package toolchain declarations'
    & $git -C $root add -- 'packages/Leaf/wang-toolchain.toml'
    if($LASTEXITCODE -ne 0){throw 'Fixture index mutation failed'}
    Put 'orphan/wang-toolchain.toml' $decl
    & $git -C $root add -- 'orphan/wang-toolchain.toml'
    if($LASTEXITCODE -ne 0){throw 'Fixture index mutation failed'}
    ExpectRefusal 'orphan declaration' 'Missing package toolchain declarations'
} finally {
    # Exact unique owned fixture, no source checkout or user cache touched.
    if((Split-Path $root -Leaf) -cnotmatch '\Abe-toolchain-test-[0-9a-f]{32}\z'){throw 'Unexpected fixture cleanup identity'}
    Remove-Item -LiteralPath $root -Recurse -Force
}
