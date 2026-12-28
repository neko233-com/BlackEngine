# Offline staging fixture. Use the exact pinned Git objects, never a user's
# demo cache or working files. Only write to the test's private runtime.
function Copy-BeDemoFixture([string]$Checkout,[string]$Installed,[string]$Name,[string]$Git='git') {
    $lock=Get-Content "$Installed/templates/demos.lock.json" -Raw | ConvertFrom-Json -AsHashtable
    $native=Join-Path $Installed $(if($IsWindows){'be.exe'}else{'be'})
    if([IO.File]::Exists($native)){$status=& $native demo status $Name|ConvertFrom-Json}
    else{$status=& "$Installed/tools/demo-source.ps1" -Name $Name}
    if (!$env:BLACKENGINE_RUNTIME_ROOT -or [IO.Path]::Exists($status.root)) {throw 'Expected private empty demo cache'}
    $archive=Join-Path $env:BLACKENGINE_RUNTIME_ROOT "$Name.zip"
    [void][IO.Directory]::CreateDirectory($env:BLACKENGINE_RUNTIME_ROOT)
    & $Git -C $Checkout archive --format=zip --output=$archive $lock.revision -- @($lock.demos[$Name].Keys)
    if ($LASTEXITCODE) {throw "Missing demo fixture commit $($lock.revision)"}
    [IO.Compression.ZipFile]::ExtractToDirectory($archive,$status.root)
    [IO.File]::Delete($archive)
    if([IO.File]::Exists($native)){
        $null=& $native demo require $Name
        if($LASTEXITCODE){throw "Invalid demo fixture: $Name"}
    }else{$null=& "$Installed/tools/demo-source.ps1" -Name $Name -Action Require}
}
