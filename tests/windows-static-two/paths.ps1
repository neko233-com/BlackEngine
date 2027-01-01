# Test helpers reject linked files and every linked ancestor. This reduces
# accidental path redirection but is not a concurrent-adversary sandbox.
function Get-BeStaticPlainPath([string]$Path) {
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked path: $Path" }
    $parent=if($item.PSIsContainer){$item}else{$item.Directory}
    while($null -ne $parent) {
        if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked path: $Path" }
        $parent=$parent.Parent
    }
    return $item
}
