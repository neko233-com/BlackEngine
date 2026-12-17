#requires -Version 7.7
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
Expect-Rejection { Read-BeGuiPin ($manifest.Replace('tag =','branch =')) $lock }
Expect-Rejection { Read-BeGuiPin ($manifest.Replace($pin.Tag,'main')) $lock }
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
if(!$second.Typed -or (Get-BeGuiSlot $second) -cnotmatch '^selector-v2-[0-9a-f]{64}$'){throw 'Invalid typed slot'}
$first=Read-BeGuiPin $manifest ($typed.Replace('version = 2','version = 1') -replace '(?m)^selector = "tag"\r?\n','')
if($first.Typed -or (Get-BeGuiSlot $first) -cne "github.com-neko233-com-wang-gui-$($pin.Tag)"){throw 'Invalid v1 slot'}
"wang-gui $($pin.Tag) staging, v1/v2 locks and rejection tests passed"
