#requires -Version 7.5
# Regression for the native incremental build cache: miss -> hit -> safe
# invalidation on source/flag/cache corruption, force, no-cache and prune.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
$wang = Get-Wang
$work = Join-Path $root 'build/be-build-cache-test'
if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
[void][IO.Directory]::CreateDirectory($work)
$entry = Join-Path $work 'app.wang'
$out = Join-Path $work 'out'
$cacheRoot = Join-Path $work '.be-build-cache'
$utf8 = [Text.UTF8Encoding]::new($false)
function Write-App([string]$Version) {
    [IO.File]::WriteAllText($entry, "@Version(`"1`")`nfn main() { Io.Println(`"cache-$Version`"); }`n", $utf8)
}
function Invoke-App([string]$Exe) {
    return ((& $Exe 2>&1) -join "`n").Trim()
}
function Assert-True([bool]$Ok, [string]$Message) { if (!$Ok) { throw $Message } }
try {
    Write-App 'v1'
    $args0 = @('--backend', 'native', '--no-plugins')
    $r1 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r1.Cached -and $r1.Exe.Length -gt 0) 'first build must compile'
    Assert-True ((Invoke-App $r1.Exe.FullName) -ceq 'cache-v1') "unexpected v1 output"
    $r2 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True ($r2.Cached -and $r2.Sha256 -ceq $r1.Sha256) 'second build must reuse verified cache'
    Assert-True ((Invoke-App $r2.Exe.FullName) -ceq 'cache-v1') "unexpected cached output"
    # Non-executable build artifacts (demo-player MSVC game.obj on Windows, .o on Unix).
    $objName = if ($IsWindows) { 'blackengine.obj' } else { 'blackengine.o' }
    $objArgs = @('--mode','app','--backend','native','--no-plugins')
    $r2a = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir (Join-Path $work 'out-obj') -ExtraArgs $objArgs -ArtifactName $objName -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r2a.Cached -and $r2a.Exe.Name -ceq $objName -and (Test-Path -LiteralPath (Join-Path $work "out-obj/$objName"))) 'artifact build must publish named object'
    $r2b = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir (Join-Path $work 'out-obj') -ExtraArgs $objArgs -ArtifactName $objName -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True ($r2b.Cached -and $r2b.Sha256 -ceq $r2a.Sha256 -and $r2b.Exe.Name -ceq $objName) 'artifact build must hit cache'
    # Source content change must invalidate, even with same mtime.
    [IO.File]::SetLastWriteTimeUtc($entry, [IO.File]::GetLastWriteTimeUtc($entry))
    Write-App 'v2'
    $r3 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r3.Cached -and $r3.Key -cne $r1.Key) 'source change must miss'
    Assert-True ((Invoke-App $r3.Exe.FullName) -ceq 'cache-v2') "unexpected v2 output"
    # Flag change must produce a distinct key (fast-compile changes codegen).
    $r4 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs @('--backend', 'native', '--no-plugins', '--fast-compile') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r4.Cached -and $r4.Key -cne $r3.Key) 'flag change must miss'
    # Corrupt cached executable -> recompile, never reuse; output must be valid again.
    $cachedExe = $r4.Exe.FullName
    $r5 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs @('--backend', 'native', '--no-plugins', '--fast-compile') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True $r5.Cached 'fast-compile second build must hit'
    $cacheExe = Join-Path $cacheRoot "entries/$($r5.Key)/blackengine"
    if ($IsWindows) { $cacheExe += '.exe' }
    $raw = [IO.File]::ReadAllBytes($cacheExe)
    $raw[[int]($raw.Length / 2)] = $raw[[int]($raw.Length / 2)] -bxor 0xff
    [IO.File]::WriteAllBytes($cacheExe, $raw)
    $r6 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs @('--backend', 'native', '--no-plugins', '--fast-compile') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r6.Cached -and $r6.Sha256 -ceq $r5.Sha256) 'corrupt cache must be recompiled to original hash'
    Assert-True ((Invoke-App $r6.Exe.FullName) -ceq 'cache-v2') 'repaired output runs'
    # Force rebuilds; NoCache bypasses cache storage.
    $r7 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs @('--backend', 'native', '--no-plugins', '--fast-compile') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120 -Force
    Assert-True (!$r7.Cached -and $r7.Sha256 -ceq $r5.Sha256) 'force must compile'
    $r8 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir (Join-Path $work 'out-nocache') -ExtraArgs @('--backend', 'native', '--no-plugins') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120 -NoCache
    Assert-True (!$r8.Cached -and !$r8.Key -and $r8.Sha256 -ceq $r3.Sha256) 'no-cache must compile without cache key'
    # Optional cache scope isolates platforms/projects sharing one cache root.
    $scopeRoot = Join-Path $work '.be-build-cache-shared'
    $r9a = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $scopeRoot -CacheScope 'macos-arm64' -TimeoutSeconds 120
    Assert-True (!$r9a.Cached -and (Test-Path -LiteralPath (Join-Path $scopeRoot "macos-arm64/entries/$($r9a.Key)"))) 'scoped cache must store under scope dir'
    $r9b = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $scopeRoot -CacheScope 'macos-arm64' -TimeoutSeconds 120
    Assert-True ($r9b.Cached -and $r9b.Sha256 -ceq $r9a.Sha256) 'same scope must hit cache'
    $r9c = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $scopeRoot -CacheScope 'windows-x64' -TimeoutSeconds 120
    Assert-True (!$r9c.Cached) 'different scope must not share cache entry'
    $scopeRejected = $false
    try { Get-BeBuildCacheRoot $work $scopeRoot 'bad/scope' | Out-Null } catch { $scopeRejected = $true }
    Assert-True $scopeRejected 'invalid cache scope must be rejected'
    # Prune keeps bounded entries and drops malformed directories.
    $fake = Join-Path $work 'fake-cache'
    $entries = Join-Path $fake 'entries'
    [void][IO.Directory]::CreateDirectory($entries)
    foreach ($i in 1..6) {
        $name = ('{0:x64}' -f $i)
        $d = Join-Path $entries $name
        [void][IO.Directory]::CreateDirectory($d)
        [IO.File]::WriteAllLines((Join-Path $d 'manifest.tsv'), [string[]]@('be-build-cache-v2', 'key=' + $name, 'exe=blackengine', 'sha256=' + ('a'*64), 'bytes=10'), $utf8)
        [IO.File]::WriteAllBytes((Join-Path $d 'x.bin'), [byte[]]::new(10))
        [IO.Directory]::SetLastWriteTimeUtc($d, [DateTime]::UtcNow.AddMinutes(-$i))
    }
    $junk = Join-Path $entries 'junk'
    [void][IO.Directory]::CreateDirectory($junk)
    Invoke-BeBuildCachePrune -CacheRoot $fake -KeepKey ('{0:x64}' -f 6) -MaxEntries 3 | Out-Null
    $left = @(Get-ChildItem -LiteralPath $entries -Directory).Count
    Assert-True ($left -le 3 -and (Test-Path -LiteralPath (Join-Path $entries ('{0:x64}' -f 6))) -and !(Test-Path -LiteralPath $junk)) "prune failed: left=$left"
    [ordered]@{
        format = 'blackengine.build-cache-test/1'; ok = $true
        firstMs = $r1.ElapsedMs; hitMs = $r2.ElapsedMs; compileMs = $r1.CompileMs; cachedCompileMs = $r2.CompileMs
        exeBytes = $r1.Bytes; sourceInvalidated = $true; flagInvalidated = $true
        corruptRepaired = $true; forceRebuilt = $true; noCacheBypassed = $true; artifactCached = $true; pruneKept = $left; scopeIsolated = $true
    } | ConvertTo-Json -Compress
} finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    foreach ($varName in @('r1', 'r2', 'r2a', 'r2b', 'r3', 'r4', 'r5', 'r6', 'r7')) {
        $key = Get-Variable -Name $varName -ValueOnly -ErrorAction SilentlyContinue
        if ($key -and $key.Key) { Remove-BeBuildCacheEntry -CacheRoot $cacheRoot -Key $key.Key }
    }
}
