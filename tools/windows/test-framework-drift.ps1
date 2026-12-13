#requires -Version 7.5
# Build a real, private G0 preview but do not launch it. Replace a dependency
# during G2's MSVC invocation, preserving both source length and timestamp.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$tools=Split-Path $PSScriptRoot
$root=Split-Path $tools
$base=[IO.Directory]::CreateDirectory("$root/build/graph-preview/$([guid]::NewGuid().ToString('N'))").FullName
"Framework drift evidence=$base"
$project="$base/game"
$native="$base/native"
& "$tools/new-framework-game.ps1" -Project $project -Template demo3d *> "$base/create.log"
& "$tools/player.ps1" windows -Project $project -PreviewOnly -WatchCode -OutDir $native *> "$base/build.log"
$session=Get-Content "$native/source.json" -Raw | ConvertFrom-Json
$module="$project/vendor/Framework233-BlackEngine/src/input.wang"
$original=[IO.File]::ReadAllText($module)
$swap='return keys + ((keys / a) % 2 - (keys / b) % 2) * (b - a);'
$pending=$original.Replace($swap,'if (keys == 2) { return 2; } '+$swap)
$latest=$original.Replace($swap,'if (keys == 2) { return 0; } '+$swap)
if ($pending -ceq $latest) { throw 'Expected Framework233 input mapping' }
function Digest {
    $scan=& "$tools/reload-schema.ps1" -Source "$project/src" -PackageRoot $project
    if ($scan.Schema -cne $session.schema) { throw 'Drift fixture changed its schema' }
    $scan.Digest
}
function Published([int]$Generation,[string]$Digest) {
    $hash=(Get-FileHash -LiteralPath "$native/game-$Generation.dll").Hash.ToLowerInvariant()
    $marker=[IO.File]::ReadAllText("$native/code.ready")
    if ($marker -cne "BEC1:$($Generation):$hash" -or
        !(Select-String -LiteralPath "$base/$Generation.log" -Pattern "^code-ready=$Generation .* digest=$Digest$" -Quiet)) {
        throw "Expected generation $Generation for $Digest"
    }
    $marker
}

$build=@{Project=$project;NativeDir=$native}
& "$tools/build-reload.ps1" @build -Generation 1 -ExpectedDigest $session.digest *> "$base/1.log"
$first=Published 1 $session.digest
[IO.File]::WriteAllText($module,$pending)
$item=Get-Item -LiteralPath $module
$stamp=$item.LastWriteTimeUtc
$length=$item.Length
$stale=Digest
$compilerId=0
$rejected=$false
try {
    # Native cl.exe streams the TU name after starting, before the linker.
    # No timers, compiler overrides or hooks in production code are needed.
    & "$tools/build-reload.ps1" @build -Generation 2 -ExpectedDigest $stale | ForEach-Object {
        $_ | Add-Content "$base/2.log"
        if (!$compilerId -and $_ -match '^\S+\.cpp$') {
            $compilers=@(Get-Process cl -ErrorAction Ignore | Where-Object { $_.Parent.Id -eq $PID })
            if ($compilers.Count -ne 1) { throw 'Expected our live MSVC child' }
            $compiler=$compilers[0]
            $compilerId=$compiler.Id
            [IO.File]::WriteAllText("$module.tmp",$latest)
            [IO.File]::SetLastWriteTimeUtc("$module.tmp",$stamp)
            [IO.File]::Move("$module.tmp",$module,$true)
            if ($compiler.HasExited) { throw 'The compiler exited before the edit' }
            "vendor edit while compiling: cl.exe PID $compilerId" | Add-Content "$base/2.log"
        }
    }
} catch {
    if (!$compilerId -or $_.Exception.Message -cne 'Gameplay changed during compilation') { throw }
    $_.Exception.Message | Add-Content "$base/2.log"
    $rejected=$true
}
$item.Refresh()
if (!$rejected -or [IO.Path]::Exists("$native/game-2.dll") -or (Published 1 $session.digest) -cne $first -or
    $item.Length -ne $length -or $item.LastWriteTimeUtc -ne $stamp) { throw 'Stale generation was not safely rejected' }
$fresh=Digest
if ($fresh -cin $stale,$session.digest -or $stale -ceq $session.digest) { throw 'Missing vendor digest change' }
& "$tools/build-reload.ps1" @build -Generation 3 -ExpectedDigest $fresh *> "$base/3.log"
$final=Published 3 $fresh
[ordered]@{
    format='be.framework-drift/1';compilerPid=$compilerId;length=$length;lastWriteUtc=$stamp
    originalDigest=$session.digest;rejectedDigest=$stale;recoveredDigest=$fresh
    retained=$first;recovered=$final
} | ConvertTo-Json | Set-Content -LiteralPath "$base/summary.json"
"PASS framework edit with cl.exe PID $compilerId active: rejected G2, retained G1, published G3."
