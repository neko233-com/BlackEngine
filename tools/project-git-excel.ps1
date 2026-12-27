#requires -Version 7.7
# Merge OOXML cells only when workbook layout and dependent parts agree.
$script:GitSheetNamespace=[Xml.Linq.XNamespace]::Get('http://schemas.openxmlformats.org/spreadsheetml/2006/main')

function Read-BeSheetXml([byte[]]$Bytes){
    $settings=[Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing=[Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver=$null
    $settings.MaxCharactersInDocument=4194304
    $stream=[IO.MemoryStream]::new($Bytes,$false)
    $reader=[Xml.XmlReader]::Create($stream,$settings)
    try{return [Xml.Linq.XDocument]::Load($reader)}finally{$reader.Dispose();$stream.Dispose()}
}

function Read-BeGitWorkbook([byte[]]$Bytes){
    if(!$Bytes -or $Bytes.Length -gt 16777216){throw 'Expected a bounded .xlsx workbook'}
    $source=[IO.MemoryStream]::new($Bytes,$false)
    $zip=[IO.Compression.ZipArchive]::new($source,[IO.Compression.ZipArchiveMode]::Read)
    $parts=[Collections.Generic.Dictionary[string,byte[]]]::new([StringComparer]::Ordinal)
    try{
        if($zip.Entries.Count -gt 512){throw 'Workbook has too many entries'}
        $total=0L
        foreach($entry in $zip.Entries){
            if($entry.FullName.EndsWith('/')){continue}
            if($entry.FullName -cnotmatch '\A[A-Za-z0-9_./\[\]-]+\z' -or $entry.FullName.StartsWith('/') -or
                $entry.FullName.Contains('..') -or $parts.ContainsKey($entry.FullName) -or $entry.Length -gt 4194304){throw 'Unsupported workbook entry'}
            $total+=$entry.Length
            if($total -gt 33554432){throw 'Workbook expanded size exceeds the limit'}
            $buffer=[byte[]]::new($entry.Length)
            $stream=$entry.Open()
            try{$stream.ReadExactly($buffer);if($stream.ReadByte() -ne -1){throw 'Workbook entry length changed'}}finally{$stream.Dispose()}
            $parts[$entry.FullName]=$buffer
        }
    }finally{$zip.Dispose();$source.Dispose()}
    if(!$parts.ContainsKey('xl/workbook.xml') -or !$parts.ContainsKey('[Content_Types].xml')){throw 'Missing OOXML workbook parts'}
    $ns=$script:GitSheetNamespace
    $strings=@()
    if($parts.ContainsKey('xl/sharedStrings.xml')){$strings=@((Read-BeSheetXml $parts['xl/sharedStrings.xml']).Root.Elements($ns+'si'))}
    $sheets=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach($part in $parts.Keys){
        if($part -cnotmatch '\Axl/worksheets/sheet[0-9]+\.xml\z'){continue}
        $doc=Read-BeSheetXml $parts[$part]
        $sheetData=$doc.Root.Element($ns+'sheetData')
        if($null -eq $sheetData){throw 'Worksheet is missing sheetData'}
        $cells=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        foreach($row in @($sheetData.Elements($ns+'row'))){
            foreach($cell in @($row.Elements($ns+'c'))){
                $address=[string]$cell.Attribute('r').Value
                if($address -cnotmatch '\A[A-Z]{1,3}[1-9][0-9]{0,6}\z' -or $cells.ContainsKey($address)){throw 'Invalid or duplicate worksheet cell'}
                $formula=$cell.Element($ns+'f')
                if($formula -and $formula.Attribute('t')){throw 'Shared or array formulas require selecting one workbook'}
                $type=$cell.Attribute('t')
                if($type -and $type.Value -ceq 's'){
                    $indexText=$cell.Element($ns+'v').Value
                    if($indexText -cnotmatch '\A[0-9]{1,9}\z' -or [int]$indexText -ge $strings.Count){throw 'Invalid shared string index'}
                    $inline=[Xml.Linq.XElement]::new($strings[[int]$indexText])
                    $inline.Name=$ns+'is'
                    $cell.Element($ns+'v').Remove()
                    $cell.SetAttributeValue('t','inlineStr')
                    $cell.Add($inline)
                }
                $cells[$address]=$cell.ToString([Xml.Linq.SaveOptions]::DisableFormatting)
                $cell.Remove()
            }
            if(@($row.Elements()).Count -eq 0 -and @($row.Attributes() | Where-Object {$_.Name.LocalName -notin 'r','spans'}).Count -eq 0){$row.Remove()}
        }
        $dimension=$doc.Root.Element($ns+'dimension');if($dimension){$dimension.Remove()}
        $sheets[$part]=@{doc=$doc;cells=$cells;structure=$doc.ToString([Xml.Linq.SaveOptions]::DisableFormatting)}
    }
    if(!$sheets.Count){throw 'No mergeable worksheets'}
    return @{parts=$parts;sheets=$sheets}
}

function Merge-BeGitWorkbook([byte[]]$Base,[byte[]]$Ours,[byte[]]$Theirs,$Choices,[switch]$Write){
    $original=Read-BeGitWorkbook $Base
    $left=Read-BeGitWorkbook $Ours
    $right=Read-BeGitWorkbook $Theirs
    $reference=$original.parts
    $parts=@($reference.Keys)+@($left.parts.Keys)+@($right.parts.Keys) | Sort-Object -CaseSensitive -Unique
    $ignore='xl/sharedStrings.xml','docProps/core.xml','docProps/app.xml'
    foreach($part in $parts){
        if($part -cin $ignore){continue}
        if(!$reference.ContainsKey($part) -or !$left.parts.ContainsKey($part) -or !$right.parts.ContainsKey($part)){
            throw 'Workbook parts changed and require choosing one workbook'
        }
        if($original.sheets.ContainsKey($part)){
            if($original.sheets[$part].structure -cne $left.sheets[$part].structure -or
                $original.sheets[$part].structure -cne $right.sheets[$part].structure){throw 'Worksheet structure changed and requires choosing one workbook'}
        }else{
            $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($reference[$part]))
            if($digest -cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($left.parts[$part])) -or
                $digest -cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($right.parts[$part]))){
                throw "Workbook support part changed ($part)"
            }
        }
    }
    if($reference.ContainsKey('xl/calcChain.xml')){throw 'Calculated workbook dependency chains require choosing one workbook'}
    $changes=[Collections.Generic.List[object]]::new();$unresolved=0
    $ns=$script:GitSheetNamespace
    foreach($part in ($original.sheets.Keys | Sort-Object -CaseSensitive)){
        $before=$original.sheets[$part].cells;$oursCells=$left.sheets[$part].cells;$theirsCells=$right.sheets[$part].cells
        $keys=(@($before.Keys)+@($oursCells.Keys)+@($theirsCells.Keys) | Sort-Object -CaseSensitive -Unique)
        if(@($keys).Count -gt 32000){throw 'Worksheet cell limit exceeded'}
        $sheetData=$left.sheets[$part].doc.Root.Element($ns+'sheetData')
        foreach($address in $keys){
            $b=$before[$address];$l=$oursCells[$address];$r=$theirsCells[$address]
            $chosen=$l;$id="$part!$address";$side='ours'
            if($l -ceq $r){$side='same'}
            elseif($l -ceq $b){$chosen=$r;$side='theirs'}
            elseif($r -cne $b){
                $side='conflict'
                if($Choices -and $Choices.ContainsKey($id)){
                    if($Choices[$id] -ceq 'theirs'){$chosen=$r;$side='theirs'}
                    elseif($Choices[$id] -ceq 'ours'){$side='ours'}
                    else{throw "Invalid resolution for $id"}
                }else{++$unresolved;$chosen=$null}
            }
            if($l -cne $b -or $r -cne $b){
                if($changes.Count -ge 2000){throw 'Too many changed workbook cells for this merge'}
                $changes.Add([ordered]@{id=$id;cell=$address;sheet=[IO.Path]::GetFileNameWithoutExtension($part)
                    ours=(Show-BeGitCell $l);theirs=(Show-BeGitCell $r);result=(Show-BeGitCell $chosen);choice=$side})
            }
            if($Write -and $chosen){
                $cell=[Xml.Linq.XElement]::Parse($chosen)
                $rowNumber=[int]($address -replace '^[A-Z]+','')
                $row=$sheetData.Elements($ns+'row') | Where-Object {[int]$_.Attribute('r').Value -eq $rowNumber} | Select-Object -First 1
                if(!$row){
                    $row=[Xml.Linq.XElement]::new($ns+'row');$row.SetAttributeValue('r',$rowNumber)
                    $sheetData.Add($row)
                }
                $row.Add($cell)
            }
        }
        if($Write){
            foreach($row in @($sheetData.Elements($ns+'row') | Sort-Object {[int]$_.Attribute('r').Value})){
                $cells=@($row.Elements($ns+'c') | Sort-Object {$n=0;foreach($c in (($_.Attribute('r').Value -replace '[0-9]+$','').ToCharArray())){$n=$n*26+([int]$c-64)};$n})
                foreach($cell in $cells){$cell.Remove();$row.Add($cell)}
                $row.Remove();$sheetData.Add($row)
            }
        }
    }
    if(!$Write){return @{cells=$changes.ToArray();conflicts=$unresolved}}
    if($unresolved){throw "Resolve $unresolved worksheet cells before staging"}
    $output=[IO.MemoryStream]::new()
    $zip=[IO.Compression.ZipArchive]::new($output,[IO.Compression.ZipArchiveMode]::Create,$true)
    try{
        foreach($part in ($left.parts.Keys | Sort-Object -CaseSensitive)){
            $stream=$zip.CreateEntry($part).Open()
            try{
                if($left.sheets.ContainsKey($part)){$left.sheets[$part].doc.Save($stream)}
                else{$stream.Write($left.parts[$part])}
            }finally{$stream.Dispose()}
        }
    }finally{$zip.Dispose()}
    try{return ,$output.ToArray()}finally{$output.Dispose()}
}

function Show-BeGitCell([string]$Cell){
    if(!$Cell){return ''}
    $node=[Xml.Linq.XElement]::Parse($Cell)
    $formula=$node.Element($script:GitSheetNamespace+'f')
    if($formula){return '='+$formula.Value}
    return $node.Value
}
