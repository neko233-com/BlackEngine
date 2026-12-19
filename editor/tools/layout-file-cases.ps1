#requires -Version 7.7
# The caller owns the New-BeRunCache lease and has already loaded guard.ps1.
function Invoke-BeLayoutFileCases([string]$Base,[string]$Exe) {
    if (![IO.File]::Exists("$Base/.be-owner")) { throw 'Layout cases require a managed test directory' }
    $root=(New-Item -Path "$Base/布局 files" -ItemType Directory -ErrorAction Stop).FullName
    Invoke-BeProcess $Exe @($root) 45
    $saved="$root/工作区 A.BEL"
    $bytes=[IO.File]::ReadAllBytes($saved)
    if (@(Get-ChildItem -LiteralPath $root -Force).Count -ne 1 -or $bytes.Length -gt 1024) {
        throw 'Layout export left unexpected files or exceeded the import budget'
    }
    [void][IO.Directory]::CreateDirectory("$root/target")
    [IO.File]::WriteAllBytes("$root/target/sample.bel",$bytes)
    [IO.File]::WriteAllBytes("$root/same.txt",$bytes)
    [IO.File]::WriteAllBytes("$root/empty.bel",[byte[]]@())
    [IO.File]::WriteAllBytes("$root/nul.bel",[byte[]]($bytes + 0 + 65))
    [IO.File]::WriteAllBytes("$root/bom.bel",[byte[]](@(239,187,191) + $bytes))
    [IO.File]::WriteAllBytes("$root/extra.bel",[byte[]]($bytes + 10))
    [IO.File]::WriteAllBytes("$root/oversize.bel",[byte[]]($bytes + ([byte[]]::new(1025-$bytes.Length))))
    $crlf=[Text.Encoding]::ASCII.GetString($bytes).Replace("`n","`r`n")
    [IO.File]::WriteAllBytes("$root/crlf.bel",[Text.Encoding]::ASCII.GetBytes($crlf))
    $hashes=@{}
    foreach ($file in Get-ChildItem -LiteralPath $root -Force -File -Recurse) {
        $hashes[$file.FullName]=(Get-FileHash -LiteralPath $file.FullName).Hash
    }
    $hard="$root/linked.bel"
    $junction="$root/redirect"
    New-Item -ItemType HardLink -Path $hard -Target $saved -ErrorAction Stop | Out-Null
    try {
        if ($IsWindows) { New-Item -ItemType Junction -Path $junction -Target "$root/target" -ErrorAction Stop | Out-Null }
        else { New-Item -ItemType SymbolicLink -Path $junction -Target "$root/target" -ErrorAction Stop | Out-Null }
        try {
            Invoke-BeProcess $Exe @($root,'reject') 45
        } finally {
            [IO.Directory]::Delete($junction)
        }
    } finally {
        [IO.File]::Delete($hard)
    }
    $after=@(Get-ChildItem -LiteralPath $root -Force -File -Recurse)
    if ($after.Count -ne $hashes.Count) { throw 'A rejected layout operation added or removed files' }
    foreach ($file in $after) {
        if ((Get-FileHash -LiteralPath $file.FullName).Hash -cne $hashes[$file.FullName]) {
            throw "Rejected layout operation changed $($file.Name)"
        }
    }
}
