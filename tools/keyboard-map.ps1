#requires -Version 7.4
[CmdletBinding(DefaultParameterSetName='Map')]
param(
    [Parameter(ParameterSetName='Project',Mandatory)][string]$Project,
    [Parameter(ParameterSetName='Map')][AllowNull()][AllowEmptyCollection()][int[]]$Map,
    [Parameter(ParameterSetName='Names',Mandatory)][switch]$Names,
    [switch]$Sprites
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
# Keep order in sync with the 50 host slots. R is a separate reset key.
[string[]]$keys=@(
    foreach ($c in 'ABCDEFGHIJKLMNOPQSTUVWXYZ'.ToCharArray()) { "Key$c" }
    foreach ($i in 0..9) { "Digit$i" }
    foreach ($i in 0..9) { "Numpad$i" }
    'ArrowLeft','ArrowRight','ArrowUp','ArrowDown','Space'
)
if ($Names) { return ,$keys }
if ($null -ne $Map) {
    if ($Map.Length -ne $keys.Length) { throw 'Expected 50 keyboard bindings' }
    foreach ($mask in $Map) {
        if ($mask -lt 0 -or $mask -gt 127) { throw 'Keyboard masks must be in 0..127' }
    }
    return ,$Map
}

$values=[int[]]::new($keys.Length)
$defaults=@{KeyA=1;KeyD=2;KeyW=4;KeyS=8;ArrowLeft=1;ArrowRight=2;ArrowUp=4;ArrowDown=8}
if ($Sprites) {
    $defaults+=@{Digit1=16;Digit2=32;Digit3=64;Numpad1=16;Numpad2=32;Numpad3=64}
} else {
    $defaults+=@{KeyQ=16;KeyE=32;Space=64}
}
# KeyS shadows Hashtable.Keys in PowerShell's case-insensitive member lookup.
foreach ($pair in $defaults.GetEnumerator()) {
    $slot=[Array]::IndexOf($keys,$pair.Key)
    if ($slot -lt 0) { throw "Unknown default keyboard slot: $($pair.Key)" }
    $values[$slot]=$pair.Value
}
if ($PSCmdlet.ParameterSetName -eq 'Project') {
    $custom=& "$PSScriptRoot/read-bindings.ps1" -Project $Project -Name keyboard.settings.json -Schema be.keyboard/1 -Keys $keys -Values $values
    if ($null -ne $custom) { return ,$custom }
}
return ,$values
