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
    . "$PSScriptRoot/resolve-compiler.ps1"
    # pack-editor invokes this original script with the staged sources as CWD.
    # Their GUI is a path dependency, and their binary must be rebuilt from those copies.
    $sourceRoot=$PWD.Path
    $checkout=$sourceRoot -ceq (Split-Path $PSScriptRoot)
    if (!$checkout -and (Split-Path $sourceRoot -Leaf) -cne 'BlackEngine-Editor') {
        throw 'Run native-editor from the editor checkout or the staged BlackEngine-Editor project'
    }
    $Wang=if ($checkout) { Resolve-EditorCompiler $Wang } else { Resolve-PublishedEditorCompiler $Wang }
    Invoke-BeBuildBin -Wang $Wang -Entry (Join-Path $sourceRoot 'src/main.wang') -OutDir $OutDir -Root $sourceRoot `
        -LockedEditor:$checkout -NoCache:(!$checkout) -ExtraArgs @('--backend','native','--no-plugins','--mode','app') -TimeoutSeconds 900 | Out-Host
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
if ($build) {
    $engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
    . "$engine/tools/windows/long-path.ps1"
    $null=Set-BeWindowsLongPath -File $file -Wang $Wang -Work $OutDir -Root $engine
}
