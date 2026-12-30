#requires -Version 7.4
# Tiny deterministic metadata-only checks; no compiler, network, build or release.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$guard=Join-Path $PSScriptRoot 'verify-wang-toolchain.ps1'
 . "$PSScriptRoot/blackengine-version.ps1"
$rows=@(
    @('0.5.0','0.5.0',$true),@('0.5.1','=0.5.0',$false),@('0.6.0','0.5.0+',$true),@('0.4.99','0.5.0+',$false),
    @('0.5.0','>=0.5.0 <0.6.0',$true),@('0.6.0','>=0.5.0 <0.6.0',$false),@('0.5.2','>0.5.0 <=0.5.2',$true),
    @('1.4.0','^1.2.0',$true),@('2.0.0','^1.2.0',$false),@('0.2.2','^0.2.0',$true),@('0.3.0','^0.2.0',$false),
    @('0.0.2','^0.0.1',$false),@('1.2.99','~1.2.0',$true),@('1.3.0','~1.2.0',$false),@('0.5.1','>=0.5.0, <0.6.0',$true),
    @('18446744073709551615.18446744073709551615.18446744073709551615','>=0.0.0',$true)
)
foreach($row in $rows){if((Test-BeVersionRequirement $row[0] $row[1]) -ne $row[2]){throw "Range control failed: $row"}}
$invalid=@('01.0.0','0.5.0-beta.1','0.5.0+build','0.5','0.5.0+ <0.6.0','>=0.5.0  <0.6.0','>=0.5.0 || <0.6.0','>0.5.0 <0.5.1','>=0.6.0 <0.5.0','18446744073709551616.0.0','^18446744073709551615.0.0','~1.18446744073709551615.0','>=0.5.0,','>=0.5.0 <0.6.0,>=0.0.0')
foreach($text in $invalid){$denied=$false;try{$null=Read-BeVersionRequirement $text}catch{$denied=$true};if(!$denied){throw "Accepted invalid range: $text"}}
if((Read-BeVersionRequirement '0.5.0+').WangRequire -cne '>=0.5.0' -or (Read-BeVersionRequirement '>=0.5.0 <0.6.0').WangRequire -cne '>=0.5.0,<0.6.0'){throw 'Canonical Wang comparator conversion differs'}
$r=Merge-BeVersionRequirements @('>=0.5.0 <0.6.0','0.5.0+','>=0.5.1 <=0.5.2');if($r.Minimum -ne (ConvertTo-BeVersionOrdinal '0.5.1') -or $r.Maximum -ne (ConvertTo-BeVersionOrdinal '0.5.2')){throw 'Multi-module requirement intersection differs'}
$denied=$false;try{$null=Merge-BeVersionRequirements @('0.5.0','0.5.1+')}catch{$denied=$true};if(!$denied){throw 'Conflicting module versions admitted'}
Write-Host "PASS $($rows.Count) stable range matches, $($invalid.Count) strict refusals, canonical conversion and two multi-module intersection controls"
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
$engineDecl="schema = `"blackengine-module/1`"`n`n[blackengine]`nrequire = `">=0.5.0 <0.6.0`"`n"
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
    foreach($dir in @('','editor/','packages/Leaf/')){Put ($dir+'wang.toml') "[package]`nname = `"Fixture`"`nversion = `"0.1.0`"`n";Put ($dir+'wang-toolchain.toml') $decl;Put ($dir+'blackengine-module.toml') $engineDecl}
    $rootManifest="[package]`nname = `"Fixture`"`nversion = `"0.5.0`"`n";Put 'wang.toml' $rootManifest
    Pins '1.0.11' '1.0.11'
    & $git -C $root add -- .
    if($LASTEXITCODE -ne 0){throw 'Fixture git add failed'}
    if((& $guard -Root $root) -cne '1.0.11'){throw 'Expected exact version'}
    Write-Host 'PASS exact matching declaration and pins'
    Put 'packages/Leaf/blackengine-module.toml' ($engineDecl.Replace('>=0.5.0 <0.6.0','0.5.0+'))
    Put 'editor/blackengine-module.toml' ($engineDecl.Replace('>=0.5.0 <0.6.0','0.5.0'))
    if((& $guard -Root $root) -cne '1.0.11'){throw 'Expected selected compatible mixed requirements'}
    Write-Host 'PASS exact/minimum/mixed module requirements'
    Put 'packages/Leaf/blackengine-module.toml' $engineDecl;Put 'editor/blackengine-module.toml' $engineDecl
    Pins '1.0.10' '1.0.11';ExpectRefusal 'old editor pin' 'Wang packaging pin mismatch:'
    Pins '1.0.11' '1.0.10';ExpectRefusal 'old platform pin' 'Wang packaging pin mismatch:'
    Pins '1.0.11' '1.0.11'
    Put 'wang.toml' ($rootManifest.Replace('0.5.0','0.4.14-preview.1'));ExpectRefusal 'old engine source version' 'BlackEngine packaging version mismatch:'
    Put 'wang.toml' $rootManifest
    Put 'packages/Leaf/blackengine-module.toml' ($engineDecl.Replace('>=0.5.0 <0.6.0','0.4.13'));ExpectRefusal 'stale engine requirement' 'Selected engine module version requirements conflict'
    Put 'packages/Leaf/blackengine-module.toml' ($engineDecl+"extra = true`n");ExpectRefusal 'unknown engine key' 'Invalid BlackEngine module declaration'
    Put 'packages/Leaf/blackengine-module.toml' $engineDecl
    Put 'blackengine-module.toml' ($engineDecl.Replace('0.5.0','00.5.0'));ExpectRefusal 'noncanonical engine root' 'Invalid stable version:'
    Put 'blackengine-module.toml' $engineDecl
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
    & $git -C $root rm --cached --force -- 'packages/Leaf/blackengine-module.toml'|Out-Null
    if($LASTEXITCODE -ne 0){throw 'Fixture index mutation failed'}
    ExpectRefusal 'untracked engine declaration' 'Missing package toolchain declarations'
    & $git -C $root add -- 'packages/Leaf/blackengine-module.toml'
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
