# Check the exact PE being launched, not mutable evidence from a prior build.
# Read the import descriptors (not strings in a resource). No build tools,
# DLL loading or project code execution are needed to inspect a cached player.
function Assert-PreviewBackend {
    param([Parameter(Mandatory)][IO.FileStream]$Stream,
          [Parameter(Mandatory)][ValidateSet('wgl','d3d12')][string]$GraphicsBackend)
    $Stream.Position=0
    $pe=[Reflection.PortableExecutable.PEReader]::new($Stream,[Reflection.PortableExecutable.PEStreamOptions]::LeaveOpen)
    try {
        $header=$pe.PEHeaders
        if ($header.CoffHeader.Machine -ne 'Amd64' -or $header.PEHeader.Magic -ne 'PE32Plus' -or
            $header.PEHeader.Subsystem -ne 'WindowsGui') { throw 'Expected a Windows x64 preview executable' }
        $imports=$header.PEHeader.ImportTableDirectory
        if ($imports.RelativeVirtualAddress -le 0 -or $imports.Size -lt 40 -or
            $imports.Size -gt 65536 -or $imports.Size%20) { throw 'Invalid preview import table' }
        $table=$pe.GetSectionData($imports.RelativeVirtualAddress).GetReader().ReadBytes($imports.Size)
        $names=for ($i=12;$i -lt $table.Length;$i+=20) {
            $rva=[BitConverter]::ToInt32($table,$i)
            if (!$rva) { break }
            $reader=$pe.GetSectionData($rva).GetReader()
            $bytes=$reader.ReadBytes([Math]::Min(260,$reader.Length))
            $n=[array]::IndexOf($bytes,[byte]0)
            if ($n -lt 1) { throw 'Invalid preview import name' }
            [Text.Encoding]::ASCII.GetString($bytes,0,$n)
        }
        $ok=if ($GraphicsBackend -eq 'd3d12') {
            'D3D12.dll' -in $names -and 'DXGI.dll' -in $names -and 'OPENGL32.dll' -notin $names
        } else {
            'OPENGL32.dll' -in $names -and 'D3D12.dll' -notin $names -and 'DXGI.dll' -notin $names
        }
        if (!$ok) { throw "Preview graphics backend mismatch: expected $GraphicsBackend; rebuild the gameplay project" }
    } finally { $pe.Dispose() }
}
