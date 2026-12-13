#requires -Version 7.4
[CmdletBinding(DefaultParameterSetName='Map')]
param(
    [Parameter(ParameterSetName='Project',Mandatory)][string]$Project,
    [Parameter(ParameterSetName='Map')][AllowNull()][AllowEmptyCollection()][int[]]$Map
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
[int[]]$values=1,2,4,8,64,0,16,32,16,32,0,0,0,0,0,0,0,0
if ($PSCmdlet.ParameterSetName -eq 'Map') {
    if ($null -eq $Map) { return ,$values }
    if ($Map.Length -ne $values.Length) { throw 'Expected 18 gamepad bindings' }
    foreach ($mask in $Map) {
        if ($mask -lt 0 -or $mask -gt 127) { throw 'Gamepad masks must be in 0..127' }
    }
    return ,$Map
}

$keys='left right up down south east west north lb rb lt rt ls rs aimLeft aimRight aimUp aimDown'.Split(' ')
& "$PSScriptRoot/read-bindings.ps1" -Project $Project -Name gamepad.settings.json -Schema be.gamepad/1 -Keys $keys -Values $values
