#requires -Version 7.7
# This runs only inside the trusted extension worker. The compiler's parsed
# declarations select statically checked calls. No eval or runtime lookup of
# a method supplied in a message. The project source is never overwritten.
function Get-BeAnnotation($Node,[string]$Name) {
    foreach ($a in $Node.annotations) {
        if ($a.name -ceq $Name -or $a.name -ceq "Editor.$Name") {return $a}
    }
    return $null
}
function Get-BeArgument($Annotation,[string]$Key,[string]$Default='') {
    if (!$Annotation) {return $Default}
    $i=0
    foreach ($arg in $Annotation.args) {
        if ($arg.kind -ceq 'named') { $name=$arg.name } else { $name=[string]$i; $i++ }
        if ($name -cne $Key) {continue}
        $v=$arg.value
        if ($v.kind -ceq 'name_query') {return $v.path[-1]}
        if ($v.kind -ceq 'bool') {return $v.value.ToString().ToLowerInvariant()}
        return [string]$v.text
    }
    return $Default
}
function Get-BeIdentifier([string]$Word) {
    if ($Word -cnotmatch '\A[A-Za-z_][A-Za-z0-9_]{0,95}\z'){throw "Invalid editor identifier: $Word"}
    return $Word
}
function Get-BeQuoted([string]$Word) {
    if ($Word -match '[\x00-\x1f\x7f]'){throw 'Expected a single-line label'}
    return '"'+$Word.Replace('\','\\').Replace('"','\"').Replace('{','\{').Replace('}','\}')+'"'
}
function Get-BeMethodCall($Fn,[string]$Prefix) {
    $n=Get-BeIdentifier $Fn.name
    if ($Fn.params.Count -eq 0){return "$Prefix$n()"}
    if ($Fn.params.Count -eq 1 -and $Fn.params[0].type.kind -ceq 'named') {
        if ($Fn.params[0].type.name -ceq 'Editor'){return "$Prefix$n(beForm)"}
        if ($Fn.params[0].type.name -ceq 'Request'){return "$Prefix$n(beRequest)"}
    }
    throw "Expected zero arguments, Request or Editor for $n"
}
function Get-BeEditorTree([string]$Compiler,[string]$Root,[string]$Entry){
    $start=[Diagnostics.ProcessStartInfo]::new($Compiler)
    $start.WorkingDirectory=$Root;$start.UseShellExecute=$false;$start.CreateNoWindow=$true
    $start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true;$start.KillOnParentExit=$true
    foreach ($p in 'ast',$Entry,'--json'){$start.ArgumentList.Add($p)}
    $parser=[Diagnostics.Process]::Start($start)
    try {
        $out=New-BeExtensionRead $parser.StandardOutput.BaseStream 8388608
        $err=New-BeExtensionRead $parser.StandardError.BaseStream 65536
        if (![Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($out.task,$err.task),(Get-BeExtensionRemaining))) {throw 'Editor AST timed out'}
        if ($out.task.Result -ge $out.bytes.Length -or $err.task.Result -ge $err.bytes.Length){throw 'Editor AST output exceeds its limit'}
        if (!$parser.WaitForExit((Get-BeExtensionRemaining))) {throw 'Editor AST timed out'}
        # The normal checker renders precise source locations for invalid syntax.
        if ($parser.ExitCode -ne 0) {return $null}
        $ast=$utf8.GetString($out.bytes,0,$out.task.Result) | ConvertFrom-Json -AsHashtable -Depth 100 -DateKind String
        if ($ast.format -cne 'wang-ast/1' -or !$ast.ok) {return $null}
        return $ast
    } finally {
        if (!$parser.HasExited) {$parser.Kill($true);[void]$parser.WaitForExit(300)}
        $parser.Dispose()
    }
}
function New-BeEditorBridge([string]$Compiler,[string]$Root,[string]$Entry){
    $file="$Root/$Entry"
    if ((Get-Item -LiteralPath $file).Length -gt 262144){throw 'Editor entry exceeds 256 KiB'}
    $source=[IO.File]::ReadAllText($file,$utf8)
    $tree=Get-BeEditorTree $Compiler $Root $Entry
    if (!$tree) {return ''}
    $alias='beAttributes'
    $prefix='import "EditorAttributes.wang" as beAttributes; '
    $classes=[Collections.Generic.List[object]]::new()
    $functions=[Collections.Generic.List[object]]::new()
    foreach ($item in $tree.items) {
        if ($item.kind -ceq 'fn') {
            if ($item.name -ceq 'main') {return ''}
            if ((Get-BeAnnotation $item Button) -or (Get-BeAnnotation $item Toolbar) -or (Get-BeAnnotation $item Preview)) {$functions.Add($item)}
        }
        if ($item.kind -ceq 'import' -and $item.path.value -ceq 'EditorAttributes.wang'){
            $alias=Get-BeIdentifier $item.alias;$prefix=''
        }
        if ($item.kind -ceq 'class' -and ((Get-BeAnnotation $item Inspector) -or (Get-BeAnnotation $item ProjectSettings))) {$classes.Add($item)}
    }
    if (!$classes.Count -and !$functions.Count){return ''}
    if ($classes.Count -gt 48){throw 'Too many annotated forms'}
    Assert-BeExtensionFile "$Root/Editor/EditorAttributes.wang"
    $code=[Text.StringBuilder]::new()
    [void]$code.AppendLine("fn main(){let beForm=$alias.Begin();let beRequest=beForm.request;")
    $hooks=$false
    for ($g=0;$g -lt $classes.Count;$g++){
        $c=$classes[$g];$type=Get-BeIdentifier $c.name
        $tag=Get-BeAnnotation $c Inspector;$scope='object';$getter='beForm.Property'
        if (!$tag){$tag=Get-BeAnnotation $c ProjectSettings;$scope='setting';$getter='beRequest.Option'}
        $module=Get-BeIdentifier (Get-BeArgument $tag 0 $type)
        $methods=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $buttons=[Collections.Generic.List[object]]::new()
        foreach ($m in $c.methods) {
            $methods.Add($m.name,$m)
            if ((Get-BeAnnotation $m Button) -or (Get-BeAnnotation $m Toolbar)) {$buttons.Add($m)}
        }
        $hasButton=@($buttons | Where-Object {Get-BeAnnotation $_ Button}).Count -gt 0
        $force=$hasButton.ToString().ToLowerInvariant()
        [void]$code.AppendLine("beForm.Declare(typeof($type),$force);")
        $actions=[Collections.Generic.List[string]]::new()
        $conditions=[Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
        $triggers=[Collections.Generic.List[string]]::new()
        $vars=[Text.StringBuilder]::new();$diff=[Text.StringBuilder]::new()
        foreach ($f in @($c.fields)+@($buttons)){
            if (Get-BeAnnotation $f HideInInspector){continue}
            $name=Get-BeIdentifier $f.name
            $display='-';$enabled='-'
            foreach ($cond in 'ShowIf','EnableIf'){
                $attr=Get-BeAnnotation $f $cond
                if (!$attr){continue}
                $ref=Get-BeArgument $attr 0
                $member=Get-BeIdentifier $ref.Split('.')[-1]
                $expect=Get-BeArgument $attr 1 'true'
                $test="$member=$expect"
                if ($methods.ContainsKey($member)){
                    if ($ref.Contains('.') -and $ref -cne "$type.$member"){throw "Predicate belongs to another class: $ref"}
                    $method=$methods[$member]
                    if ($method.params.Count -or !$method.ret -or $method.ret.name -cne 'bool'){throw "Expected $type.$member() -> bool"}
                    [void]$conditions.Add($member);$test="@$test"
                }elseif ($ref.Contains('.')){throw "Unknown predicate $ref"}
                if ($cond -ceq 'ShowIf'){$display=$test}else{$enabled=$test}
            }
            if ($f.kind -ceq 'field'){
                $change=Get-BeAnnotation $f OnValueChanged
                if ($change){
                    $ref=Get-BeArgument $change 0
                    $method=Get-BeIdentifier $ref.Split('.')[-1]
                    if (($ref.Contains('.') -and $ref -cne "$type.$method") -or !$methods.ContainsKey($method)){throw "Unknown change handler $ref"}
                    $call=Get-BeMethodCall $methods[$method] 'model.'
                    $triggers.Add("if(beRequest.Get(`"changed`")==`"$scope.$module.$name`"){$call;}")
                }
                $raw="$getter(`"$module`",nameof($type.$name))"
                $expr=switch -CaseSensitive ($f.type.name){
                    'bool' {"($raw==`"true`")"}
                    'int32' {"ParseI32($raw)"}
                    'int' {"ParseI32($raw)"}
                    'int64' {"ParseI64($raw)"}
                    'float64' {"ParseF64($raw)"}
                    'float32' {"(ParseF64($raw) as float32)"}
                    'string' {$raw}
                    default {throw "Unsupported editor field $type.$name"}
                }
                [void]$vars.AppendLine("model.$name=$expr;let old_$name=model.$name;")
                [void]$diff.AppendLine("if(model.$name!=old_$name){Json.Put(delta,nameof($type.$name),Json.FromString(ToString(model.$name)));dirty=true;}")
                continue
            }
            $btn=Get-BeAnnotation $f Button;$tool=Get-BeAnnotation $f Toolbar
            $key="m${g}_b$($actions.Count)"
            $a=if($btn){$btn}else{$tool}
            $en=Get-BeArgument $a 0 $name;$zh=Get-BeArgument $a 1 $en
            $enQ=Get-BeQuoted $en;$zhQ=Get-BeQuoted $zh
            if($btn){
                [void]$code.AppendLine("if(beRequest.action==`"register`"){Io.Println(`"$scope\tbutton\t$key\t`"+$enQ+`"\t`"+$zhQ);")
                if($display -ne '-' -or $enabled -ne '-'){
                    $show=Get-BeQuoted $display;$allow=Get-BeQuoted $enabled
                    [void]$code.AppendLine("Io.Println(`"$scope\tmeta\t$key\t-\t-\t-\t`"+$show+`"\t`"+$allow+`"\t-\t-`");")
                }
                [void]$code.AppendLine('}')
            }else{
                $zone=Get-BeQuoted (Get-BeArgument $a zone 'play-after')
                $tint=Get-BeQuoted (Get-BeArgument $a tint 'blue')
                [void]$code.AppendLine("if(beRequest.action==`"register`"){Io.Println(`"tool\t$key\t`"+$tint+`"\tCallback\t`"+$enQ+`"\t`"+$zhQ+`"\t`"+$zone);}")
            }
            $ref=Get-BeArgument $a onClick $name
            $method=Get-BeIdentifier $ref.Split('.')[-1]
            if (!$methods.ContainsKey($method) -or ($ref.Contains('.') -and $ref -cne "$type.$method")){throw "Unknown button method $ref"}
            $call=Get-BeMethodCall $methods[$method] 'model.'
            $actions.Add("if(beRequest.target==`"$key`"){$call;}")
        }
        if($conditions.Count -or $triggers.Count){$hooks=$true}
        if(!$actions.Count -and !$conditions.Count -and !$triggers.Count){continue}
        $guard=if($scope -eq 'object'){' && beRequest.Get("id")!=""'}else{''}
        [void]$code.AppendLine("if(beRequest.action==`"command`"$guard && (beRequest.target==`"be_evaluate`" || beRequest.target.StartsWith(`"m${g}_b`"))){")
        [void]$code.AppendLine("let model=Reflect.New(`"$type`") as $type;")
        [void]$code.Append($vars)
        foreach ($statement in $actions){[void]$code.AppendLine($statement)}
        foreach ($statement in $triggers){[void]$code.AppendLine($statement)}
        [void]$code.AppendLine('let delta=Json.Object();var dirty=false;')
        [void]$code.Append($diff)
        [void]$code.AppendLine("if(dirty){Io.Println(`"patch\t$scope\t$module\t`"+Json.Stringify(delta));}")
        foreach ($n in $conditions){
            [void]$code.AppendLine("Io.Println(`"predicate\t$scope\t$module\t$n\t`"+ToString(model.$n()));")
        }
        [void]$code.AppendLine('}')
    }
    if ($hooks){[void]$code.AppendLine('if(beRequest.action=="register"){Io.Println("hooks");}')}
    foreach($f in $functions){
        $name=Get-BeIdentifier $f.name;$call=Get-BeMethodCall $f ''
        [void]$code.AppendLine("if(beForm.Bind(nameof($name))){$call;}")
    }
    [void]$code.AppendLine('}')
    $path="$Root/Editor/.be-$([Guid]::NewGuid().ToString('N')).wang"
    $stream=[IO.File]::Open($path,'CreateNew','Write','None')
    try {
        $payload=$utf8.GetBytes($prefix+$source+"`n"+$code.ToString())
        $stream.Write($payload)
    } catch {
        $stream.Dispose();[IO.File]::Delete($path);throw
    } finally {$stream.Dispose()}
    return $path
}
