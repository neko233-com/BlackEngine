#requires -Version 7.7
# Check receipt binding and tamper rejection without running foreign modules.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../tools/wang.ps1"
. "$PSScriptRoot/embed-sdk.ps1"
function Assert-WebSdkRejected([scriptblock]$Action,[string]$Reason){
    try{$null=& $Action}catch{if($_.Exception.Message -notlike "$Reason*"){throw};return}
    throw "Unexpected Web SDK acceptance: $Reason"
}
$run=New-BeRunCache
try{
    $install=$run.FullName
    $sdk=[IO.Directory]::CreateDirectory("$install/sdk/web").FullName
    $bundle=[IO.Directory]::CreateDirectory("$install/bootstrap/windows-x64").FullName
    $compiler="$bundle/blackengine-wang-windows-x64.exe"
    [IO.File]::WriteAllText($compiler,'inert Windows compiler fixture')
    $header=[Convert]::FromHexString('0061736D01000000')
    [IO.File]::WriteAllBytes("$sdk/wang_wasm.wasm",$header)
    [IO.File]::WriteAllBytes("$sdk/wang_embed.wasm",($header+[byte[]]@(0,1,0)))
    $commit='b'*40
    $receipt=[ordered]@{format='be.web-embed/2';source=$commit;compilerSha256=(Get-BeRuntimeHash $compiler)
        target='wasm32-unknown-unknown';gameplaySha256=(Get-BeRuntimeHash "$sdk/wang_wasm.wasm")
        embedSha256=(Get-BeRuntimeHash "$sdk/wang_embed.wasm");abi=2;scratch=1}
    $text=$receipt|ConvertTo-Json -Compress
    [IO.File]::WriteAllText("$sdk/web-embed.json",$text)
    $catalog=[ordered]@{schema='be.desktop-distribution/1';target='windows-x64';profile='Full';files=[ordered]@{}}
    foreach($path in 'sdk/web/web-embed.json','sdk/web/wang_embed.wasm','sdk/web/wang_wasm.wasm',
                     'bootstrap/windows-x64/blackengine-wang-windows-x64.exe'){
        $catalog.files[$path]=Get-BeRuntimeHash "$install/$path"
    }
    [IO.File]::WriteAllText("$install/distribution.json",($catalog|ConvertTo-Json -Compress))
    $selected=Read-BeInstalledWebSdk $install $compiler $commit
    if($selected.gameplaySha256 -ceq $selected.embedSha256 -or $selected.source -cne $commit){throw 'Wrong Web SDK binding'}
    Assert-WebSdkRejected {Read-BeInstalledWebSdk $install $compiler ('c'*40)} 'Web SDK source'
    [IO.File]::WriteAllText("$sdk/web-embed.json",$text.Replace('"scratch":1','"scratch":2'))
    Assert-WebSdkRejected {Read-BeInstalledWebSdk $install $compiler $commit} 'Unsupported Web presentation ABI'
    [IO.File]::WriteAllText("$sdk/web-embed.json",$text+' ')
    Assert-WebSdkRejected {Read-BeInstalledWebSdk $install $compiler $commit} 'Installed Web SDK digest mismatch'
    [IO.File]::WriteAllText("$sdk/web-embed.json",$text)
    [IO.File]::WriteAllBytes("$sdk/wang_wasm.wasm",($header+[byte[]]@(0,1,0)))
    Assert-WebSdkRejected {Read-BeInstalledWebSdk $install $compiler $commit} 'Gameplay Wasm digest mismatch'
    [IO.File]::WriteAllBytes("$sdk/wang_wasm.wasm",$header)
    [IO.File]::WriteAllBytes("$sdk/wang_embed.wasm",$header)
    Assert-WebSdkRejected {Read-BeInstalledWebSdk $install $compiler $commit} 'Presentation Wasm digest mismatch'
    [IO.File]::AppendAllText($compiler,'altered')
    Assert-WebSdkRejected {Read-BeInstalledWebSdk $install $compiler $commit} 'Web SDK compiler differs'
    [ordered]@{ok=$true;profile='windows-x64/Full';rejections=6}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $run}
