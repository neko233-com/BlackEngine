#requires -Version 7.4
# Exact stable-version compatibility for the packaging/source-admission gate.
# No Git discovery, acquisition or module selection: Wang manifest/lock owns that.
$BeVersionBase=[Numerics.BigInteger]::Parse('18446744073709551616')
$BeVersionLimit=($BeVersionBase*$BeVersionBase*$BeVersionBase)-1
function ConvertTo-BeVersionParts([string]$Text) {
    if($Text -cnotmatch '\A(?:0|[1-9][0-9]{0,19})\.(?:0|[1-9][0-9]{0,19})\.(?:0|[1-9][0-9]{0,19})\z'){throw "Invalid stable version: $Text"}
    $parts=@($Text.Split('.')|ForEach-Object {[Numerics.BigInteger]::Parse($_,[Globalization.CultureInfo]::InvariantCulture)})
    if(@($parts|Where-Object {$_ -ge $BeVersionBase}).Count){throw "Stable version component overflows: $Text"}
    return ,$parts
}
function ConvertTo-BeVersionOrdinal([string]$Text) {
    $p=ConvertTo-BeVersionParts $Text
    return ($p[0]*$BeVersionBase*$BeVersionBase+$p[1]*$BeVersionBase+$p[2])
}
function Read-BeVersionRequirement([string]$Text) {
    if(!$Text -or $Text.Length -gt 256){throw 'Invalid stable version requirement extent'}
    if($Text.Contains(',')){
        if($Text -cnotmatch '\A[^ ,]+(?:, ?[^ ,]+)+\z'){throw 'Invalid canonical comma comparison range'}
        $terms=@($Text -split ', ?')
    }else{
        if($Text -cnotmatch '\A[^ ,]+(?: [^ ,]+)*\z'){throw 'Invalid canonical space comparison range'}
        $terms=@($Text.Split(' '))
    }
    if($terms.Count -lt 1 -or $terms.Count -gt 8){throw 'Invalid stable comparison term count'}
    $minimum=[Numerics.BigInteger]::Zero;$maximum=$BeVersionLimit
    $canonical=[Collections.Generic.List[string]]::new()
    foreach($term in $terms){
        if($term -cmatch '\A([0-9.]+)\+\z'){
            if($terms.Count -ne 1){throw 'Terminal minimum + must be the only term'}
            $op='>=';$version=$Matches[1]
        }elseif($term -cmatch '\A(>=|<=|=|>|<|\^|~)?([0-9.]+)\z'){
            $op=if($Matches[1]){$Matches[1]}else{'='};$version=$Matches[2]
        }else{throw "Invalid stable comparison: $term"}
        $value=ConvertTo-BeVersionOrdinal $version
        $canonical.Add($op+$version)
        switch -CaseSensitive ($op) {
            '=' { $minimum=[Numerics.BigInteger]::Max($minimum,$value);$maximum=[Numerics.BigInteger]::Min($maximum,$value) }
            '>=' { $minimum=[Numerics.BigInteger]::Max($minimum,$value) }
            '>' { $minimum=[Numerics.BigInteger]::Max($minimum,($value+1)) }
            '<=' { $maximum=[Numerics.BigInteger]::Min($maximum,$value) }
            '<' { $maximum=[Numerics.BigInteger]::Min($maximum,($value-1)) }
            {$_ -cin @('^','~')} {
                $p=ConvertTo-BeVersionParts $version
                if($op -eq '~' -or ($p[0] -eq 0 -and $p[1] -ne 0)){
                    if($p[1]+1 -ge $BeVersionBase){throw 'Version requirement upper bound overflows'}
                    $upper=$p[0]*$BeVersionBase*$BeVersionBase+($p[1]+1)*$BeVersionBase
                }elseif($p[0] -ne 0){
                    if($p[0]+1 -ge $BeVersionBase){throw 'Version requirement upper bound overflows'}
                    $upper=($p[0]+1)*$BeVersionBase*$BeVersionBase
                }else{
                    if($p[2]+1 -ge $BeVersionBase){throw 'Version requirement upper bound overflows'}
                    $upper=$p[2]+1
                }
                $minimum=[Numerics.BigInteger]::Max($minimum,$value);$maximum=[Numerics.BigInteger]::Min($maximum,($upper-1))
            }
            default {throw 'Unknown stable version operator'}
        }
    }
    if($minimum -gt $maximum){throw 'Empty or conflicting stable version requirement'}
    return [pscustomobject]@{Minimum=$minimum;Maximum=$maximum;WangRequire=($canonical -join ',')}
}
function Test-BeVersionRequirement([string]$Version,[string]$Requirement) {
    $v=ConvertTo-BeVersionOrdinal $Version;$r=Read-BeVersionRequirement $Requirement
    return $v -ge $r.Minimum -and $v -le $r.Maximum
}
function Merge-BeVersionRequirements([string[]]$Requirements) {
    if($Requirements.Count -lt 1 -or $Requirements.Count -gt 4096){throw 'Invalid selected module requirement count'}
    $min=[Numerics.BigInteger]::Zero;$max=$BeVersionLimit
    foreach($text in $Requirements){$r=Read-BeVersionRequirement $text;$min=[Numerics.BigInteger]::Max($min,$r.Minimum);$max=[Numerics.BigInteger]::Min($max,$r.Maximum)}
    if($min -gt $max){throw 'Selected engine module version requirements conflict'}
    return [pscustomobject]@{Minimum=$min;Maximum=$max}
}
function Read-BeEngineRequirement([string]$Declaration) {
    # Exact sidecar structure; unknown keys/tables, duplicate fields and BOM
    # are refused, never silently accepted as unimplemented module selectors.
    if($Declaration -cnotmatch '\Aschema = "blackengine-module/1"\n\n\[blackengine\]\nrequire = "([^"\r\n]+)"\n\z'){throw 'Invalid BlackEngine module declaration'}
    $requirement=$Matches[1]
    $null=Read-BeVersionRequirement $requirement
    return $requirement
}
