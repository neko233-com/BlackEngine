#requires -Version 7.7
# The browser's gameplay VM and optional presentation VM are built from one
# immutable release, together with the compiler that produces the program.
. "$PSScriptRoot/../tools/bootstrap/runtime.ps1"

function Read-BeWebRuntimeHash([string]$Path,[long]$Limit){
    Assert-BeRuntimePath $Path
    $file=Get-Item -LiteralPath $Path -Force
    if($file.PSIsContainer -or $file.LinkType -or $file.Length -lt 8 -or $file.Length -gt $Limit){
        throw "Invalid Web SDK file: $($file.Name)"
    }
    $source=$file.OpenRead()
    try{
        $magic=[byte[]]::new(8)
        $source.ReadExactly($magic)
        if([Convert]::ToHexString($magic) -cne '0061736D01000000'){throw "Invalid Wasm header: $($file.Name)"}
        $source.Position=0
        return [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($source))
    }finally{$source.Dispose()}
}

function Read-BeWebSdk([string]$Directory,[string]$CompilerHash,[string]$Commit,[switch]$GameplayOnly){
    $receipt=Join-Path $Directory 'web-embed.json'
    Assert-BeRuntimePath $receipt
    $item=Get-Item -LiteralPath $receipt -Force
    if($item.PSIsContainer -or $item.LinkType -or $item.Length -gt 4096){throw 'Invalid Web SDK receipt'}
    $options=[Text.Json.JsonDocumentOptions]::new()
    $options.AllowDuplicateProperties=$false
    $options.MaxDepth=3
    $doc=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($receipt),$options)
    try{
        $record=$doc.RootElement
        if($record.GetProperty('format').GetString() -cne 'be.web-embed/2' -or
           $Commit -cnotmatch '\A[0-9a-f]{40}\z' -or $record.GetProperty('source').GetString() -cne $Commit -or
           $record.GetProperty('compilerSha256').GetString() -cne $CompilerHash -or
           $record.GetProperty('target').GetString() -cne 'wasm32-unknown-unknown'){
            throw 'Web SDK source, target or compiler differs from the selected release'
        }
        $gameplay=Join-Path $Directory 'wang_wasm.wasm'
        $gameplayHash=Read-BeWebRuntimeHash $gameplay 16MB
        if($gameplayHash -cne $record.GetProperty('gameplaySha256').GetString()){throw 'Gameplay Wasm digest mismatch'}
        $embed=Join-Path $Directory 'wang_embed.wasm'
        $embedHash=''
        if(!$GameplayOnly){
            if($record.GetProperty('abi').GetInt32() -ne 2 -or $record.GetProperty('scratch').GetInt32() -ne 1){
                throw 'Unsupported Web presentation ABI'
            }
            $embedHash=Read-BeWebRuntimeHash $embed 12MB
            if($embedHash -cne $record.GetProperty('embedSha256').GetString()){throw 'Presentation Wasm digest mismatch'}
        }
        return [pscustomobject]@{directory=$Directory;source=$Commit;gameplay=$gameplay;gameplaySha256=$gameplayHash
            embed=$embed;embedSha256=$embedHash;compilerSha256=$CompilerHash}
    }finally{$doc.Dispose()}
}

function Read-BeInstalledWebSdk([string]$Install,[string]$Wang,[string]$ExpectedCommit,[switch]$InventoryOnly){
    $index=Join-Path $Install 'distribution.json'
    Assert-BeRuntimePath $index
    if(([IO.FileInfo]$index).Length -gt 1MB){throw 'Unexpected Web SDK distribution size'}
    $options=[Text.Json.JsonDocumentOptions]::new()
    $options.AllowDuplicateProperties=$false
    $options.MaxDepth=5
    $doc=[Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($index),$options)
    try{
        $plan=$doc.RootElement
        if($plan.GetProperty('schema').GetString() -cne 'be.desktop-distribution/1' -or
           $plan.GetProperty('target').GetString() -cne 'windows-x64' -or $plan.GetProperty('profile').GetString() -cne 'Full'){
            throw 'Expected the Windows Full authoring distribution'
        }
        $files=$plan.GetProperty('files')
        try { $compiler=Get-BeWindowsCompilerDigest $Install $files }
        catch {throw "Web SDK compiler differs from the installed bundle: $_"}
        if(!$InventoryOnly -and (Get-BeRuntimeHash $Wang) -cne $compiler){
            throw 'Web SDK compiler differs from the installed bundle'
        }
        $sdk=Read-BeWebSdk (Join-Path $Install 'sdk/web') $compiler $ExpectedCommit
        foreach($leaf in 'wang_wasm.wasm','wang_embed.wasm','web-embed.json'){
            $name="sdk/web/$leaf"
            if((Get-BeRuntimeHash (Join-Path $Install $name)) -cne $files.GetProperty($name).GetString()){
                throw "Installed Web SDK digest mismatch: $leaf"
            }
        }
        return $sdk
    }finally{$doc.Dispose()}
}

function Get-BeWebSdk([string]$Wang,[switch]$GameplayOnly){
    $bundle=Get-BeInstalledBundle
    if($bundle){
        $install=[IO.Path]::GetFullPath("$bundle/../..")
        $lock=Get-BeSdkLock
        if(!(Test-Path -LiteralPath "$install/sdk/web/web-embed.json")){
            $spec=Get-Content "$install/platforms/runtime.lock.json" -Raw|ConvertFrom-Json -AsHashtable
            $compilerHash=Get-BeRuntimeHash $Wang
            if($spec.commit -cne $lock.commit -or $compilerHash -cne $lock.assets[(Get-BeBootstrapTarget)].compilerSha256){throw 'Web SDK lock mismatch'}
            $module=$spec.modules.web
            $dir=Join-Path (Get-BeInstalledData) "platforms/web/$($module.sha256)"
            if(!(Test-Path "$dir/wang_wasm.wasm")){throw 'Use Download Center or be download install web'}
            foreach($leaf in 'wang_wasm.wasm','wang_embed.wasm'){
                if((Read-BeWebRuntimeHash "$dir/$leaf" 16MB) -cne $module.entries[$leaf].sha256){throw "Web SDK checksum mismatch: $leaf"}
            }
            return [pscustomobject]@{directory=$dir;source=$lock.commit;gameplay="$dir/wang_wasm.wasm";embed="$dir/wang_embed.wasm"
                gameplaySha256=$module.entries['wang_wasm.wasm'].sha256;embedSha256=$module.entries['wang_embed.wasm'].sha256;compilerSha256=$compilerHash}
        }
        if ($IsMacOS) {
            $compilerHash=Get-BeRuntimeHash $Wang
            if ($compilerHash -cne $lock.assets['macos-arm64'].compilerSha256) {throw 'Wrong macOS Web compiler'}
            $inventory=Get-Content "$install/distribution.json" -Raw | ConvertFrom-Json -AsHashtable
            foreach ($leaf in 'wang_wasm.wasm','wang_embed.wasm','web-embed.json') {
                if ((Get-BeRuntimeHash "$install/sdk/web/$leaf") -cne $inventory.files["sdk/web/$leaf"]) {throw "Damaged Web SDK: $leaf"}
            }
            return Read-BeWebSdk "$install/sdk/web" $compilerHash $lock.commit -GameplayOnly:$GameplayOnly
        }
        . "$PSScriptRoot/../tools/windows/embed-sdk.ps1"
        $native=Read-BeWindowsEmbedSdk $install $Wang -ExpectedVersion $lock.version -ExpectedCommit $lock.commit -ExpectedCompilerVersion $lock.version
        return Read-BeInstalledWebSdk $install $Wang $native.commit
    }
    $repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../wang'))
    $pin=Get-BeEmbedSource $repo $Wang
    if($env:BE_WINDOWS_EMBED_COMMIT -and $env:BE_WINDOWS_EMBED_COMMIT -cne $pin.Commit){
        throw 'Web and Windows Embed must use the same reviewed release revision'
    }
    if(!$GameplayOnly){
        & git --no-replace-objects -C $repo cat-file -e "$($pin.Commit):crates/wang-embed/src/web_scratch.rs" 2>$null
        if($LASTEXITCODE){throw '[blocked] The pinned Wang Embed source does not provide the browser scratch ABI.'}
    }
    $compilerHash=Get-BeRuntimeHash $Wang
    $cache=Join-Path $repo "target/be-web-embed-$($pin.Version)/$($pin.Commit)/$compilerHash"
    $directory=Join-Path $cache 'sdk'
    $mutex=[Threading.Mutex]::new($false,'BlackEngine-Web-'+(Get-BeSha256Text $directory))
    $locked=$false
    try{
        try{$locked=$mutex.WaitOne([TimeSpan]::FromMinutes(20))}
        catch [Threading.AbandonedMutexException]{$locked=$true}
        if(!$locked){throw 'Timed out waiting for the Web SDK build'}
        if([IO.File]::Exists("$directory/web-embed.json")){
            try{return Read-BeWebSdk $directory $compilerHash $pin.Commit -GameplayOnly:$GameplayOnly}
            catch{Write-Verbose "Rebuilding incomplete Web SDK cache: $($_.Exception.Message)"}
        }
        Assert-BeRuntimePath $cache
        $work=New-BeRunCache
        try{
            $source=Join-Path $work.FullName 'source'
            $zip=Join-Path $work.FullName 'wang.zip'
            $git=(Get-Command git -CommandType Application | Select-Object -First 1).Source
            $cargo=(Get-Command cargo -CommandType Application | Select-Object -First 1).Source
            $null=Invoke-BeProcess $git @('--no-replace-objects','-C',$repo,'-c','core.autocrlf=false','archive','--format=zip',"--output=$zip",$pin.Commit) 120 -SlotWaitSeconds 30
            Expand-Archive -LiteralPath $zip -DestinationPath $source
            $arguments=@('build','--offline','--locked','--lib','--release','--target','wasm32-unknown-unknown',
                '--target-dir',"$cache/build",'-p','wang-wasm')
            if(!$GameplayOnly){$arguments+=@('-p','wang-embed')}
            Push-Location -LiteralPath $source
            try{$null=Invoke-BeProcess $cargo $arguments 1200 -SlotWaitSeconds 30}
            finally{Pop-Location}
            $built=Join-Path $cache 'build/wasm32-unknown-unknown/release'
            $gameplayHash=Read-BeWebRuntimeHash "$built/wang_wasm.wasm" 16MB
            $record=[ordered]@{format='be.web-embed/2';source=$pin.Commit;compilerSha256=$compilerHash
                target='wasm32-unknown-unknown';gameplaySha256=$gameplayHash}
            $files=@('wang_wasm.wasm')
            if(!$GameplayOnly){
                $record.embedSha256=Read-BeWebRuntimeHash "$built/wang_embed.wasm" 12MB
                $record.abi=2
                $record.scratch=1
                $files+='wang_embed.wasm'
            }
            if((Get-BeRuntimeHash $Wang) -cne $compilerHash){throw 'Wang Release changed while building the Web SDK'}
            Assert-BeRuntimePath $directory
            [void][IO.Directory]::CreateDirectory($directory)
            $files+='web-embed.json'
            foreach($name in $files){
                $temporary=Join-Path $directory ('.'+[guid]::NewGuid().ToString('N')+'.tmp')
                try{
                    if($name -ceq 'web-embed.json'){
                        [IO.File]::WriteAllText($temporary,($record|ConvertTo-Json -Compress))
                    }else{[IO.File]::Copy("$built/$name",$temporary)}
                    [IO.File]::Move($temporary,"$directory/$name",$true)
                }finally{[IO.File]::Delete($temporary)}
            }
            return Read-BeWebSdk $directory $compilerHash $pin.Commit -GameplayOnly:$GameplayOnly
        }finally{Close-BeRunCache $work}
    }finally{
        if($locked){$mutex.ReleaseMutex()}
        $mutex.Dispose()
    }
}
