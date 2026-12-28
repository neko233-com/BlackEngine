#requires -Version 7.7
[CmdletBinding()]
param([string]$SampleRoot,[switch]$FetchSample,[string]$Evidence,[switch]$Headless)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if(!$IsMacOS){throw 'Official Spine tests require macOS'}
if([bool]$SampleRoot -eq $FetchSample.IsPresent){throw 'Choose -SampleRoot PATH or -FetchSample'}
. "$PSScriptRoot/wang.ps1"
$compiler=Get-Wang
$engine=Split-Path $PSScriptRoot
$be="$PSScriptRoot/be.ps1"
$refs=@{
    '4.1'='77a5db0ec6d16331f5efbaa7662bba9355bd3424'
    '4.2'='0cc0803ea7003a51a1939b87262c8bedb4986494'
    '4.3'='a58210a5f2e4230ddf3a4286b3161d23ba773af0'
}
$digests=[ordered]@{
    '4.3/7-anticipation/7-anticipation.atlas'='b8b5e388a6021c3ec389eee23f68efb4fd80c4b6dca926dc9bf26f0ca8e548b6'
    '4.3/7-anticipation/sack-pro.json'='d4f5beb6bf0c0f3efb82cb0e1521048b787a7d2cde6a36ec1f1461d70c2cca97'
    '4.3/7-anticipation/sack-pro.skel'='d0c68b03154fdfdef36f00ee9995a3b66ce1e71074bb7cbb6eccf8a5d8f3f057'
    '4.3/8-follow-through/8-follow-through-pro-ball.json'='53cc8879b0dbb2c477dca29a86a9496bc03bcfd265186fcdd360736dd23d6c6f'
    '4.3/8-follow-through/8-follow-through-pro-ball.skel'='9f11f3f9a3049a1880169d6c8a45973e0b460b96fcf840916e16bea65262b0d9'
    '4.3/8-follow-through/8-follow-through-pro-pendulum.json'='a82d875c0fe60accdff94f97ddd1cfb52cd82ed8bfcff5f7c526f2aa72f4921e'
    '4.3/8-follow-through/8-follow-through-pro-pendulum.skel'='d19209ca9e422c3b0dd33652f2edebb434ec669949ab8fe4a5d04ae4a389264c'
    '4.3/8-follow-through/8-follow-through.atlas'='d42a0f66799dd19283cf07326aabfc4241cab735daf865492adbd1dda17b3545'
    '4.3/alien/alien-pro.json'='e4f75389c005114611918a3f1fdd94ecc3a84dfadb41a691f6220a01d12c02e7'
    '4.3/alien/alien-pro.skel'='ef5b1df3c71f02c96d6b4f56a90119412f7c82c36fcfe22f45a66504eacb7bab'
    '4.3/alien/alien.atlas'='bb7ad7274dbd6b66e5d99f22cdfea93f3b9ee61ff1275d0d1cee6af936b1f5f2'
    '4.3/chibi-stickers/chibi-stickers.atlas'='e8609249909788d2c3ccdf8404c346f9c1e0e98a764fa15bed101acd17f8f7b0'
    '4.3/chibi-stickers/chibi-stickers.json'='591f69af04414ef348d2df5b1446a9a8a4f7f91c153e5aee0193ecdbc9e1a046'
    '4.3/chibi-stickers/chibi-stickers.skel'='7d4b3c712d1db52776206e08a163eb95d1112a0e96813483f44feac1e0918eec'
    '4.3/coin/coin-pro.json'='9e76b564681db8908529ef9af9be1822437bc788c20c0ca54fe3f59792d269b6'
    '4.3/coin/coin-pro.skel'='3aecaa73a3e9c1470db6c48572f5c33e1e2ead885eae81ee8face7716ad8ed8c'
    '4.3/coin/coin.atlas'='661de942a6b4873697aa56dc5ffe489675f1310c56cb65b5fff7649d5adb157f'
    '4.3/diamond/diamond-pro.json'='0e98cd65a615a686a3ad9992bc545264034580ecce266ec204fdaecd7268d27a'
    '4.3/diamond/diamond-pro.skel'='ed8fd15c0f65ebda2fd6ae9d0405608a9fabc105ec2b4289cbc2f47d018a3e0f'
    '4.3/diamond/diamond.atlas'='e7add52d9a6811997a487d56b48d98c8722a8c95d12b1b11c4c70bb9fc762c8f'
    '4.3/goblins/goblins-pro.json'='f45b7a36097c60692e78fef20626103eab0532e3e40701fb29438e9d75dfa057'
    '4.3/goblins/goblins-pro.skel'='1263fa3083fbfc4a26cb9145033acedcd0540a99bb211258dc4f2ce10a056629'
    '4.3/goblins/goblins.atlas'='7245bf918b1d661d9502bf35aff39ae73541b27285fab1df983bd8e6cda5dc0a'
    '4.3/hero/hero-pro.json'='4a73da375a15a407995b43313effaf5b0a8ffcc147aa3e31e9cd2033cd32aa2f'
    '4.3/hero/hero-pro.skel'='0c1208bea4ff5b0737ba2c2916acf199279612484c83ea6bddc0e87d824b7add'
    '4.3/hero/hero.atlas'='628caf52dc01b3bd98c97d6441325a0d53466ac5f650ec54dc5a25479cc08333'
    '4.3/powerup/powerup-pro.json'='d87839b806bee6e808c02729734c9dfe0c1e8c6142204fbe6fa8349564a92209'
    '4.3/powerup/powerup-pro.skel'='171e7d30736c362ce121b1e768390f29d10e4f057e61928c47ba2c1c081f8128'
    '4.3/powerup/powerup.atlas'='5addcdff456719d02765d4183a2bf306add01aef314742a9b5191ac450b973e3'
    '4.3/raptor/raptor-pro.json'='2ba9fe06007bc7b44d412bdb5722b1cd8b5fbcd0f7a263ae1aa957a555e9742a'
    '4.3/raptor/raptor-pro.skel'='796a673fc1d0246bcd3673853e44a4e1b25d8fe2e146f4daa20d7eb402d8c726'
    '4.3/raptor/raptor.atlas'='fb6e8532cb7665542b54ab661d0cadffe0171fcfe6b192595cd6ab622b08d8e6'
    '4.1/mix-and-match/mix-and-match-pro.skel'='48d3f3194022b32035b6e000bd879dcb5259b156af9aab0e6ee49f5f0f81726a'
    '4.1/mix-and-match/mix-and-match-pro.json'='fc01c830502f42c05005eab6beab56a5da568d9be6145fa4e72427dc2b0144ff'
    '4.1/mix-and-match/mix-and-match.atlas'='4193d0ef0e747ad1fcd272cc89e0297516ca08e753aaeae1f28f65802c3d1d6c'
    '4.1/mix-and-match/mix-and-match.png'='8dd44837cee82a54d2cf9a77d0fa7c135bb5c4e763174e71128ccbd66b11274c'
    '4.2/celestial-circus/celestial-circus-pro.skel'='a502c6d1ff8acbdab30870d0190052dfdf63e9610b81f3b49ab353c2d7e68167'
    '4.2/celestial-circus/celestial-circus-pro.json'='9c948436017c8086cfbc3be67c170f3f873b689673b7c7a1995dcbbbb0eff1d6'
    '4.2/celestial-circus/celestial-circus.atlas'='6473faf0c6d7d7cd037d86e6e10ef9d6624adc881f3bd997538624d9a406163e'
    '4.2/celestial-circus/celestial-circus.png'='1f9cc52137fc3699b09f0e632274e67fa18a6dac1c570bf593ba9565d4f1b5de'
    '4.2/cloud-pot/cloud-pot.skel'='50a06589f844223f9f23344f78d45f3c03bd86caff8a3b61125a963c38ff5f75'
    '4.2/cloud-pot/cloud-pot.json'='5b138843568507c1ef53fa23bfa6c198432e1499d678ba5d6b30c5dda2363274'
    '4.2/cloud-pot/cloud-pot.atlas'='0fa5e25e321d99ae607c374d29950080e351517c8b874c858d69e0c56669a0e3'
    '4.2/cloud-pot/cloud-pot.png'='4d7120a1bd0d3525ccc7f21a059202009e13e7e963bc5322862496fcc282f145'
    '4.2/mix-and-match/mix-and-match-pro.skel'='d4e522ac8a2940a45a75eb1aa03ae476ef43d94381ae70829c4a9bfee742a8b4'
    '4.2/mix-and-match/mix-and-match-pro.json'='9460fc8b603e2a8ca722f3aa140c3f21c6878194b9424c4f0b22a7758f6cd327'
    '4.2/mix-and-match/mix-and-match.atlas'='4692316d11bd4e6f1c1e4aad02ad5a6f2132af1be21d9c55459c57122de084dc'
    '4.2/mix-and-match/mix-and-match.png'='3516b29d3afd64f0083ff95c50342abfca28f25f3ef9b770aaa46a5659e6ecdd'
    '4.2/owl/owl-pro.skel'='4a1e6239ec748bb62e654db7a29f2c12769052d4158230d61c7b97c17232f5da'
    '4.2/owl/owl-pro.json'='212580fa874e45ebe3a926f04d5a151871aa0be41f04bfd283a7633a9731f45a'
    '4.2/owl/owl.atlas'='29354987fecbaa2a0e96d03f6d2eba4aa515933d7cae248c7edab8c6308562cf'
    '4.2/owl/owl.png'='7d0fb60ceef63b6ad592b17045f57a10500ad826024210f65145f97592b921d4'
    '4.2/snowglobe/snowglobe-pro.skel'='279fc2cd7222ad23e8b7c29a3d160d2af812d21577809f81952cadd0ee2b64c1'
    '4.2/snowglobe/snowglobe-pro.json'='fd173c83ac518abc29ff2dbfd9d7496ec85e9d94062afb2339bbbc777ec4e546'
    '4.2/snowglobe/snowglobe.atlas'='8b7dec2fd462e52ec20e38549c3322a86e27da0bc0ecc0ae6239446fd6daa463'
    '4.2/snowglobe/snowglobe.png'='dc09e6f677953a05fc7c69e7609c0b50b4a985ceea404d290ab65623766fd3f7'
    '4.2/snowglobe/snowglobe_2.png'='e809e564cabd8b6d68faa74b494cbdee48780989ae0af2bdd6b075c473965440'
    '4.2/snowglobe/snowglobe_3.png'='52e792ea764420761415bf9af2c61b01f073309bbd7f361daad3faecc9f63651'
    '4.2/snowglobe/snowglobe_4.png'='cffc0149537301895a63f9b7a6335ae873ff9c21c6d9a4605475a8d4fb88036a'
    '4.2/snowglobe/snowglobe_5.png'='c2b7224f0b9d4f7a28dbcdff3500be62033e2dd858754941100273678262e1cf'
    '4.2/spineboy/spineboy-pro.skel'='1345de0e8e4729559f39060ed614429b21ab39bfc09ed2e1f58fcf054a8b5925'
    '4.2/spineboy/spineboy-pro.json'='488face411ddfad77ee3239b29431deb574d73f4feca7eca541452ad24bb6bfc'
    '4.2/spineboy/spineboy.atlas'='fc90c2a604c14bb3ae1a81f9c950660863a41654cb29c869423a86e127fa75ae'
    '4.2/spineboy/spineboy.png'='071a6adec73378eebd802a047d274deefe11abee3ce689a1e71acb4cb41e331e'
    '4.2/stretchyman/stretchyman-pro.skel'='01c411476f94a843627ac80a56c77ad95dc664554d512462f705a6dc22b4b0a1'
    '4.2/stretchyman/stretchyman-pro.json'='58d87bbcfbd6122ea24084eade48d7285b44f04f28789efc3f7802bb095a815a'
    '4.2/stretchyman/stretchyman.atlas'='64e91f4c76a3a9d9acc1a67f5a458bc917c8c7d4c57fc7a4c055aaadcecb8fc7'
    '4.2/stretchyman/stretchyman.png'='5f8d22c688e1236c59f84283383ce55ad8577acd2d604c7c1788e6c3df4dcd98'
    '4.2/tank/tank-pro.skel'='b4bb4fd8a6d6386bdfafa2a4cce443cdfd1a81a5e54720c5a9c7af7caf313601'
    '4.2/tank/tank-pro.json'='5035512282471b046711f6bd4d853fd7376321b9bca6cc35588554515af3558c'
    '4.2/tank/tank.atlas'='bcaafa241f51c58db0172734b3257def51fe8000673101b1363d098e42862b51'
    '4.2/tank/tank.png'='a0e6136583054ef86c8221ffebde45e33903b1814ab8bb78e4c021a830992a8b'
    '4.2/vine/vine-pro.skel'='d0e8aa8b891ec0465019d436e38997586dee1e5701a033f4e7a2109ff629dfa8'
    '4.2/vine/vine-pro.json'='4186a992f79d73e79d677f25bfeb9db9bd26b97c288088f4530d7bedca497a6c'
    '4.2/vine/vine.atlas'='34dfdf9ef931040a15a89f005434062bef659db27a3a00116332a888a99dfa3c'
    '4.2/vine/vine.png'='fd456093b11fd99fcc5d7380e1e49011579fd01cf46d85cb151bd5d58735bc6f'
    '4.3/celestial-circus/celestial-circus-pro.skel'='36c12d009db0d70a60d48844c871b78997cb45234cc260b76c3e623996cdb361'
    '4.3/celestial-circus/celestial-circus-pro.json'='ecc0a436669b7a8e7c1e2f51f4b25c5f9fcd603bd77d3568eb9ea595495a3268'
    '4.3/celestial-circus/celestial-circus.atlas'='aa84d948bf73c2b82e310abc27f6431d6bf3d9ed03e1eadcbc0dabad9b396d92'
    '4.3/celestial-circus/celestial-circus.png'='0cc52b1454d3962d90624740c0e8fc75a79c2811331d73c7c880a129916b28b6'
    '4.3/cloud-pot/cloud-pot.skel'='a6062d6cd7acb00c495bc4a7a319c175d0b345cfbe1172b6d67e4ffb5fefab1c'
    '4.3/cloud-pot/cloud-pot.json'='b0ff731b48d65628d90f04b1596770d84352b014757116a0aad5f59421152f8c'
    '4.3/cloud-pot/cloud-pot.atlas'='d659c6eb9df5c423aafa7ebce56a3974a119addf932ab98cff848443afcd6351'
    '4.3/cloud-pot/cloud-pot.png'='6f4597b532d357b739cb5ce8dcf9ee8a2d53b3f1c487c85c397b011ec33bd5f4'
    '4.3/mix-and-match/mix-and-match-pro.skel'='7a6035028be1857e0336ed50c0225d571ef568b8922644c685a95750a588dcc0'
    '4.3/mix-and-match/mix-and-match-pro.json'='1fafbad502ead66ed40e8eb2ce656beaa467397c8057add0028dc9a6ce96ccd6'
    '4.3/mix-and-match/mix-and-match.atlas'='007ec7f89d88cf84e3ce52f3a2577d234eed85d19e285689ad7a610623ab77d5'
    '4.3/mix-and-match/mix-and-match.png'='35bf4e48926d9fdc9d8cc44f1bb8d85c590a8b6f7086c0c154838013c7ce4f0d'
    '4.3/owl/owl-pro.skel'='38c78e78505c86322f7aad5d98ebfb7ad42ce52dde511b1e9650d7c2d9136358'
    '4.3/owl/owl-pro.json'='b07decdac61fc26d08217ce317e014cec947ccf1cbe527f61db150f72310525b'
    '4.3/owl/owl.atlas'='28ee1d480b668d2011b68a06b952b436efd02d1d2115133d5c9a2b3a42a86d1f'
    '4.3/owl/owl.png'='5fb4ceefbbdcf1171a2e94d7c1aae1363db1d5fb8986199238de09d2374e6691'
    '4.3/snowglobe/snowglobe-pro.skel'='8f78137ebea5c33e2a36518371f22df4b16dfcc3e3577054d19c6ab5a1208cfd'
    '4.3/snowglobe/snowglobe-pro.json'='dcb03251baf8e29d85cfd3ced21099774f39045a7258c1cd53488476dc651a82'
    '4.3/snowglobe/snowglobe.atlas'='5e9c1cef310713577aff6f124c8d0716c315faec068133daaa3ddf8cee5b699c'
    '4.3/snowglobe/snowglobe.png'='8e374e743f568487959f405594a0cb8aa37412338123e25bda0ff2213a7656cd'
    '4.3/snowglobe/snowglobe_2.png'='d35b0341e19680064b3121b6741875f0c95a5b0b0d2419bd201a7eb5a1f0f5e6'
    '4.3/snowglobe/snowglobe_3.png'='eac6979679130f6ce7edfe76049cc824601faad6bc97fb5259be03d94815ea1d'
    '4.3/spineboy/spineboy-pro.skel'='e10de3f2473a37139c3ad1fda14e84b29ef401475ec9fa2129e7d2a311088845'
    '4.3/spineboy/spineboy-pro.json'='24ccffc13e334e721dfd427ee2b8aea05c25b59167b5fb0bb0f9685e11d2a7d3'
    '4.3/spineboy/spineboy.atlas'='fbd452640df513d637e0a34d21c1d3ea4edb27f57bd1856ffd5530b16ee83d00'
    '4.3/spineboy/spineboy.png'='ab874448a224f8a92188e133735062c86e5f93eb7286b0fc37c5d39864e6569f'
    '4.3/stretchyman/stretchyman-pro.skel'='d3d312f9597fb1bd1a3168f0f2965937d669279e44d9b89f4b67ac9f4966d634'
    '4.3/stretchyman/stretchyman-pro.json'='ff2670687913945c09d400068adcd35b3392bde6917709d845fbc9045675fdb4'
    '4.3/stretchyman/stretchyman.atlas'='3ed15c23b620523e2cfb75f57b76997178430a47a3d9902b1aaef25c73b04f21'
    '4.3/stretchyman/stretchyman.png'='06a4ffd2c4f18bf1ffecaa9eb210cc3ace33e695cfa6f0e142fe63809c7aa6aa'
    '4.3/tank/tank-pro.skel'='f6565814bd520b06446584375ddf3ed42640e758be09d2646477321ab526aeca'
    '4.3/tank/tank-pro.json'='93916fbb35825b14ba4dbf3823a126d847f7980a4f7dcfec22004d898e9eadd5'
    '4.3/tank/tank.atlas'='003a119ec915ae5130582ba9100aa1ca37049727050d18c334261299f5d81cc5'
    '4.3/tank/tank.png'='52d92e423b47152c4611fac5c54ee07593a710cb6342fa2dd3ec72ee9b70576d'
    '4.3/vine/vine-pro.skel'='d76d6285e8dd22c329dd29ae465c7b1e924828ffbcc97f2b0e0b63ef89069c69'
    '4.3/vine/vine-pro.json'='cfb7b608a784eb9e5d0167691236b5a536e03872ed8b01293400d554f0847fc7'
    '4.3/vine/vine.atlas'='34dfdf9ef931040a15a89f005434062bef659db27a3a00116332a888a99dfa3c'
    '4.3/vine/vine.png'='fd456093b11fd99fcc5d7380e1e49011579fd01cf46d85cb151bd5d58735bc6f'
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
    # The oracle executes a separately pinned package in a private test
    # directory. The importer and game do not have access to these files.
    $pins=@{
        '4.1'=@('4.1.56','11ef229d2ce7f7c3253b0fb2dbcb1bc4550c235385bf80cdef6a48a21fd0664e',
            'de368db22e4f41f404d2e6fc096faff95f45f989e3cf2037dd88b127d35900f1','6142ee6cc2c03d3a918793e4750ae772bd3755c534d4a35e559e301acf51ec39')
        '4.2'=@('4.2.121','0310f2cc316ba4347902916daaa0ca2701769bb2d42d2c23f2a91b74ece6ea28',
            'd7a4c8901844aa6a0f41a245037fbb373ce70876bd071f2a129583b80671806c','435774fb793b0f67892899fc934f98009e64fd90ad3ab964117274e279a0f50e')
        '4.3'=@('4.3.17','57147b4daae4aeca68e51f6ccacc73312d5b555fdc16e8841916b729b323c94c',
            '2d0a56f9b2ef923c933297bd1b7dae03e90e49e79df931d85f250f76c317e82a','435774fb793b0f67892899fc934f98009e64fd90ad3ab964117274e279a0f50e')
    }
    $cache="$engine/build/spine-runtime"
    $null=[IO.Directory]::CreateDirectory($cache)
    foreach($pin in $pins.Values){
        $file="spine-core-$($pin[0]).tgz"
        $archive="$cache/$file"
        if(![IO.File]::Exists($archive)){
            if(!$FetchSample){throw "Missing $archive. Use -FetchSample for a fresh cache."}
            $tmp="$($lease.FullName)/$file"
            Invoke-WebRequest "https://registry.npmjs.org/@esotericsoftware/spine-core/-/$file" -OutFile $tmp -MaximumRetryCount 2
            if((Get-BeSha256File $tmp) -ine $pin[1]){throw 'Unexpected archive digest'}
            [IO.File]::Copy($tmp,$archive)
        }
        $payload=[IO.File]::ReadAllBytes($archive)
        if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($payload)) -ine $pin[1]){throw "Invalid digest for $file"}
        $gz=[IO.Compression.GZipStream]::new([IO.MemoryStream]::new($payload),[IO.Compression.CompressionMode]::Decompress)
        $reader=[System.Formats.Tar.TarReader]::new($gz)
        $dest=[IO.Directory]::CreateDirectory("$art/$($pin[0])/package/dist/iife").FullName
        try{
            while($null -ne ($entry=$reader.GetNextEntry())){
                if($entry.Name -cnotin 'package/dist/iife/spine-core.min.js','package/LICENSE'){continue}
                $output=[IO.File]::Open("$art/$($pin[0])/$($entry.Name)",[IO.FileMode]::CreateNew)
                try{$entry.DataStream.CopyTo($output)}finally{$output.Dispose()}
            }
        }finally{$reader.Dispose();$gz.Dispose()}
        if((Get-BeSha256File "$dest/spine-core.min.js") -ine $pin[2]){throw 'Unexpected oracle hash'}
    }
    foreach($test in 'Compare','Geometry'){
        $bin=Invoke-BeBuildBin -Wang $compiler -Root $engine -Entry "tests/spine/$test.wang" -OutDir "$($lease.FullName)/$test" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 -SlotWaitSeconds 30
        Push-Location $art
        try{
            $report=@(Invoke-BeProcess $bin.Exe.FullName @() 420 -SlotWaitSeconds 30)
            if($test -ceq 'Compare'){
                $rows=@($report|Where-Object {$_ -cmatch ' bad=0 '})
                if($rows.Count -ne 334){throw "Incomplete animation sweep $($rows.Count)"}
                $frames=0;$values=0
                foreach($row in $rows){
                    if($row -cnotmatch ' n=(\d+) values=(\d+) '){throw 'Incomplete sample'}
                    $frames+=[int]$Matches[1];$values+=[int]$Matches[2]
                }
                "Matrix comparison OK $frames frames $values values"
            }elseif($report[-1] -cne 'matched=2289126'){throw "Incomplete mesh comparison $($report[-1])"}
            else{$report[-1]}
        }finally{Pop-Location}
    }
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -Project $game -ScenePreset gameplay
    foreach($row in '4.1/mix-and-match/json','4.2/tank/skel','4.3/spineboy/skel','4.3/stretchyman/skel',
        '4.3/celestial-circus/json','4.3/celestial-circus/skel','4.2/snowglobe/skel'){
        $v,$name,$kind=$row.Split('/')
        $id=if($kind -eq 'json' -and $v -eq '4.3'){'circus-json'}else{$name}
        $result=& $be spine import $game "$art/$v/$name/$name-pro.$kind" --name $id|ConvertFrom-Json
        if(!$result.imported -or $result.runtime -cne 'wang' -or !$result.version.StartsWith("$v.") -or
            !$result.constraints.Count -or $result.warnings.Count){throw "Pure Wang import failed for $name"}
    }
    Copy-Item "$PSScriptRoot/test-spine-official.wang.in" "$game/SpineQA.wang"
    Push-Location $game
    try{
        $bin=Invoke-BeBuildBin -Wang $compiler -Root $game -Entry SpineQA.wang -OutDir "$($lease.FullName)/bin" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 -SlotWaitSeconds 30
        $report=@(Invoke-BeProcess $bin.Exe.FullName @() 180 -SlotWaitSeconds 30)
        if($report[-1] -cne 'replayed values=3516'){throw "Incomplete reference comparison: $report"}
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
    $payload=Get-ChildItem "$game/assets/spine","$game/src/be/spine" -Recurse -File
    if($payload.Name -match '\.js$|MacCore|CoreAdapter|Official\.wang' -or
        (Select-String -Path "$game/src/be/spine/*.wang" -Pattern 'JavaScriptCore|spine-core\.min|Ptr\.Resolve')){
        throw 'Unexpected dependency in game'
    }
    'Wang standalone game OK'
}finally{Close-BeRunCache $lease}
