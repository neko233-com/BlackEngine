#requires -Version 7.7
[CmdletBinding()]
param([string]$SampleRoot,[switch]$FetchSample,[string]$Evidence,[switch]$Headless)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if(!$IsMacOS){throw 'Official Spine tests require macOS'}
if([bool]$SampleRoot -eq $FetchSample.IsPresent){throw 'Choose -SampleRoot PATH or -FetchSample'}
. "$PSScriptRoot/wang.ps1"
$compiler=Get-Wang
$be="$PSScriptRoot/be.ps1"
$refs=@{
    '4.1'='77a5db0ec6d16331f5efbaa7662bba9355bd3424'
    '4.2'='0cc0803ea7003a51a1939b87262c8bedb4986494'
    '4.3'='a58210a5f2e4230ddf3a4286b3161d23ba773af0'
}
$digests=[ordered]@{
    '4.1/mix-and-match/mix-and-match-pro.json'='fc01c830502f42c05005eab6beab56a5da568d9be6145fa4e72427dc2b0144ff'
    '4.1/mix-and-match/mix-and-match.atlas'='4193d0ef0e747ad1fcd272cc89e0297516ca08e753aaeae1f28f65802c3d1d6c'
    '4.1/mix-and-match/mix-and-match.png'='8dd44837cee82a54d2cf9a77d0fa7c135bb5c4e763174e71128ccbd66b11274c'
    '4.2/snowglobe/snowglobe-pro.skel'='279fc2cd7222ad23e8b7c29a3d160d2af812d21577809f81952cadd0ee2b64c1'
    '4.2/snowglobe/snowglobe.atlas'='8b7dec2fd462e52ec20e38549c3322a86e27da0bc0ecc0ae6239446fd6daa463'
    '4.2/snowglobe/snowglobe_2.png'='e809e564cabd8b6d68faa74b494cbdee48780989ae0af2bdd6b075c473965440'
    '4.2/snowglobe/snowglobe_3.png'='52e792ea764420761415bf9af2c61b01f073309bbd7f361daad3faecc9f63651'
    '4.2/snowglobe/snowglobe_4.png'='cffc0149537301895a63f9b7a6335ae873ff9c21c6d9a4605475a8d4fb88036a'
    '4.2/snowglobe/snowglobe_5.png'='c2b7224f0b9d4f7a28dbcdff3500be62033e2dd858754941100273678262e1cf'
    '4.2/snowglobe/snowglobe.png'='dc09e6f677953a05fc7c69e7609c0b50b4a985ceea404d290ab65623766fd3f7'
    '4.2/tank/tank-pro.skel'='b4bb4fd8a6d6386bdfafa2a4cce443cdfd1a81a5e54720c5a9c7af7caf313601'
    '4.2/tank/tank.atlas'='bcaafa241f51c58db0172734b3257def51fe8000673101b1363d098e42862b51'
    '4.2/tank/tank.png'='a0e6136583054ef86c8221ffebde45e33903b1814ab8bb78e4c021a830992a8b'
    '4.3/celestial-circus/celestial-circus-pro.skel'='36c12d009db0d70a60d48844c871b78997cb45234cc260b76c3e623996cdb361'
    '4.3/celestial-circus/celestial-circus.atlas'='aa84d948bf73c2b82e310abc27f6431d6bf3d9ed03e1eadcbc0dabad9b396d92'
    '4.3/celestial-circus/celestial-circus.png'='0cc52b1454d3962d90624740c0e8fc75a79c2811331d73c7c880a129916b28b6'
    '4.3/celestial-circus/celestial-circus-pro.json'='ecc0a436669b7a8e7c1e2f51f4b25c5f9fcd603bd77d3568eb9ea595495a3268'
    '4.3/spineboy/spineboy-pro.skel'='e10de3f2473a37139c3ad1fda14e84b29ef401475ec9fa2129e7d2a311088845'
    '4.3/spineboy/spineboy.atlas'='fbd452640df513d637e0a34d21c1d3ea4edb27f57bd1856ffd5530b16ee83d00'
    '4.3/spineboy/spineboy.png'='ab874448a224f8a92188e133735062c86e5f93eb7286b0fc37c5d39864e6569f'
    '4.3/stretchyman/stretchyman-pro.skel'='d3d312f9597fb1bd1a3168f0f2965937d669279e44d9b89f4b67ac9f4966d634'
    '4.3/stretchyman/stretchyman.atlas'='3ed15c23b620523e2cfb75f57b76997178430a47a3d9902b1aaef25c73b04f21'
    '4.3/stretchyman/stretchyman.png'='06a4ffd2c4f18bf1ffecaa9eb210cc3ace33e695cfa6f0e142fe63809c7aa6aa'
}
$lease=New-BeRunCache
try{
    $art="$($lease.FullName)/art"
    $game="$($lease.FullName)/project"
    foreach($key in $digests.Keys){
        $v,$asset,$file=$key.Split('/')
        $null=[IO.Directory]::CreateDirectory("$art/$v/$asset")
        if($FetchSample){
            Invoke-WebRequest "https://raw.githubusercontent.com/EsotericSoftware/spine-runtimes/$($refs[$v])/examples/$asset/export/$file" -OutFile "$art/$key" -MaximumRetryCount 2
        }else{Copy-Item -LiteralPath "$SampleRoot/$key" "$art/$key"}
        if((Get-BeSha256File "$art/$key") -cne $digests[$key]){throw "Wrong fixture $key"}
    }
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -Project $game -ScenePreset gameplay
    foreach($row in '4.1/mix-and-match/json','4.2/tank/skel','4.3/spineboy/skel','4.3/stretchyman/skel',
        '4.3/celestial-circus/json','4.3/celestial-circus/skel','4.2/snowglobe/skel'){
        $v,$name,$kind=$row.Split('/')
        $id=if($kind -eq 'json' -and $v -eq '4.3'){'circus-json'}else{$name}
        $result=& $be spine import $game "$art/$v/$name/$name-pro.$kind" --runtime official --name $id|ConvertFrom-Json
        if(!$result.imported -or $result.runtime -cne 'official' -or !$result.runtimeVersion.StartsWith("$v.") -or
            !$result.constraints.Count -or $result.warnings.Count -or ![IO.File]::Exists("$game/assets/spine/$id/LICENSE-Spine-Runtimes.txt")){
            throw "Official runtime not ready for $name"
        }
    }
    Copy-Item "$PSScriptRoot/test-spine-official.wang.in" "$game/SpineQA.wang"
    Push-Location $game
    try{
        $bin=Invoke-BeBuildBin -Wang $compiler -Root $game -Entry SpineQA.wang -OutDir "$($lease.FullName)/bin" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 -SlotWaitSeconds 30
        $report=@(Invoke-BeProcess $bin.Exe.FullName @() 180 -SlotWaitSeconds 30)
        if($report[-1] -cne 'matched values=3516'){throw "Incomplete reference comparison: $report"}
        $report
    }finally{Pop-Location}
    if(!$Headless){
        if(!$Evidence){$Evidence="$PSScriptRoot/../build/shots/physics-$([guid]::NewGuid().ToString('N'))"}
        if([IO.Path]::Exists($Evidence)){throw 'Expected a new proof directory'}
        $null=[IO.Directory]::CreateDirectory($Evidence)
        foreach($row in 'snowglobe/shake','celestial-circus/swing'){
            $id,$animation=$row.Split('/')
            $null=& $be spine select $game $id --animation $animation
            $a=& $be spine render $game "$Evidence/$id.png" --sample 850 --physics on|ConvertFrom-Json
            $b=& $be spine render $game "$Evidence/$id-off.png" --sample 850 --physics off|ConvertFrom-Json
            if($a.sha256 -ceq $b.sha256 -or $a.gpu.triangles -lt 100){throw "No visible physics for $id"}
        }
        & $be spine arena $game --verify "$Evidence/arena"
    }
    $active=(& $be spine inspect $game|ConvertFrom-Json).name
    [IO.File]::AppendAllText("$game/assets/spine/$active/spine-core.min.js","/*unexpected*/")
    $blocked=$false
    try{$null=& $be spine inspect $game}catch{if($_.Exception.Message -notlike '*dependency mismatch*'){throw};$blocked=$true}
    if(!$blocked){throw 'Unpinned runtime was accepted'}
    'Spine Runtime integrity OK'
}finally{Close-BeRunCache $lease}
