#requires -Version 7.5
# Regression for the native incremental build cache: miss -> hit -> safe
# invalidation on source/flag/cache corruption, force, no-cache and prune.
param([switch]$WbcOnly,[switch]$WbcSample,[switch]$WbcInputs,[switch]$EditorInputs,[switch]$EditorMetadata,[switch]$PackageInputs,[switch]$NativeIntegrity,[switch]$DemoInputs,[switch]$OwnershipInputs)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
function Assert-True([bool]$Ok, [string]$Message) { if (!$Ok) { throw $Message } }
function Test-BeWbcPrune {
    $run = New-BeRunCache
    $cache = Join-Path $run.FullName 'wbc1'
    $links = !$IsWindows
    $active = $null
    try {
        $active = Enter-BeWbcCacheSlot $cache ('d'*64)
        foreach ($id in 'a','b','c','d','e','f','0','1','2') {
            $key = $id*64
            $slot = [IO.Directory]::CreateDirectory((Join-Path $cache $key))
            $record = @{owner='be.wbc-cache/1'; slot=$key; key=$key; image=$key; pack=$key}
            if ($id -eq 'f') { $record.Remove('owner') }
            if ($id -eq '0') { $record.slot='b'*64 }
            [IO.File]::WriteAllText("$slot/key.json", ($record | ConvertTo-Json -Compress))
            [IO.File]::WriteAllText("$slot/gameplay.wanglib", 'image')
            [IO.File]::WriteAllText("$slot/gameplay.pack.json", 'pack')
            if ($id -eq 'e') { [IO.File]::WriteAllText("$slot/user.txt", 'preserve') }
            [IO.Directory]::SetLastWriteTimeUtc($slot.FullName,[DateTime]::UtcNow.AddHours(-2))
        }
        if ($links) {
            [IO.Directory]::Move("$cache/$('1'*64)", "$($run.FullName)/target")
            [void][IO.Directory]::CreateSymbolicLink("$cache/$('1'*64)", "$($run.FullName)/target")
            [IO.File]::Move("$cache/$('2'*64)/key.json", "$($run.FullName)/marker")
            [void][IO.File]::CreateSymbolicLink("$cache/$('2'*64)/key.json", "$($run.FullName)/marker")
        }
        [IO.Directory]::SetLastWriteTimeUtc("$cache/$('b'*64)",[DateTime]::UtcNow)
        Invoke-BeWbcCachePrune $cache ('a'*64) -MaxEntries 2
        foreach ($id in 'a','b','d','e','f','0') {
            Assert-True ([IO.File]::Exists("$cache/$($id*64)/gameplay.wanglib")) "lost protected WBC slot $id"
        }
        Assert-True (![IO.Directory]::Exists("$cache/$('c'*64)")) 'expected oldest inactive slot to be evicted'
        $active.Dispose()
        $active = $null
        $exact = (Get-ChildItem -LiteralPath "$cache/$('b'*64)" | Measure-Object Length -Sum).Sum
        Invoke-BeWbcCachePrune $cache ('b'*64) -MaxBytes $exact
        Assert-True ([IO.File]::Exists("$cache/$('b'*64)/key.json")) 'keep current WBC slot within byte budget'
        foreach ($id in 'a','d') {
            Assert-True (![IO.Directory]::Exists("$cache/$($id*64)")) "byte cap did not evict $id after release"
        }
        if ($links) {
            Assert-True ([IO.File]::Exists("$($run.FullName)/target/gameplay.wanglib")) 'linked WBC directory was followed'
            Assert-True ([IO.File]::Exists("$cache/$('2'*64)/gameplay.wanglib")) 'linked WBC payload triggered partial cleanup'
        }
    } finally {
        if ($active) { $active.Dispose() }
        if ($links) {
            $file = [IO.FileInfo]::new("$cache/$('2'*64)/key.json")
            $dir = [IO.DirectoryInfo]::new("$cache/$('1'*64)")
            if ($file.LinkTarget) { $file.Delete() }
            if ($dir.LinkTarget) { $dir.Delete() }
        }
        Close-BeRunCache $run
    }
    Assert-True (![IO.Directory]::Exists($run.FullName)) 'WBC test lease cleanup incomplete'
    return [ordered]@{ok=$true; countLimit=$true; byteLimit=$true; lock=$true; ownership=$true; links=$links; cleaned=$true}
}
function Measure-BeWbcSample {
    $wang=Get-Wang
    $digest=Get-BeSha256File $wang
    $run=New-BeRunCache
    try {
        $build=@{Action='Build';Source="$root/examples/ModuleGarden";Platform='macos';StripLevel='high';CacheLease=$run;WangExe=$wang}
        $rows=[Collections.Generic.List[object]]::new()
        # Prime the native tool and WBC once, then discard one hot build for host warmup.
        foreach ($index in 0..6) {
            $target=Join-Path $run.FullName "out-$index"
            $hit=$false
            $timings=$null
            $timer=[Diagnostics.Stopwatch]::StartNew()
            $json=& "$root/tools/build-wanglib.ps1" @build -Out $target -CacheStatus ([ref]$hit) -BuildTimings ([ref]$timings)
            $timings.total=$timer.Elapsed.TotalMilliseconds
            Assert-True ($hit -eq ($index -gt 0)) "unexpected WBC cache status in sample $index"
            $receipt=$json|ConvertFrom-Json -DateKind String
            Assert-True ($receipt.wbcComplete -and $receipt.plan.level -ceq 'high') 'incomplete sample'
            Assert-True (($timings.compile -gt 0) -eq (!$hit)) 'unexpected compiler invocation'
            $hashes=foreach ($name in 'modules.json','gameplay.pack.json','gameplay.wanglib') {
                Get-BeSha256File (Join-Path $target $name)
            }
            if ($index -eq 0) { $expected=$hashes -join ','; $cold=$timings }
            else { Assert-True (($hashes -join ',') -ceq $expected) 'WBC outputs differ between identical builds' }
            if ($index -ge 2) { $rows.Add($timings) }
        }
        $median=[ordered]@{}
        foreach ($name in @($cold.Keys)) {
            $values=@($rows | ForEach-Object { $_[$name] } | Sort-Object)
            $median[$name]=[Math]::Round($values[2],2)
            $cold[$name]=[Math]::Round($cold[$name],2)
        }
        Assert-True ((Get-BeSha256File $wang) -ceq $digest) 'compiler changed during sample'
        $result=[ordered]@{ok=$true;host=[Runtime.InteropServices.RuntimeInformation]::RuntimeIdentifier
            compiler=$digest;platform=$build.Platform;level=$build.StripLevel;image=$receipt.sha256
            coldMs=$cold;samples=$rows.Count;medianHitMs=$median;hitMs=@($rows|ForEach-Object{[Math]::Round($_.total,2)})}
    } finally { Close-BeRunCache $run }
    Assert-True (![IO.Directory]::Exists($run.FullName)) 'WBC sample cleanup incomplete'
    return $result
}
function Test-BeWbcInputs {
    $run=New-BeRunCache
    try {
        $fixture="$root/examples/ModuleGarden"
        $project=Join-Path $run.FullName 'garden'
        [void][IO.Directory]::CreateDirectory($project)
        foreach ($name in 'src','game.modules.json','blackengine.project.json','player.settings.json','game.settings.json') {
            Copy-Item -LiteralPath "$fixture/$name" -Destination $project -Recurse
        }
        $wrapper="$root/tools/build-wanglib.ps1"
        $build=@{Action='Build';Source=$project;Platform='macos';StripLevel='high';CacheLease=$run;WangExe=(Get-Wang)}
        $out=Join-Path $run.FullName 'base'
        $next=Join-Path $run.FullName 'next'
        $hit=$false
        $first=& $wrapper @build -Out $out -CacheStatus ([ref]$hit)
        Assert-True (!$hit) 'new slot should compile'
        [IO.File]::AppendAllText("$project/src/Gallery.wang","`n// unreachable edit`n")
        $again=& $wrapper @build -Out $out -CacheStatus ([ref]$hit)
        Assert-True ($hit -and $again -ceq $first) 'excluded source changed the WBC'
        $old=$first|ConvertFrom-Json -DateKind String
        # The wrapper embeds build in the fresh receipt, independent of bytecode reuse.
        $identity=Get-Content -LiteralPath "$project/player.settings.json" -Raw | ConvertFrom-Json
        $identity.build++
        [IO.File]::WriteAllText("$project/player.settings.json",($identity|ConvertTo-Json -Compress))
        $fresh=& $wrapper @build -Out "$next-build" -CacheStatus ([ref]$hit) | ConvertFrom-Json -DateKind String
        Assert-True ($hit -and $fresh.sha256 -ceq $old.sha256 -and $fresh.build -eq $identity.build -and
            $fresh.inventorySha256 -cne $old.inventorySha256) 'cache hit reused a stale inventory'
        $combat="$project/src/Combat.wang"
        $body=[IO.File]::ReadAllText($combat)
        Assert-True ($body.Contains('return 20;')) 'expected ModuleGarden Combat fixture'
        [IO.File]::WriteAllText($combat,$body.Replace('return 20;','return 37;'))
        try {
            $null=& $wrapper @build -Out $out -CacheStatus ([ref]$hit)
            throw 'overwrote an existing WBC'
        } catch {
            if ($_.Exception.Message -notlike '*existing build is unchanged*') { throw }
        }
        Assert-True (!$hit -and (Get-BeSha256File "$out/gameplay.wanglib") -ceq $old.sha256) 'reachable edit did not rebuild safely'
        $changed=& $wrapper @build -Out $next -CacheStatus ([ref]$hit) | ConvertFrom-Json -DateKind String
        Assert-True ($hit -and $changed.sha256 -cne $old.sha256) 'rebuilt image not cached'
        $slots=@(Get-ChildItem -LiteralPath "$($run.FullName)/wbc1" -Directory)
        Assert-True ($slots.Count -eq 1) 'expected one private WBC slot'
        [IO.File]::WriteAllBytes("$($slots[0].FullName)/gameplay.wanglib",[byte[]](1,2,3))
        $fixed=& $wrapper @build -Out $next -CacheStatus ([ref]$hit) | ConvertFrom-Json -DateKind String
        Assert-True (!$hit -and $fixed.sha256 -ceq $changed.sha256) 'bad WBC image was reused'
        # Same selection, same source files, newly undeclared import.
        $policy=Get-Content -LiteralPath "$project/game.modules.json" -Raw | ConvertFrom-Json -AsHashtable
        $policy.modules[0].references=@()
        $policy.preserve=@('Combat')
        [IO.File]::WriteAllText("$project/game.modules.json",($policy|ConvertTo-Json -Depth 10))
        try {
            $null=& $wrapper @build -Out "$next-invalid"
            throw 'accepted an undeclared import'
        } catch {
            if ($_.Exception.Message -notlike '*undeclared import*') { throw }
        }
        Assert-True (![IO.Path]::Exists("$next-invalid")) 'published an invalid stage'
    } finally { Close-BeRunCache $run }
    Assert-True (![IO.Directory]::Exists($run.FullName)) 'WBC input lease cleanup incomplete'
    return [ordered]@{ok=$true;excludedHit=$true;receiptRefreshed=$true;reachableMiss=$true;
        outputPreserved=$true;corruptionRebuilt=$true;undeclaredRejected=$true;cleaned=$true}
}
if ($OwnershipInputs) {
    $run=New-BeRunCache
    try {
        $folder=$run.FullName
        [IO.File]::WriteAllText("$folder/wang.toml","[package]`nname = `"owned-guard`"`nversion = `"0.1.0`"`nentry = `"main.wang`"`n")
        [IO.File]::WriteAllText("$folder/main.wang",'@Version("1") class Box{n:int32;} fn Set(a:Box){a.n=2;} fn main(){const b=new Box{n:1};Set(b);AssertEq(b.n,2);}')
        $options=@{Wang=(Get-Wang);Root=$folder;Entry='main.wang';OutDir="$folder/bin"
            ExtraArgs=@('--backend','native','--no-plugins');TimeoutSeconds=90;SlotWaitSeconds=30}
        Push-Location $folder
        try {
            $unchecked=Invoke-BeBuildBin @options
            Assert-True (!$unchecked.Cached -and !!$unchecked.Key) 'fixture did not prime an unchecked entry'
            $rejected=$false
            try {Invoke-BeBuildBin @options -RequireOwnership | Out-Null}
            catch {if($_.Exception.Message -like '*E_BORROW_WRITE*'){$rejected=$true}else{throw}}
            Assert-True $rejected 'unchecked build served to an ownership request'
            [IO.File]::WriteAllText("$folder/main.wang",'@Version("1") class Box{n:int32;fn Set(){self.n=2;}} fn main(){const b=new Box{n:1};b.Set();AssertEq(b.n,2);}')
            $clean=Invoke-BeBuildBin @options -RequireOwnership
            $cached=Invoke-BeBuildBin @options -RequireOwnership
            Assert-True (!$clean.Cached -and $cached.Cached -and $cached.Key -ceq $clean.Key) 'strict build did not recover and cache'
            Invoke-BeProcess $cached.Exe.FullName @() 12 -SlotWaitSeconds 30
            [ordered]@{ok=$true; rejectedUnchecked=$rejected; strictCache=$cached.Cached}|ConvertTo-Json -Compress
        } finally {Pop-Location}
    } finally {Close-BeRunCache $run}
    return
}
if ($DemoInputs) {
    # Test an actual locked dependency outside the consumer root, and a
    # second-party source inside the root. The entry point never opens a window.
    $run=New-BeRunCache
    try {
        $sample="$($run.FullName)/demo"
        [void][IO.Directory]::CreateDirectory($sample)
        foreach ($name in 'wang.toml','wang.lock'){
            [IO.File]::Copy("$root/packages/BlackEngine-Dungeon2D/demo/$name","$sample/$name")
        }
        [IO.File]::WriteAllText("$sample/main.wang",'import gui; import "Tone.wang" as tone; @Version("1") fn main(){const t=gui.blank();Assert(t.width==0);Io.Println(tone.Name());}')
        [IO.File]::WriteAllText("$sample/Tone.wang",'@Version("1") pub fn Name()->string{return "cyan";}')
        $options=@{Wang=(Get-Wang);Root=$sample;Entry="$sample/main.wang";OutDir="$($run.FullName)/out"
            CacheRoot="$($run.FullName)/cache";ExtraArgs=@('--backend','native','--no-plugins')
            TimeoutSeconds=90;SlotWaitSeconds=30;LockedGui=$true}
        Push-Location $sample
        try {
            $a=Invoke-BeBuildBin @options
            $b=Invoke-BeBuildBin @options
            Assert-True (!$a.Cached -and $b.Cached -and !$b.CacheBypass -and $b.Key -ceq $a.Key) 'no GUI cache hit'
            Assert-True ((Invoke-BeProcess $b.Exe.FullName @() 10 -SlotWaitSeconds 30) -ceq 'cyan') 'wrong cached source'
            $index=Get-ChildItem -Path $options.CacheRoot -Filter '*.idx' -File -Recurse|Select-Object -First 1
            $text=[IO.File]::ReadAllText($index.FullName)
            Assert-True ($text.Contains('@gui/src/gui.wang') -and $text.Contains('Tone.wang') -and !$text.Contains('../')) 'GUI index omitted a source'
            [IO.File]::WriteAllText("$sample/Tone.wang",'@Version("1") pub fn Name()->string{return "coral";}')
            $c=Invoke-BeBuildBin @options
            Assert-True (!$c.Cached -and $c.Key -cne $a.Key) 'GUI cache ignored the local edit'
            Assert-True ((Invoke-BeProcess $c.Exe.FullName @() 10 -SlotWaitSeconds 30) -ceq 'coral') 'stale cached source'
            $bad=[IO.File]::ReadAllText("$sample/wang.lock") -creplace '[0-9a-f]{40}',('a'*40)
            [IO.File]::WriteAllText("$sample/wang.lock",$bad)
            $rejected=$false
            try {Invoke-BeBuildBin @options|Out-Null} catch { $rejected=$_.Exception.Message -like '*wang-gui checkout differs from wang.lock*' }
            Assert-True $rejected 'mismatched GUI checkout reached the compiler'
            [ordered]@{ok=$true; coldMs=$a.ElapsedMs; hitMs=$b.ElapsedMs; hitCompileMs=$b.CompileMs
                editedMs=$c.ElapsedMs; rejectedLock=$rejected}|ConvertTo-Json -Compress
        } finally {Pop-Location}
    } finally {Close-BeRunCache $run}
    return
}
if ($NativeIntegrity) {
    $run=New-BeRunCache
    try {
        $base=$run.FullName
        $cache=Get-BeBuildCacheRoot $base
        $entry=Join-Path $base 'Demo.wang'
        [IO.File]::WriteAllText($entry,'fn main(){}')
        $compiler=Get-Wang
        $common=Get-BeBuildKeyParts $compiler $entry $base -NativeInputs
        $info=Get-BeIncrementalBuildInfo $compiler $entry $base -Common $common
        Assert-True ($null -ne $info) 'missing single-file compile inputs'
        Save-BeBuildIndex $cache $info
        $lookup=@{CacheRoot=$cache;BaseKey=$common.BaseKey;CommonParts=$common.Parts;Root=$base}
        Assert-True ((Get-BeIndexedBuildKey @lookup) -ceq $info.Key) 'single-file index did not resolve'
        [IO.File]::Delete($entry)
        Assert-True ($null -eq (Get-BeIndexedBuildKey @lookup)) 'missing source hit'
        $slot=[IO.Directory]::CreateDirectory("$cache/entries/$($info.Key)").FullName
        $payload=Join-Path $slot 'fixture'
        [IO.File]::WriteAllText($payload,'fixture')
        $digest=Get-BeSha256File $payload
        $record=Join-Path $slot 'manifest.tsv'
        $header="be-build-cache-v2`nexe=fixture`nsha256=$digest`nbytes=7`nkey="
        [IO.File]::WriteAllText($record,$header+$info.Key)
        Assert-True ($null -ne (Test-BeCachedBuild $cache $info.Key)) 'valid payload missed'
        [IO.File]::WriteAllText($payload,'changed')
        Assert-True ($null -eq (Test-BeCachedBuild $cache $info.Key)) 'same-size corruption hit'
        [IO.File]::WriteAllText($payload,'fixture')
        [IO.File]::WriteAllText($record,$header+('9'*64))
        Assert-True ($null -eq (Test-BeCachedBuild $cache $info.Key)) 'wrong manifest key hit'
        [pscustomobject]@{ok=$true;missing=$true;corrupt=$true;wrongSlot=$true} | ConvertTo-Json -Compress
    } finally { Close-BeRunCache $run }
    return
}
if ($PackageInputs) {
    # A nested project, two distinct src/Arguments.wang files and a transitive
    # path dependency. Neither manifest's default executable is the entry.
    $run=New-BeRunCache
    try {
        $base=Join-Path $run.FullName '工程 Cache'
        foreach ($path in 'src','game/src','game/examples','left/src','right/src','shared/src') {
            [void][IO.Directory]::CreateDirectory((Join-Path $base $path))
        }
        function Write-BeFixturePackage([string]$Folder,[string]$Name,[string]$Entry,[string]$Deps) {
            $config="[package]`nname = `"$Name`"`nversion = `"1.0.0`"`nentry = `"$Entry`"`n[dependencies]`n$Deps`n"
            [IO.File]::WriteAllText("$Folder/wang.toml",$config)
        }
        Write-BeFixturePackage $base 'workspace' 'src/main.wang' ''
        Write-BeFixturePackage "$base/game" 'game' 'src/main.wang' "left = { path = `"../left`" }`nright = { path = `"../right`" }"
        Write-BeFixturePackage "$base/left" 'left' 'src/Arguments.wang' 'shared = { path = "../shared" }'
        Write-BeFixturePackage "$base/right" 'right' 'src/Arguments.wang' ''
        Write-BeFixturePackage "$base/shared" 'shared' 'src/Common.wang' ''
        [IO.File]::WriteAllText("$base/src/main.wang",'fn main(){Io.Println("unused root");}')
        [IO.File]::WriteAllText("$base/game/src/main.wang",'fn main(){Io.Println("unused project");}')
        [IO.File]::WriteAllText("$base/game/examples/Launch.wang",'import left; import right; fn main(){Io.Println(left.Label()+right.Label());}')
        [IO.File]::WriteAllText("$base/left/src/Arguments.wang",'import shared; pub fn Label()->string{return "left-"+shared.Tag();}')
        [IO.File]::WriteAllText("$base/right/src/Arguments.wang",'pub fn Label()->string{return "right";}')
        [IO.File]::WriteAllText("$base/shared/src/Common.wang",'pub fn Tag()->string{return "one-";}')
        $opts=@{Wang=Get-Wang; Root=$base; Entry="$base/game/examples/Launch.wang"
            OutDir="$($run.FullName)/out"; CacheRoot="$($run.FullName)/cache"
            ExtraArgs=@('--backend','native','--no-plugins'); SlotWaitSeconds=30; TimeoutSeconds=90}
        function Assert-BePackageBuild([string]$Stage,[bool]$Hit,[string]$Expected) {
            $app=Invoke-BeBuildBin @opts
            $observed=Invoke-BeProcess $app.Exe.FullName @() 15 -SlotWaitSeconds 30
            Assert-True ($app.Key -and $app.Cached -eq $Hit -and $observed -ceq $Expected) "package cache $Stage hit=$($app.Cached), output=$observed, expected hit=$Hit, output=$Expected"
            return $app
        }
        $cold=Assert-BePackageBuild 'cold' $false 'left-one-right'
        $warm=Assert-BePackageBuild 'warm' $true 'left-one-right'
        $common=Get-BeBuildKeyParts $opts.Wang $opts.Entry $base -ExtraArgs $opts.ExtraArgs -NativeInputs
        $cache=Get-BeBuildCacheRoot $base $opts.CacheRoot $env:BE_BUILD_CACHE_SCOPE
        $lookup=@{CacheRoot=$cache;BaseKey=$common.BaseKey;CommonParts=$common.Parts;Root=$base}
        Assert-True ((Get-BeIndexedBuildKey @lookup) -ceq $warm.Key) 'fresh index did not resolve'
        [IO.File]::WriteAllText("$base/shared/wang.lock","# placeholder for index validation only")
        Assert-True ($null -eq (Get-BeIndexedBuildKey @lookup)) 'added transitive lock reused stale index'
        [IO.File]::Delete("$base/shared/wang.lock")
        Assert-True ((Get-BeIndexedBuildKey @lookup) -ceq $warm.Key) 'restored inputs did not match'
        foreach ($path in @('../outside.wang','src/../game/src/main.wang','/absolute.wang','src/main.txt')) {
            Assert-True ($null -eq (Get-BeNativeInputHash $base $path)) "unexpected cache input: $path"
        }
        if (!$IsWindows) {
            $link="$base/alias"
            try {
                [void][IO.Directory]::CreateSymbolicLink($link,"$base/shared")
                Assert-True ($null -eq (Get-BeNativeInputHash $base 'alias/src/Common.wang')) 'linked source directory accepted'
            } finally {
                $folder=[IO.DirectoryInfo]::new($link)
                if ($folder.LinkTarget) { $folder.Delete() }
            }
        }
        [IO.File]::WriteAllText("$base/shared/src/Common.wang",'pub fn Tag()->string{return "two-";}')
        $null=Assert-BePackageBuild 'transitive' $false 'left-two-right'
        [IO.File]::WriteAllText("$base/right/src/Arguments.wang",'pub fn Label()->string{return "east";}')
        $null=Assert-BePackageBuild 'same name right' $false 'left-two-east'
        [IO.File]::WriteAllText("$base/left/src/Arguments.wang",'import shared; pub fn Label()->string{return "west-"+shared.Tag();}')
        $null=Assert-BePackageBuild 'same name left' $false 'west-two-east'
        [IO.File]::AppendAllText("$base/shared/wang.toml","`n# changed transitive package`n")
        $null=Assert-BePackageBuild 'nested manifest' $false 'west-two-east'
        [IO.File]::AppendAllText("$base/game/wang.toml","`n# changed project package`n")
        $null=Assert-BePackageBuild 'entry package manifest' $false 'west-two-east'
        [IO.File]::AppendAllText("$base/game/src/main.wang","`n// unused`n")
        [IO.File]::WriteAllText("$base/left/src/Unrelated.wang",'pub fn Ignored(){}')
        $null=Assert-BePackageBuild 'unrelated files' $true 'west-two-east'
        [IO.File]::AppendAllText("$base/game/examples/Launch.wang","`n// active entry`n")
        $null=Assert-BePackageBuild 'actual entry' $false 'west-two-east'
        # With only game/ declared, dependencies lie outside the cache input
        # boundary. The compiler can still build, but must not publish a key.
        $opts.Root="$base/game"
        $narrow=Invoke-BeBuildBin @opts
        Assert-True (!$narrow.Cached -and !$narrow.Key -and $narrow.CacheBypass -ceq 'unresolved-native-inputs') 'unverified input cached'
        Assert-True ((Invoke-BeProcess $narrow.Exe.FullName @() 15 -SlotWaitSeconds 30) -ceq 'west-two-east') 'uncached fallback failed'
        [pscustomobject]@{ok=$true;firstMs=$cold.ElapsedMs;hitMs=$warm.ElapsedMs;transitive=$true;
            duplicateNames=$true;manifest=$true;newLock=$true;unrelatedHit=$true;customEntry=$true;
            outsideRoot=$narrow.CacheBypass} | ConvertTo-Json -Compress
    } finally { Close-BeRunCache $run }
    return
}
if ($EditorMetadata) {
    # Only the symbols response is synthetic. Exercise the normal editor
    # input collection, index serialization and warm lookup without a build.
    $run=New-BeRunCache
    try {
        $base=$run.FullName
        $editor=[IO.Directory]::CreateDirectory("$base/editor").FullName
        $gui=[IO.Directory]::CreateDirectory("$base/gui").FullName
        $pkg=[IO.Directory]::CreateDirectory("$base/packages/fixture").FullName
        $entry=Join-Path $editor 'src/main.wang'
        $unit=Join-Path $pkg 'Lib.wang'
        [void][IO.Directory]::CreateDirectory("$editor/src")
        foreach($path in $entry,$unit,"$gui/wang.toml"){[IO.File]::WriteAllText($path,'fixture')}
        $cache=Get-BeBuildCacheRoot $editor
        $common=@{Parts=@('editor-inputs');BaseKey=(Get-BeSha256Text 'editor-inputs')}
        $lookup=@{CacheRoot=$cache;BaseKey=$common.BaseKey;CommonParts=$common.Parts;Root=$editor;EditorGui=$gui}
        function Get-FixtureIndex {
            function Invoke-BeProcess {
                @{format='wang-symbols/1';ok=$true;modules=@(@{file=$entry},@{file=$unit})}|ConvertTo-Json -Compress
            }
            $info=Get-BeEditorBuildInfo 'fixture' $entry $editor $gui $common
            Save-BeBuildIndex $cache $info
            $info.Key
        }
        $original=Get-FixtureIndex
        Assert-True ((Get-BeIndexedBuildKey @lookup) -ceq $original) 'missing metadata prevented reuse'
        foreach ($cfg in 'wang.lock','wang.toml') {
            $file=Join-Path $pkg $cfg
            [IO.File]::WriteAllText($file,'one')
            Assert-True ($null -eq (Get-BeIndexedBuildKey @lookup)) "added $cfg reused stale editor index"
            $present=Get-FixtureIndex
            Assert-True ($present -cne $original -and (Get-BeIndexedBuildKey @lookup) -ceq $present) "bad $cfg index"
            [IO.File]::WriteAllText($file,'two')
            Assert-True ($null -eq (Get-BeIndexedBuildKey @lookup)) "edited $cfg reused stale editor index"
            [IO.File]::Delete($file)
            Assert-True ($null -eq (Get-BeIndexedBuildKey @lookup)) "removed $cfg reused stale editor index"
            Assert-True ((Get-FixtureIndex) -ceq $original) "absent $cfg changed the baseline"
        }
        [IO.File]::Delete($unit)
        Assert-True ($null -eq (Get-BeIndexedBuildKey @lookup)) 'missing editor dependency treated as absent metadata'
    } finally { Close-BeRunCache $run }
    Assert-True (![IO.Directory]::Exists($run.FullName)) 'editor metadata test cleanup incomplete'
    [ordered]@{ok=$true;metadata=2;added=$true;edited=$true;removed=$true;missingSource=$true;cleaned=$true}|ConvertTo-Json -Compress
    return
}
if ($EditorInputs) {
    # This fixture uses the Editor's real pinned GUI and engine imports.
    # Work in an isolated cache. Never edit the checked-out dependencies.
    $run=New-BeRunCache
    Push-Location "$root/editor"
    try {
        $params=@{
            Root=$PWD.Path; Wang=Get-Wang; Entry='tests/AsepritePreview.test.wang'
            OutDir="$($run.FullName)/out"; CacheRoot="$($run.FullName)/cache"
            LockedEditor=$true; ExtraArgs=@('--backend','native','--no-plugins')
            SlotWaitSeconds=30; TimeoutSeconds=180
        }
        $first=Invoke-BeBuildBin @params
        $next=Invoke-BeBuildBin @params
        Assert-True (!$first.Cached -and $next.Cached -and $first.Key -and $first.Sha256 -ceq $next.Sha256) 'Editor inputs failed to cache'
        $index=@(Get-ChildItem "$($params.CacheRoot)/index/*.idx")
        Assert-True ($index.Count -eq 1) 'Expected one editor module index'
        $rows=[IO.File]::ReadAllLines($index[0].FullName)
        foreach($prefix in '@gui/src/gui.wang','@engine/src/core/Png.wang','@engine/packages/wang-aseprite/src/lib.wang','tests/AsepritePreview.test.wang'){
            Assert-True (@($rows | Where-Object {$_.StartsWith($prefix+[char]9,[StringComparison]::Ordinal)}).Count -eq 1) "Missing source $prefix"
        }
        $original=$rows[3]
        foreach($bad in @('../wang.toml','@gui/../wang.toml','@engine/../editor/wang.toml','@engine/build/unsafe.wang','/absolute.wang')){
            Assert-True ($null -eq (Resolve-BeEditorInput $PWD.Path "$($run.FullName)/gui" $bad)) "Admitted invalid input $bad"
        }
        $rows[3]=$original.Split([char]9)[0]+[char]9+('0'*64)
        [IO.File]::WriteAllLines($index[0].FullName,$rows)
        $recovered=Invoke-BeBuildBin @params
        Assert-True ($recovered.Cached -and $next.Sha256 -ceq $recovered.Sha256 -and [IO.File]::ReadAllLines($index[0].FullName)[3] -ceq $original) 'Index mismatch did not trigger a fresh module query'
        [pscustomobject]@{editorFiles=$rows.Count-3;firstMs=$first.ElapsedMs;hitMs=$next.ElapsedMs;rehashMs=$recovered.ElapsedMs;sha256=$next.Sha256;invalidPaths=5}|ConvertTo-Json -Compress
    }finally{Pop-Location;Close-BeRunCache $run}
    return
}
if ($WbcSample) { Measure-BeWbcSample | ConvertTo-Json -Compress -Depth 5; return }
if ($WbcInputs) { Test-BeWbcInputs | ConvertTo-Json -Compress; return }
$wbc = Test-BeWbcPrune
if ($WbcOnly) { $wbc | ConvertTo-Json -Compress; return }
$wang = Get-Wang
$work = Join-Path $root 'build/be-build-cache-test'
if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
[void][IO.Directory]::CreateDirectory($work)
$entry = Join-Path $work 'app.wang'
$out = Join-Path $work 'out'
$cacheRoot = Join-Path $work '.be-build-cache'
$utf8 = [Text.UTF8Encoding]::new($false)
function Write-App([string]$Version) {
    [IO.File]::WriteAllText($entry, "@Version(`"1`")`nfn main() { Io.Println(`"cache-$Version`"); }`n", $utf8)
}
function Invoke-App([string]$Exe) {
    return ((& $Exe 2>&1) -join "`n").Trim()
}
try {
    Write-App 'v1'
    $args0 = @('--backend', 'native', '--no-plugins')
    $r1 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r1.Cached -and $r1.Exe.Length -gt 0) 'first build must compile'
    Assert-True ((Invoke-App $r1.Exe.FullName) -ceq 'cache-v1') "unexpected v1 output"
    $r2 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True ($r2.Cached -and $r2.Sha256 -ceq $r1.Sha256) 'second build must reuse verified cache'
    Assert-True ((Invoke-App $r2.Exe.FullName) -ceq 'cache-v1') "unexpected cached output"
    # Non-executable build artifacts (demo-player MSVC game.obj on Windows, .o on Unix).
    $objName = if ($IsWindows) { 'blackengine.obj' } else { 'blackengine.o' }
    $objArgs = @('--mode','app','--backend','native','--no-plugins')
    $r2a = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir (Join-Path $work 'out-obj') -ExtraArgs $objArgs -ArtifactName $objName -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r2a.Cached -and $r2a.Exe.Name -ceq $objName -and (Test-Path -LiteralPath (Join-Path $work "out-obj/$objName"))) 'artifact build must publish named object'
    $r2b = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir (Join-Path $work 'out-obj') -ExtraArgs $objArgs -ArtifactName $objName -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True ($r2b.Cached -and $r2b.Sha256 -ceq $r2a.Sha256 -and $r2b.Exe.Name -ceq $objName) 'artifact build must hit cache'
    # Source content change must invalidate, even with same mtime.
    [IO.File]::SetLastWriteTimeUtc($entry, [IO.File]::GetLastWriteTimeUtc($entry))
    Write-App 'v2'
    $r3 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r3.Cached -and $r3.Key -cne $r1.Key) 'source change must miss'
    Assert-True ((Invoke-App $r3.Exe.FullName) -ceq 'cache-v2') "unexpected v2 output"
    # Flag change must produce a distinct key (fast-compile changes codegen).
    $r4 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs @('--backend', 'native', '--no-plugins', '--fast-compile') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r4.Cached -and $r4.Key -cne $r3.Key) 'flag change must miss'
    # Corrupt cached executable -> recompile, never reuse; output must be valid again.
    $cachedExe = $r4.Exe.FullName
    $r5 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs @('--backend', 'native', '--no-plugins', '--fast-compile') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True $r5.Cached 'fast-compile second build must hit'
    $cacheExe = Join-Path $cacheRoot "entries/$($r5.Key)/blackengine"
    if ($IsWindows) { $cacheExe += '.exe' }
    $raw = [IO.File]::ReadAllBytes($cacheExe)
    $raw[[int]($raw.Length / 2)] = $raw[[int]($raw.Length / 2)] -bxor 0xff
    [IO.File]::WriteAllBytes($cacheExe, $raw)
    $r6 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs @('--backend', 'native', '--no-plugins', '--fast-compile') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120
    Assert-True (!$r6.Cached -and $r6.Sha256 -ceq $r5.Sha256) 'corrupt cache must be recompiled to original hash'
    Assert-True ((Invoke-App $r6.Exe.FullName) -ceq 'cache-v2') 'repaired output runs'
    # Force rebuilds; NoCache bypasses cache storage.
    $r7 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs @('--backend', 'native', '--no-plugins', '--fast-compile') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120 -Force
    Assert-True (!$r7.Cached -and $r7.Sha256 -ceq $r5.Sha256) 'force must compile'
    $r8 = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir (Join-Path $work 'out-nocache') -ExtraArgs @('--backend', 'native', '--no-plugins') -Root $work -CacheRoot $cacheRoot -TimeoutSeconds 120 -NoCache
    Assert-True (!$r8.Cached -and !$r8.Key -and $r8.Sha256 -ceq $r3.Sha256) 'no-cache must compile without cache key'
    # Optional cache scope isolates platforms/projects sharing one cache root.
    $scopeRoot = Join-Path $work '.be-build-cache-shared'
    $r9a = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $scopeRoot -CacheScope 'macos-arm64' -TimeoutSeconds 120
    Assert-True (!$r9a.Cached -and (Test-Path -LiteralPath (Join-Path $scopeRoot "macos-arm64/entries/$($r9a.Key)"))) 'scoped cache must store under scope dir'
    $r9b = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $scopeRoot -CacheScope 'macos-arm64' -TimeoutSeconds 120
    Assert-True ($r9b.Cached -and $r9b.Sha256 -ceq $r9a.Sha256) 'same scope must hit cache'
    $r9c = Invoke-BeBuildBin -Wang $wang -Entry $entry -OutDir $out -ExtraArgs $args0 -Root $work -CacheRoot $scopeRoot -CacheScope 'windows-x64' -TimeoutSeconds 120
    Assert-True (!$r9c.Cached) 'different scope must not share cache entry'
    $scopeRejected = $false
    try { Get-BeBuildCacheRoot $work $scopeRoot 'bad/scope' | Out-Null } catch { $scopeRejected = $true }
    Assert-True $scopeRejected 'invalid cache scope must be rejected'
    # Prune keeps bounded entries and drops malformed directories.
    $fake = Join-Path $work 'fake-cache'
    $entries = Join-Path $fake 'entries'
    [void][IO.Directory]::CreateDirectory($entries)
    foreach ($i in 1..6) {
        $name = ('{0:x64}' -f $i)
        $d = Join-Path $entries $name
        [void][IO.Directory]::CreateDirectory($d)
        [IO.File]::WriteAllLines((Join-Path $d 'manifest.tsv'), [string[]]@('be-build-cache-v2', 'key=' + $name, 'exe=blackengine', 'sha256=' + ('a'*64), 'bytes=10'), $utf8)
        [IO.File]::WriteAllBytes((Join-Path $d 'x.bin'), [byte[]]::new(10))
        [IO.Directory]::SetLastWriteTimeUtc($d, [DateTime]::UtcNow.AddMinutes(-$i))
    }
    $junk = Join-Path $entries 'junk'
    [void][IO.Directory]::CreateDirectory($junk)
    Invoke-BeBuildCachePrune -CacheRoot $fake -KeepKey ('{0:x64}' -f 6) -MaxEntries 3 | Out-Null
    $left = @(Get-ChildItem -LiteralPath $entries -Directory).Count
    Assert-True ($left -le 3 -and (Test-Path -LiteralPath (Join-Path $entries ('{0:x64}' -f 6))) -and !(Test-Path -LiteralPath $junk)) "prune failed: left=$left"
    [ordered]@{
        format = 'blackengine.build-cache-test/1'; ok = $true
        wbc = $wbc
        firstMs = $r1.ElapsedMs; hitMs = $r2.ElapsedMs; compileMs = $r1.CompileMs; cachedCompileMs = $r2.CompileMs
        exeBytes = $r1.Bytes; sourceInvalidated = $true; flagInvalidated = $true
        corruptRepaired = $true; forceRebuilt = $true; noCacheBypassed = $true; artifactCached = $true; pruneKept = $left; scopeIsolated = $true
    } | ConvertTo-Json -Compress
} finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    foreach ($varName in @('r1', 'r2', 'r2a', 'r2b', 'r3', 'r4', 'r5', 'r6', 'r7')) {
        $key = Get-Variable -Name $varName -ValueOnly -ErrorAction SilentlyContinue
        if ($key -and $key.Key) { Remove-BeBuildCacheEntry -CacheRoot $cacheRoot -Key $key.Key }
    }
}
