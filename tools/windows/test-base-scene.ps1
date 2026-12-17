#requires -Version 7.5
# Exercise the low-level packer without a source scene or the profile CLI.
# No installation; all intentionally damaged executables stay in build/.
$ErrorActionPreference='Stop'
$root=(Get-Item -LiteralPath "$PSScriptRoot/../..").FullName
$dir=[IO.Directory]::CreateDirectory("$root/build/windows/base-scene/$([guid]::NewGuid().ToString('N'))").FullName
$out="$dir/package"
$mesh="$dir/actor.bemesh"
$array="$dir/array.betex"
& "$root/tools/cook-scene.ps1" -Scene "$root/assets/behavior.scene.json" -OutFile $mesh
& "$root/tools/cook-texture.ps1" -Texture "$root/assets/warm.layers.json" -OutFile $array
& "$PSScriptRoot/build.ps1" -BaseScene $mesh -BaseTexture $array -OutDir $out
$exe="$out/BlackEnginePlayer.exe"
$expected=(Get-FileHash -LiteralPath $exe).Hash
foreach ($item in 'frames.json','renderer.txt','base.png','authored.json') {
    Copy-Item -LiteralPath "$root/build/windows/native/$item" -Destination $dir
}
$stats=Get-Content -Raw -LiteralPath "$dir/authored.json" | ConvertFrom-Json
if (!$stats.changedAfter120 -or $stats.behaviorKey -ne 27 -or $stats.expectedTriangles -ne 32) {
    throw 'Player ignored BE2 in favor of the default procedural scene'
}
$original=[IO.File]::ReadAllBytes($mesh)
$errors=[ordered]@{
    missing='Cannot find path'; empty='Empty BaseScene'; short='Invalid base BE2 size'
    oversize='Invalid base BE2 size'; nonfinite='Invalid float'; flag='Mixed material'
    table='behavior'; unpaired='Multi-layer scene'; shallow='Missing texture layer'
}
[IO.File]::WriteAllBytes("$dir/white.betex",[byte[]]@(66,84,88,49,1,0,0,0,1,0,0,0,255,255,255,255))
foreach ($case in $errors.Keys) {
    $path="$dir/$case.bemesh"
    $data=$original.Clone()
    $tex=$array
    switch ($case) {
        empty { $path='' }
        short { $data=[byte[]]::new(215) }
        oversize { $data=[byte[]]::new(8650836+132) }
        nonfinite { [BitConverter]::GetBytes([single]::NaN).CopyTo($data,120*4) }
        flag { [BitConverter]::GetBytes([single]515).CopyTo($data,141*4) }
        table { [BitConverter]::GetBytes([single]0).CopyTo($data,22*4) }
        unpaired { $tex='' }
        shallow { $tex="$dir/white.betex" }
    }
    if ($case -notin 'missing','empty') { [IO.File]::WriteAllBytes($path,$data) }
    $rejected=$false
    try { & "$PSScriptRoot/build.ps1" -BaseScene $path -BaseTexture $tex -OutDir $out }
    catch {
        if ($_.Exception.Message -notmatch $errors[$case]) { throw }
        "Rejected build: $case"
        $rejected=$true
    }
    if (!$rejected -or (Get-FileHash -LiteralPath $exe).Hash -ne $expected) { throw "Accepted bad build: $case" }
}

# Locate type 10 / name 303 in the PE resource directory. Mutate only a
# throwaway copy of our own unsigned test output, never an installed player.
$image=[IO.File]::ReadAllBytes($exe)
$reader=[System.Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($exe))
try {
    $rsrc=$reader.PEHeaders.SectionHeaders | Where-Object Name -eq '.rsrc'
    $base=$rsrc.PointerToRawData
    $delta=$base-$rsrc.VirtualAddress
} finally { $reader.Dispose() }
function U32([int]$At) { [BitConverter]::ToUInt32($image,$At) }
function Resource-Entry([int]$Offset,[int]$Id) {
    $named=[BitConverter]::ToUInt16($image,$Offset+12)
    $total=$named+[BitConverter]::ToUInt16($image,$Offset+14)
    for ($i=$named;$i -lt $total;++$i) {
        $pos=$Offset+16+8*$i
        if ($Id -eq -1 -or (U32 $pos) -eq $Id) { return $pos }
    }
    throw "Missing resource ID: $Id"
}
$type=Resource-Entry $base 10
$id=Resource-Entry ($base+((U32 ($type+4)) -band 0x7fffffff)) 303
$lang=Resource-Entry ($base+((U32 ($id+4)) -band 0x7fffffff)) -1
$entry=$base+(U32 ($lang+4))
$payload=$delta+(U32 $entry)
if ((U32 ($entry+4)) -ne $original.Length) { throw 'Wrong BE2 resource length' }
for ($i=0;$i -lt $original.Length;++$i) {
    if ($original[$i] -ne $image[$payload+$i]) { throw "Wrong BE2 byte at $i" }
}
$failures=@{absent='Missing bundled BE2';size='Invalid bundled BE2 size';corrupt='Bundled BE2 integrity failure'}
foreach ($case in $failures.Keys) {
    $bytes=$image.Clone()
    switch ($case) {
        absent { $bytes[$id]++ }
        size { $bytes[$entry+4]-- }
        corrupt { $bytes[$payload+480]=$bytes[$payload+480] -bxor 1 }
    }
    $path="$dir/$case.exe"
    [IO.File]::WriteAllBytes($path,$bytes)
    $start=[Diagnostics.ProcessStartInfo]::new($path,'--verify')
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $start.Environment['LOCALAPPDATA']=$dir
    $p=[Diagnostics.Process]::Start($start)
    try {
        $err=$p.StandardError.ReadToEndAsync()
        $sink=$p.StandardOutput.BaseStream.CopyToAsync([IO.Stream]::Null)
        $p.StandardInput.Close()
        if (!$p.WaitForExit(30000)) { $p.Kill(); $p.WaitForExit(); throw "Timed out on $case" }
        $trace=$err.GetAwaiter().GetResult()
        if ($p.ExitCode -ne 12 -or $trace -notmatch $failures[$case]) { throw "Expected BE2 failure on $case, got $trace" }
        "Rejected resource: $case"
    } finally { $p.Dispose() }
}
"BE2 buildRejected=$($errors.Count) resourceRejected=$($failures.Count) evidence=$dir"
