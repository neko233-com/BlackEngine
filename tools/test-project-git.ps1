#requires -Version 7.7
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/project-git-excel.ps1"
$run=New-BeRunCache
$repo=Join-Path $run.FullName '项目 Git'
$remote=Join-Path $run.FullName 'remote.git'
$git=(Get-Command git -CommandType Application | Select-Object -First 1).Source
$be=Join-Path $PSScriptRoot 'be.ps1'

function Git([string[]]$Arguments){
    $output=& $git -C $repo @Arguments 2>&1
    if($LASTEXITCODE){throw "Fixture Git failed: $output"}
    $output
}

function Workbook([string]$A,[string]$B,[string]$C){
    $xml='<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1">'+
        '<c r="A1" t="inlineStr"><is><t>'+$A+'</t></is></c><c r="B1" t="inlineStr"><is><t>'+$B+'</t></is></c>'+
        '<c r="C1" t="inlineStr"><is><t>'+$C+'</t></is></c></row></sheetData></worksheet>'
    $content=[ordered]@{
        '[Content_Types].xml'='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>'
        '_rels/.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>'
        'xl/workbook.xml'='<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Config" sheetId="1" r:id="rId1"/></sheets></workbook>'
        'xl/_rels/workbook.xml.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>'
        'xl/worksheets/sheet1.xml'=$xml
    }
    $file=[IO.File]::Create((Join-Path $repo '配置.xlsx'))
    $zip=[IO.Compression.ZipArchive]::new($file,[IO.Compression.ZipArchiveMode]::Create)
    try{
        foreach($part in $content.Keys){$member=$zip.CreateEntry($part).Open();try{$member.Write([Text.Encoding]::UTF8.GetBytes($content[$part]))}finally{$member.Dispose()}}
    }finally{$zip.Dispose();$file.Dispose()}
}

function Wave([int16]$Peak){
    $stream=[IO.MemoryStream]::new()
    $writer=[IO.BinaryWriter]::new($stream,[Text.Encoding]::ASCII,$true)
    try{
        $writer.Write([Text.Encoding]::ASCII.GetBytes('RIFF'));$writer.Write([uint32]356)
        $writer.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '));$writer.Write([uint32]16)
        $writer.Write([uint16]1);$writer.Write([uint16]1);$writer.Write([uint32]16000);$writer.Write([uint32]32000)
        $writer.Write([uint16]2);$writer.Write([uint16]16);$writer.Write([Text.Encoding]::ASCII.GetBytes('data'));$writer.Write([uint32]320)
        for($i=0;$i -lt 160;$i++){$writer.Write($Peak)}
        $writer.Flush();[IO.File]::WriteAllBytes((Join-Path $repo 'Pulse.wav'),$stream.ToArray())
    }finally{$writer.Dispose();$stream.Dispose()}
}

function Write-Example([string]$Source,[string[]]$Cells,[int16]$Peak){
    [IO.File]::WriteAllText((Join-Path $repo '脚本 source.wang'),$Source+"`n")
    Workbook $Cells[0] $Cells[1] $Cells[2]
    Wave $Peak
    $image=[byte[]]::new(58)
    $image[0]=66;$image[1]=77;$image[2]=58;$image[10]=54;$image[14]=40
    $image[18]=1;$image[22]=1;$image[26]=1;$image[28]=24
    $image[54]=[byte]($Peak%256);$image[55]=64;$image[56]=128
    [IO.File]::WriteAllBytes((Join-Path $repo '美术.bmp'),$image)
}

function BeGit([string[]]$Arguments){& $be git @Arguments | ConvertFrom-Json -AsHashtable}
try{
    [void][IO.Directory]::CreateDirectory($repo)
    [IO.File]::WriteAllText((Join-Path $repo 'blackengine.project.json'),'{}')
    $null=Git @('init','-q','-b','main')
    $null=Git @('config','user.name','BlackEngine fixture')
    $null=Git @('config','user.email','fixture@example.invalid')
    $null=Git @('config','commit.gpgsign','false')
    $null=Git @('config','push.default','current')
    Write-Example 'fn Value(){return 1;}' @('a','b','c') 500
    $null=Git @('add','.')
    $null=BeGit @('commit',$repo,'Base fixture')
    $null=Git @('switch','-q','-c','incoming')
    Write-Example 'fn Value(){return 20;}' @('a','their b','their c') 3000
    $null=Git @('add','.')
    $null=BeGit @('commit',$repo,'Incoming fixture')
    $null=Git @('switch','-q','main')
    Write-Example 'fn Value(){return 10;}' @('my a','my b','c') 1000
    foreach($file in '脚本 source.wang','配置.xlsx','Pulse.wav','美术.bmp'){$null=BeGit @('stage',$repo,$file)}
    $null=BeGit @('commit',$repo,'My fixture')
    $state=BeGit @('merge',$repo,'incoming')
    if($state.conflicts.Count -ne 4){throw 'Expected four conflicts'}
    $code=BeGit @('preview',$repo,'脚本 source.wang')
    if($code.kind -cne 'text' -or $code.result -cnotmatch '<<<<<<< MINE' -or $code.ours -cnotmatch '10' -or $code.theirs -cnotmatch '20'){throw 'Missing 3-way text preview'}
    $output=Join-Path $run.FullName 'result.wang'
    [IO.File]::WriteAllText($output,"fn Value(){return 30;}`n")
    [IO.File]::AppendAllText((Join-Path $repo '脚本 source.wang'),"// external editor change`n")
    $stale=$false
    try{$null=BeGit @('resolve',$repo,'脚本 source.wang','result',$code.token,$output)}
    catch{if($_.Exception.Message -notmatch 'Conflict changed'){throw};$stale=$true}
    if(!$stale){throw 'Stale conflict token was accepted'}
    $code=BeGit @('preview',$repo,'脚本 source.wang')
    $null=BeGit @('resolve',$repo,'脚本 source.wang','result',$code.token,$output)
    if((Get-Content -LiteralPath (Join-Path $repo '脚本 source.wang') -Raw) -cnotmatch '30'){throw 'Text result was not staged'}
    $book=BeGit @('preview',$repo,'配置.xlsx')
    if($book.kind -cne 'excel' -or $book.mergeError -or $book.cells.Count -ne 3 -or $book.conflicts -ne 1){throw "Unexpected Excel merge: $($book.mergeError)"}
    $pick=Join-Path $run.FullName 'choices.json'
    [IO.File]::WriteAllText($pick,'{"xl/worksheets/sheet1.xml!B1":"theirs"}')
    $null=BeGit @('resolve',$repo,'配置.xlsx','result',$book.token,$pick)
    $merged=Read-BeGitWorkbook ([IO.File]::ReadAllBytes((Join-Path $repo '配置.xlsx')))
    $cells=$merged.sheets['xl/worksheets/sheet1.xml'].cells
    if((Show-BeGitCell $cells['A1']) -cne 'my a' -or (Show-BeGitCell $cells['B1']) -cne 'their b' -or
       (Show-BeGitCell $cells['C1']) -cne 'their c'){throw 'Excel cell merge lost a compatible change'}
    $audio=BeGit @('preview',$repo,'Pulse.wav')
    if($audio.kind -cne 'audio' -or $audio.tracks['2'].peaks[0][0] -ne 1000 -or $audio.tracks['3'].peaks[0][0] -ne 3000){throw 'Expected separate WAV waveforms'}
    $null=BeGit @('resolve',$repo,'Pulse.wav','theirs',$audio.token)
    $art=BeGit @('preview',$repo,'美术.bmp')
    if($art.kind -cne 'art' -or !(Test-Path -LiteralPath $art.images['2'] -PathType Leaf) -or
        (Get-FileHash -LiteralPath $art.images['2']).Hash -ceq (Get-FileHash -LiteralPath $art.images['3']).Hash){
        throw 'Expected two distinct local image previews'
    }
    $null=BeGit @('resolve',$repo,'美术.bmp','ours',$art.token)
    if((BeGit @('status',$repo)).conflicts.Count){throw 'Resolved index still reports conflicts'}
    $null=BeGit @('commit',$repo,'Merge fixture')
    $null=& $git init -q --bare $remote
    if($LASTEXITCODE){throw 'Could not initialize disposable remote'}
    $null=Git @('remote','add','origin',$remote)
    $null=BeGit @('push',$repo)
    $head=(Git @('rev-parse','HEAD')).Trim()
    $pushed=(& $git -C $remote rev-parse --verify refs/heads/main).Trim()
    if($LASTEXITCODE -or $head -cne $pushed){throw 'Disposable remote did not receive the merge'}
    [ordered]@{ok=$true;text=$true;excel=$true;art=$true;audio=$true;staleRejected=$stale;staged=4;remote='disposable local bare repository'}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $run}
