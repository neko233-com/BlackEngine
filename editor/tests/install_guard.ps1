#requires -Version 7.5
# Headless: load only the process predicates, never either deployment entry point.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
foreach ($file in 'install-editor','update-local-editor') {
    $errors=$null
    $ast=[Management.Automation.Language.Parser]::ParseFile(
        "$PSScriptRoot/../tools/$file.ps1",[ref]$null,[ref]$errors)
    if ($errors.Count) {throw $errors[0]}
    foreach ($statement in $ast.EndBlock.Statements) {
        if ($statement -is [Management.Automation.Language.FunctionDefinitionAst] -and
            $statement.Name -in 'Assert-EditorStopped','CurrentEditor','Assert-SoleEditor') {
            . ([scriptblock]::Create($statement.Extent.Text))
        }
    }
}

function Get-Process {
    [CmdletBinding()]
    param([string]$Name)
    if ($Name -cne 'BlackEngine-Editor*') {throw 'Unexpected editor lookup'}
    if ($enumerationFailed) {Write-Error 'Process enumeration failed'}
    $snapshot
}
function Expect-Refusal([scriptblock]$Action,[string]$Reason) {
    try {& $Action | Out-Null}
    catch {
        if ($_.Exception.Message -notlike "*$Reason*") {throw}
        return
    }
    throw "Expected refusal: $Reason"
}

$enumerationFailed=$false
$exe='C:\fixture\BlackEngine-Editor.exe'
$old=[pscustomobject]@{ProcessName='BlackEngine-Editor';Path=$exe;Id=10;HasExited=$false}
$other=[pscustomobject]@{ProcessName='blackengine-editor';Path='C:\other\BlackEngine-Editor.exe';Id=20}
$snapshot=@([pscustomobject]@{ProcessName='BlackEngine-Editor-helper'})
Assert-EditorStopped
if (CurrentEditor) {throw 'Helper mistaken for Editor'}
$snapshot=@($old)
Expect-Refusal {Assert-EditorStopped} 'tools/update-local-editor.ps1'
Assert-SoleEditor $old
$snapshot=@($other)
Expect-Refusal {Assert-EditorStopped} 'tools/update-local-editor.ps1'
Expect-Refusal {CurrentEditor} 'identity'
$other.Path=$null
Expect-Refusal {CurrentEditor} 'identity'
$snapshot=@($old,$other)
Expect-Refusal {CurrentEditor} 'Multiple Editor'
$other.Path=$exe
$snapshot=@($other)
Expect-Refusal {Assert-SoleEditor $old} 'instance changed'
$old.HasExited=$true
$snapshot=@($old)
Expect-Refusal {Assert-SoleEditor $old} 'instance changed'
$snapshot=@()
Assert-EditorStopped
Expect-Refusal {Assert-SoleEditor $old} 'instance changed'
$enumerationFailed=$true
Expect-Refusal {CurrentEditor} 'enumeration failed'
Expect-Refusal {Assert-EditorStopped} 'enumeration failed'
[ordered]@{ok=$true;mode='mock-processes';installed=$false} | ConvertTo-Json -Compress
