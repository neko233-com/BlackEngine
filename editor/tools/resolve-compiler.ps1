#requires -Version 7.7
. "$PSScriptRoot/../../scripts/guard.ps1"

function Get-BeEditorRelease {
    $path=Join-Path $PSScriptRoot '../wang-release.json'
    $record=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if($record.schema -cne 'be.editor-wang-release/1' -or $record.version -cnotmatch '\A\d+\.\d+\.\d+\z' -or
       $record.tag -cne "v$($record.version)" -or $record.commit -cnotmatch '\A[0-9a-f]{40}\z'){
        throw 'Invalid Editor Wang Release record'
    }
    return $record
}

function Resolve-EditorCompiler([string]$Wang = $env:WANG_EXE) {
    if (Get-BeInstalledBundle) { return Resolve-PublishedEditorCompiler $Wang }
    return Get-Wang -WangExe $Wang
}

# Check the exact published bytes even if a newer development build reports
# the same version. Installed packages always go through Get-Wang's verifier.
function Resolve-PublishedEditorCompiler([string]$Wang = $env:WANG_EXE) {
    $release=Get-BeEditorRelease
    $target=Get-BeHostTriple
    $pin=$release.assets[$target]
    if(!$pin -or $pin.compilerSha256 -cnotmatch '\A[0-9a-f]{64}\z'){
        throw "Missing Editor Wang $($release.tag) compiler pin for $target"
    }
    $compiler=Get-Wang -WangExe $Wang
    if((Get-BeSha256File $compiler) -cne $pin.compilerSha256){
        throw "Editor requires the published Wang $($release.version) compiler from $($pin.archive). Use the verified executable via WANG_EXE in a source checkout or reinstall the matching desktop bundle."
    }
    return $compiler
}
