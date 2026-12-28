#requires -Version 7.7
# Opt-in official runtime. Verify the npm archive before reading two entries,
# never execute installation hooks or evaluate code from the asset directory.
function Get-BeSpineVersion([string]$Model) {
    if($Model.EndsWith('.json')){
        $v=(Get-Content -LiteralPath $Model -Raw | ConvertFrom-Json -AsHashtable -Depth 128 -DateKind String).skeleton.spine
    }else{
        $stream=[IO.File]::OpenRead($Model)
        try{
            $head=[byte[]]::new(9);$stream.ReadExactly($head)
            $n=[int]$head[8]-1
            if($n -lt 5 -or $n -gt 64){throw 'Invalid SKEL version header'}
            $version=[byte[]]::new($n);$stream.ReadExactly($version)
            $v=[Text.Encoding]::ASCII.GetString($version)
        }finally{$stream.Dispose()}
    }
    if($v -cnotmatch '\A(4\.[123])\.\d+([-+][a-zA-Z0-9.-]+)?\z'){throw "Unsupported official Spine export $v"}
    return $Matches[1]
}
function Copy-BeSpineCore([string]$Model,[string]$Dest,[string]$Cache,[string]$Existing){
    if(!$IsMacOS){throw 'The official Spine backend currently requires macOS'}
    $minor=Get-BeSpineVersion $Model
    $pins=@{
        '4.1'=@('4.1.56','11ef229d2ce7f7c3253b0fb2dbcb1bc4550c235385bf80cdef6a48a21fd0664e',
            'de368db22e4f41f404d2e6fc096faff95f45f989e3cf2037dd88b127d35900f1','6142ee6cc2c03d3a918793e4750ae772bd3755c534d4a35e559e301acf51ec39')
        '4.2'=@('4.2.121','0310f2cc316ba4347902916daaa0ca2701769bb2d42d2c23f2a91b74ece6ea28',
            'd7a4c8901844aa6a0f41a245037fbb373ce70876bd071f2a129583b80671806c','435774fb793b0f67892899fc934f98009e64fd90ad3ab964117274e279a0f50e')
        '4.3'=@('4.3.17','57147b4daae4aeca68e51f6ccacc73312d5b555fdc16e8841916b729b323c94c',
            '2d0a56f9b2ef923c933297bd1b7dae03e90e49e79df931d85f250f76c317e82a','435774fb793b0f67892899fc934f98009e64fd90ad3ab964117274e279a0f50e')
    }
    $pin=$pins[$minor]
    $files=[ordered]@{'package/dist/iife/spine-core.min.js'='spine-core.min.js';'package/LICENSE'='Spine-Runtimes-LICENSE.txt'}
    if($Existing){
        foreach($name in $files.Values){
            $src=Checked-Input "$Existing/$name" 1MB
            [IO.File]::Copy($src.FullName,"$Dest/$name")
        }
    }else{
        $file="spine-core-$($pin[0]).tgz"
        $archive="$Cache/$file"
        Assert-BeRuntimePath $archive
        $null=[IO.Directory]::CreateDirectory($Cache)
        if(![IO.File]::Exists($archive)){
            if($env:BLACKENGINE_OFFLINE -eq '1'){throw "Official Spine $minor not cached. Run one online import with --runtime official."}
            $tmp="$archive.$([guid]::NewGuid().ToString('N')).tmp"
            try{
                Invoke-WebRequest "https://registry.npmjs.org/@esotericsoftware/spine-core/-/$file" -OutFile $tmp -MaximumRetryCount 2 -OperationTimeoutSeconds 60
                if((Get-BeSha256File $tmp) -ine $pin[1]){throw "Invalid digest for $file"}
                try{[IO.File]::Move($tmp,$archive)}catch [IO.IOException]{if(![IO.File]::Exists($archive)){throw}}
            }finally{[IO.File]::Delete($tmp)}
        }
        $null=Checked-Input $archive 10MB
        $payload=[IO.File]::ReadAllBytes($archive)
        if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($payload)) -ine $pin[1]){throw "Invalid digest for $file"}
        $gz=[IO.Compression.GZipStream]::new([IO.MemoryStream]::new($payload),[IO.Compression.CompressionMode]::Decompress)
        $reader=[System.Formats.Tar.TarReader]::new($gz)
        try{
            while($null -ne ($entry=$reader.GetNextEntry())){
                if(!$files.Contains($entry.Name)){continue}
                if($entry.Length -gt 1MB -or !$entry.DataStream){throw 'Unexpected Spine module entry'}
                $output=[IO.File]::Open("$Dest/$($files[$entry.Name])",[IO.FileMode]::CreateNew)
                try{$entry.DataStream.CopyTo($output)}finally{$output.Dispose()}
            }
        }finally{$reader.Dispose();$gz.Dispose()}
    }
    $idx=2
    foreach($name in $files.Values){
        if((Get-BeSha256File "$Dest/$name") -ine $pin[$idx]){throw "Spine $minor dependency mismatch for $name"}
        $idx++
    }
    [IO.File]::Copy("$PSScriptRoot/../src/lib/spine/LICENSE-Spine-Runtimes.txt","$Dest/LICENSE-Spine-Runtimes.txt")
    return @($files.Values)+@('LICENSE-Spine-Runtimes.txt')
}
