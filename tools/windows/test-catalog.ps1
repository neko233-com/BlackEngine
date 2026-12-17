function Set-TestCatalog([int]$Version,[string]$Catalog) {
    $bytes = [Text.Encoding]::ASCII.GetBytes($Catalog)
    $id = [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
    [IO.File]::WriteAllBytes("$feed/$id.becat",$bytes)
    $message = 'BE4:{0}:{1}' -f $Version,$id
    [IO.File]::WriteAllText("$feed/bundle.txt",(Sign-TestIndex $message $layerKey))
}
function Test-Leaf([string]$Name,[int]$Kind,[byte[]]$Bytes) {
    $parts = for ($offset=0; $offset -lt $Bytes.Length; $offset+=262144) {
        $chunk = [byte[]]::new([Math]::Min(262144,$Bytes.Length-$offset))
        [Buffer]::BlockCopy($Bytes,$offset,$chunk,0,$chunk.Length)
        $id = [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($chunk))
        [IO.File]::WriteAllBytes("$feed/$id.bechunk",$chunk)
        $id
    }
    return 'A:{0}:BE{1}:{2}:{3}' -f $Name,$Kind,$Bytes.Length,($parts -join ',')
}
function Frame-Words {
    $words = [int[]]::new($frame.Length/4)
    [Buffer]::BlockCopy($frame,0,$words,0,$frame.Length)
    return ,$words
}
