#requires -Version 7.5
$ErrorActionPreference='Stop'
. "$PSScriptRoot/resolve-gui.ps1"
$manifest=[IO.File]::ReadAllText("$PSScriptRoot/../editor/wang.toml")
$lock=[IO.File]::ReadAllText("$PSScriptRoot/../editor/wang.lock")
$pin=Read-BeGuiPin $manifest $lock
function Expect-Rejection([scriptblock]$Case){
    try { & $Case | Out-Null }catch{return}
    throw "Invalid dependency accepted by $Case"
}
$line=(Read-BeGuiBinding $manifest).Line
foreach($target in '../gui','../wang-gui'){
    $staged=ConvertTo-BeGuiPath -Manifest $manifest -Path $target
    if($staged.Replace(('gui = { path = "'+$target+'" }'),$line) -cne $manifest){throw 'Staging changed other dependencies'}
}
if ($pin.Selector -cne 'tag') {throw 'Expected a GUI release tag'}
Expect-Rejection { Read-BeGuiPin ($manifest.Replace($line,$line.Replace('tag =','branch ='))) $lock }
Expect-Rejection { Read-BeGuiPin ($manifest.Replace($pin.Git,$pin.Git+'.git')) $lock }
Expect-Rejection { Read-BeGuiPin ($manifest+[Environment]::NewLine+$line) $lock }
Expect-Rejection { Read-BeGuiPin $manifest ($lock.Replace($pin.Commit,'abc')) }
Expect-Rejection { Read-BeGuiPin $manifest ($lock.Replace($pin.Tag,'v0.0.0-other')) }
Expect-Rejection { Read-BeGuiPin $manifest ($lock+[Environment]::NewLine+$lock) }
$typed=@"
version = 2

[[packages]]
name = "gui"
git = "$($pin.Git)"
selector = "tag"
tag = "$($pin.Tag)"
commit = "$($pin.Commit)"
"@
$second=Read-BeGuiPin $manifest $typed
Expect-Rejection { Read-BeGuiPin $manifest ($typed.Replace('"tag"','"branch"')) }
# Even a matching branch selector and commit must not select a floating GUI.
$floating=$line.Replace('tag =','branch =').Replace($pin.Tag,'main')
Expect-Rejection { Read-BeGuiPin ($manifest.Replace($line,$floating)) ($typed.Replace('"tag"','"branch"').Replace($pin.Tag,'main')) }
Expect-Rejection { Get-BeGuiSlot ([pscustomobject]@{Git=$pin.Git;Selector='branch';Tag='main'}) }
foreach ($invalid in 'main','v1.2.3-rc.1','v1.2.3+build','v1.02.3','v1.2','v1.2.0000000001') {
    Expect-Rejection { Read-BeGuiPin ($manifest.Replace($pin.Tag,$invalid)) ($typed.Replace($pin.Tag,$invalid)) }
}
Expect-Rejection { Read-BeGuiPin $manifest ($typed.Replace('version = 2','version = 1') -replace '(?m)^selector = "tag"\r?\n','') }
Expect-Rejection { Read-BeGuiPin $manifest ($typed.Replace($pin.Git,$pin.Git+'.git')) }
Expect-Rejection { Read-BeGuiPin $manifest ($typed + "`nselector = `"branch`"") }
$reference=[pscustomobject]@{Git=$pin.Git;Selector='tag';Tag='v0.6.0'}
if((Get-BeGuiSlot $reference) -cne 'selector-v2-bf6bb69ed5f961528a5897e3daeac84fdf9a2e211626b08cd473e64eca2a246c'){throw 'Invalid release slot'}
if((Get-BeGuiSlot $second) -cne (Get-BeGuiSlot $pin)){throw 'Different GUI cache slots'}
"wang-gui $($pin.Tag) staging, typed lock and rejection tests passed"
