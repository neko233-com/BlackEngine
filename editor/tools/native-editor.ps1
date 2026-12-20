#requires -Version 7.5
# Run the build in the chosen source root, including the offline reproduction tree.
[CmdletBinding(DefaultParameterSetName='Verify')]
param(
    [Parameter(Mandatory,ParameterSetName='Build')][string]$Wang,
    [Parameter(Mandatory,ParameterSetName='Build')][string]$OutDir,
    [Parameter(Mandatory,ParameterSetName='Verify')][string]$Verify
)
$ErrorActionPreference='Stop'
function Read-EditorHeaders([IO.Stream]$Stream) {
    $Stream.Position=0
    $reader=[Reflection.PortableExecutable.PEReader]::new($Stream,[Reflection.PortableExecutable.PEStreamOptions]::LeaveOpen)
    try {
        $h=$reader.PEHeaders
        if ($reader.HasMetadata -or !$h.IsExe -or $h.IsDll -or $h.CoffHeader.Machine -ne 'Amd64' -or
            $h.PEHeader.Magic -ne 'PE32Plus') { throw 'Expected a native Windows x64 Editor executable' }
        return $h
    } finally { $reader.Dispose() }
}
$build=$PSCmdlet.ParameterSetName -eq 'Build'
if ($build) {
    $file=Join-Path $OutDir 'BlackEngine-Editor.exe'
    if (Test-Path -LiteralPath $file) { throw 'Expected a fresh Editor build directory' }
    . "$PSScriptRoot/../../scripts/guard.ps1"
    Invoke-BeBuildBin -Wang $Wang -Entry 'src/main.wang' -OutDir $OutDir -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins','--mode','app') -TimeoutSeconds 900 | Out-Host
    if ((Get-Item -LiteralPath $file).LinkType) { throw 'Refusing a linked Editor binary' }
    $stream=[IO.File]::Open($file,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
} else {
    $stream=[IO.File]::OpenRead($Verify)
}
try {
    $headers=Read-EditorHeaders $stream
    $pe=$headers.PEHeader
    if ($build -and $pe.Subsystem -eq 'WindowsCui') {
        # Wang's custom entry point works for both subsystems. As in Hub, set
        # the PE32+ Subsystem WORD before hashing, never on installed files.
        if ($pe.CertificateTableDirectory.Size -or $pe.CheckSum) { throw 'Refusing a signed or checksummed executable' }
        $stream.Position=$headers.PEHeaderStartOffset+68
        $stream.Write([BitConverter]::GetBytes([uint16][Reflection.PortableExecutable.Subsystem]::WindowsGui))
        $stream.Flush()
    }
    if ((Read-EditorHeaders $stream).PEHeader.Subsystem -ne 'WindowsGui') { throw 'Expected WindowsGui Editor subsystem' }
} finally { $stream.Dispose() }
