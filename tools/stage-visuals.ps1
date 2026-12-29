#requires -Version 7.7
# Project a private stage only. Editor and development sessions share the
# full drawing API. A release retains the gameplay line buffer and indicators.
param([Parameter(Mandatory)][string]$Stage,[switch]$Development,[string]$Compiler,[string]$InventorySource,[hashtable]$SceneHooks)
$ErrorActionPreference='Stop'
$engine=Split-Path $PSScriptRoot
. "$PSScriptRoot/wang.ps1"
$base=[IO.Path]::GetFullPath("$Stage/src/project")
if(!(Test-Path -LiteralPath $base -PathType Container)){throw 'Missing private gameplay stage'}
$builtin=[ordered]@{
    'BuildVariant.wang'='core/BuildVariant.wang'
    'GameObject.wang'='core/GameObject.wang'
    'Component.wang'='core/Component.wang'
    'core/Debug.wang'='core/Debug.wang'
    'game/SkillIndicator.wang'='game/SkillIndicator.wang'
    'ui/ProgressBar.wang'='ui/ProgressBar.wang'
    'ui/DateTimePicker.wang'='ui/DateTimePicker.wang'
}
$importPattern='(?m)(?:^|(?<=;))\s*import\s+"([^"]+\.wang)"\s+as\s+\w+\s*;'
# Separate automatically supplied files from project-owned files before
# auditing a WBC. Never implicitly approve an excluded project module.
if($InventorySource){
    $dest=@{}
    foreach($name in $builtin.Keys){
        if(![IO.File]::Exists("$base/$name") -or [IO.File]::Exists("$InventorySource/src/$name")){continue}
        $dest[$name]=[IO.Path]::GetFullPath("$Stage/src/builtin/$name")
    }
    if(!$dest.Count){return}
    foreach($file in @(Get-ChildItem -LiteralPath $base -File -Filter '*.wang' -Recurse)){
        $name=[IO.Path]::GetRelativePath($base,$file.FullName).Replace('\','/')
        $to=$file.FullName
        if($dest.ContainsKey($name)){$to=$dest[$name]}
        $text=[IO.File]::ReadAllText($file.FullName)
        $rebound=[regex]::Replace($text,$importPattern,{
            param($m)
            $path=$m.Groups[1].Value
            $target=[IO.Path]::GetFullPath($path,$file.DirectoryName)
            $rel=[IO.Path]::GetRelativePath($base,$target).Replace('\','/')
            if($dest.ContainsKey($rel)){$target=$dest[$rel]}
            elseif($to -ceq $file.FullName){return $m.Value}
            $new=[IO.Path]::GetRelativePath([IO.Path]::GetDirectoryName($to),$target).Replace('\','/')
            return $m.Value.Replace('"'+$path+'"','"'+$new+'"')
        })
        if($to -cne $file.FullName){
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
            [IO.File]::Move($file.FullName,$to)
        }
        if($rebound -cne $text){[IO.File]::WriteAllText($to,$rebound)}
    }
    return
}
function Stage-Module([string]$Name) {
    $file="$base/$Name"
    if(![IO.File]::Exists($file)){
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
        [IO.File]::Copy("$engine/src/$($builtin[$Name])",$file)
    }
    if($Name -ceq 'GameObject.wang'){Stage-Module 'Component.wang'}
    if($Name -ceq 'game/SkillIndicator.wang'){Stage-Module 'core/Debug.wang'}
}
# Only discard whole expression statements whose callee is a known drawing
# function on a direct engine import. AST byte spans preserve comments, UTF-8,
# nested argument expressions and unrelated calls with the same spelling.
function Clear-DrawStatements($Node,$Aliases,[byte[]]$Data) {
    if($Node -is [System.Collections.IDictionary]){
        if($Node['kind'] -ceq 'expr' -and $Node['expr']['kind'] -ceq 'call'){
            $callee=$Node['expr']['callee']
            if($callee['kind'] -ceq 'field' -and $callee['base']['literal'] -ceq 'ident' -and
                $callee['base']['name'] -cin $Aliases -and
                $callee['name'] -cin $drawFunctions){
                $span=$Node['span']
                for($j=$span.start;$j -lt $span.end;$j++){if($Data[$j] -notin 10,13){$Data[$j]=32}}
                return
            }
        }
        foreach($child in $Node.Values){if($child -is [array] -or $child -is [System.Collections.IDictionary]){Clear-DrawStatements $child $Aliases $Data}}
    }elseif($Node -is [array]){foreach($child in $Node){Clear-DrawStatements $child $Aliases $Data}}
}
# Reserve only the two public gameplay entry callbacks bound to the
# built-in Context type. The AST gives UTF-8 byte offsets, not characters.
# A Scene worker records the optional exports. Every Player (including
# development) and the Play worker remove the complete declarations.
function Project-SceneHooks($File,[string]$Text){
    if(!$Text.Contains('OnDrawGizmos') -or $File.Name -cnotin 'gameplay.wang','GamePlay.wang' -or
       $File.DirectoryName -cne $base){return}
    $wang=Get-Wang -WangExe $Compiler
    $ast=Invoke-BeProcess $wang @('ast',$File.FullName,'--json') 90 -SlotWaitSeconds 30 | ConvertFrom-Json -Depth 256 -AsHashtable -DateKind String
    if(!$ast.ok -or $ast.format -cne 'wang-ast/1'){throw 'Cannot project Scene callbacks'}
    $imports=@($ast.items | Where-Object {$_['kind'] -ceq 'import' -and $_['path']['kind'] -ceq 'file' -and $_['path']['value'] -ceq 'core/Debug.wang'} | ForEach-Object alias)
    $bytes=[IO.File]::ReadAllBytes($File.FullName)
    $changed=$false
    foreach($fn in $ast.items){
        if($fn.kind -cne 'fn' -or $fn.name -cnotin 'OnDrawGizmos','OnDrawGizmosSelected' -or !$fn.is_pub -or
           $fn.params.Count -ne 1 -or $fn.params[0].type.name -cne 'Context' -or $fn.params[0].type.module -cnotin $imports){continue}
        if($null -ne $SceneHooks){$SceneHooks[$fn.name]=$true;continue}
        $prefix=[Text.Encoding]::UTF8.GetString($bytes,0,$fn.span.start)
        $pub=[regex]::Match($prefix,'\bpub(?:\s|//[^\r\n]*(?:\r?\n)|/\*(?:[^*]|\*(?!/))*\*/)+\z')
        if(!$pub.Success -or $fn.body.kind -cne 'block'){throw "Unsupported Scene callback declaration: $($fn.name)"}
        $start=$fn.span.start-[Text.Encoding]::UTF8.GetByteCount($pub.Value)
        foreach($annotation in $fn.annotations){
            $start=[Math]::Min([int]$start,[int]$annotation.span.start)
        }
        for($j=$start;$j -lt $fn.body.span.end;$j++){if($bytes[$j] -notin 10,13){$bytes[$j]=32}}
        $changed=$true
    }
    if($changed){[IO.File]::WriteAllBytes($File.FullName,$bytes)}
}
$debugFiles=[Collections.Generic.List[string]]::new()
foreach($file in Get-ChildItem -LiteralPath $base -File -Recurse -Filter '*.wang'){
    $text=[IO.File]::ReadAllText($file.FullName)
    $debugImport=$false
    foreach($m in [regex]::Matches($text,$importPattern)){
        $target=[IO.Path]::GetFullPath($m.Groups[1].Value,$file.DirectoryName)
        $rel=[IO.Path]::GetRelativePath($base,$target).Replace('\','/')
        if($rel -ceq 'core/Gizmos.wang' -and ![IO.File]::Exists($target)){
            $text=$text.Replace('"'+$m.Groups[1].Value+'"','"'+$m.Groups[1].Value.Replace('Gizmos.wang','Debug.wang')+'"')
            [IO.File]::WriteAllText($file.FullName,$text)
            $rel='core/Debug.wang'
        }
        if($rel -cin $builtin.Keys){Stage-Module $rel}
        if($rel -ceq 'core/Debug.wang'){$debugImport=$true}
    }
    if($debugImport){Project-SceneHooks $file $text}
    if(!$Development -and $debugImport){$debugFiles.Add($file.FullName)}
}
# The 1.0.7 embedded VM dispatches imported methods by simple owner name.
# The stock spatial preset and GameObject both declare World. Give the
# template's private rendering state a distinct owner in the staging copy.
$render="$base/WorldRender.wang"
if([IO.File]::Exists("$base/GameObject.wang") -and [IO.File]::Exists($render)){
    $renderSource=[IO.File]::ReadAllText($render)
    if($renderSource.Contains('pub class World {') -and $renderSource.Contains('settings: quality.QualitySettings;') -and
       $renderSource.Contains('pub fn Open() -> World {')){
        $renderSource=$renderSource.Replace('pub class World {','pub class BeSpatialWorld {').Replace(
            'pub fn Open() -> World {','pub fn Open() -> BeSpatialWorld {').Replace('new World {','new BeSpatialWorld {')
        [IO.File]::WriteAllText($render,$renderSource)
        foreach($file in Get-ChildItem -LiteralPath $base -File -Filter '*.wang'){
            $text=[IO.File]::ReadAllText($file.FullName)
            if($text -cmatch '(?m)^\s*import\s+"WorldRender\.wang"\s+as\s+(\w+)\s*;'){
                $alias=$Matches[1]
                $text=$text -creplace ("\b"+$alias+'\.World\b'),"$alias.BeSpatialWorld"
                [IO.File]::WriteAllText($file.FullName,$text)
            }
        }
    }
}
$debug="$base/core/Debug.wang"
if($Development -or ![IO.File]::Exists($debug)){return}
$source=[IO.File]::ReadAllText($debug)
if(!$source.Contains('pub class Batch {') -or !$source.Contains('pub fn DrawLine(')){return}
if($source.Replace("`r","") -cne [IO.File]::ReadAllText("$engine/src/core/Debug.wang").Replace("`r","")){
    throw 'Project core/Debug.wang differs from the engine API. Use the built-in Debug module for release stripping.'
}
$drawFunctions=[regex]::Matches($source,'(?m)^pub fn (Draw\w+|Log\w*|Check|Group|SetVisible|ClearGroup)\(') | ForEach-Object { $_.Groups[1].Value }
$wang=Get-Wang -WangExe $Compiler
foreach($file in $debugFiles){
    $ast=Invoke-BeProcess $wang @('ast',$file,'--json') 90 -SlotWaitSeconds 30 | ConvertFrom-Json -Depth 256 -AsHashtable -DateKind String
    if(!$ast.ok -or $ast.format -cne 'wang-ast/1'){throw 'Cannot project player drawing calls'}
    $aliases=@(foreach($item in $ast.items){
        if($item.kind -cne 'import' -or $item.path.kind -cne 'file'){continue}
        $target=[IO.Path]::GetFullPath($item.path.value,[IO.Path]::GetDirectoryName($file))
        if($target -ceq [IO.Path]::GetFullPath($debug)){$item.alias}
    })
    if($aliases.Count){
        $bytes=[IO.File]::ReadAllBytes($file)
        Clear-DrawStatements $ast.items $aliases $bytes
        [IO.File]::WriteAllBytes($file,$bytes)
    }
}
# No debug helper bodies or wire shapes in the release graph. Keep the same
# Batch type so SkillIndicator.Draw and session initializers remain valid.
$release=$source.Substring(0,$source.IndexOf('pub fn Enabled('))
$release=$release -creplace '(?s)// BEGIN development helpers.*?// END development helpers',''
$release=$release.Replace('if(self.count>=4096','if(!skill || self.count>=4096')
$release+="`npub fn Enabled()->bool{return false;}`npub fn Visible(b:Batch,i:int32)->bool{return b.VisibleAt(i);}`n"
[IO.File]::WriteAllText($debug,$release)
