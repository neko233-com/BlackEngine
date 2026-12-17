. "$PSScriptRoot/test-catalog.ps1"
$expected=[Collections.Generic.List[string]]::new()
function Read-Actor([string]$Tag,[int]$Id,[int]$Age,[int]$Phase,[byte]$Command=43,[long]$Ns=-1,[int]$Machine=27,[int]$Triangles=32) {
    $expected.Add("key=$Machine id=$Id age=$Age phase=$Phase triangles=$Triangles")
    $hash=Read-Frame $Tag $Command $Ns
    $metrics[-1].state=$expected[-1]
    return $hash
}
function Stop-Actor([int]$Commits) {
    Stop-Probe 1 $Commits | Tee-Object -FilePath "$dir/renderer.txt" -Append
    $seen=[regex]::Matches($playerLog,'BE2 machine (key=\d+ id=\d+ age=\d+ phase=\d+) rgb=-?\d+ lift=-?\d+ (triangles=\d+)\b')
    if ($seen.Count -ne $expected.Count) { throw "Expected $($expected.Count) machine frames" }
    for ($i=0;$i -lt $seen.Count;++$i) {
        if (($seen[$i].Groups[1].Value+' '+$seen[$i].Groups[2].Value) -cne $expected[$i]) {
            throw "Frame $i expected $($expected[$i]), got $($seen[$i].Value)"
        }
    }
    $expected.Clear()
}
function Set-Actor([int]$Version,[byte[]]$Data) {
    $catalog = $night -creplace '(?m)^A:alternate:BE2:.*$',(Test-Leaf alternate 2 $Data)
    if ($catalog -ceq $night) { throw 'Expected a changed BE2 asset' }
    Set-TestCatalog $Version $catalog
}
function Edit-Actor([hashtable]$Fields) {
    $data = $model.Clone()
    foreach ($slot in $Fields.Keys) { [BitConverter]::GetBytes([single]$Fields[$slot]).CopyTo($data,4*$slot) }
    return ,$data
}
function Write-LocalActor([byte[]]$Data) {
    # Recompute lengths and SHA independently of the installed updater to
    # send malformed scenes through native validation even after preflight.
    $bytes=[byte[]]::new($pack.Length-$meshLength+$Data.Length)
    $offset=if ([Text.Encoding]::ASCII.GetString($pack,0,4) -ceq 'BEP4') { 64 } else { 24 }
    [Buffer]::BlockCopy($pack,0,$bytes,0,$offset)
    $bytes[4]=3
    [BitConverter]::GetBytes($Data.Length).CopyTo($bytes,8)
    $Data.CopyTo($bytes,$offset)
    [Buffer]::BlockCopy($pack,$offset+$meshLength,$bytes,$offset+$Data.Length,$pack.Length-$offset-32-$meshLength)
    $sha=[Security.Cryptography.SHA256]::Create()
    try { $sha.ComputeHash($bytes,0,$bytes.Length-32).CopyTo($bytes,$bytes.Length-32) } finally { $sha.Dispose() }
    [IO.File]::WriteAllBytes("$active.tmp",$bytes)
    [IO.File]::Move("$active.tmp",$active,$true)
}
