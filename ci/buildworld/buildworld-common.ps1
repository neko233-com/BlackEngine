#requires -Version 7.5
# BlackEngine BuildWorld 公共辅助：注册项目、校验流水线、离线 plan。

function Get-BuildWorldToken {
    param(
        [Parameter(Mandatory = $true)][string]$ServerUrl,
        [string]$Token = '',
        [string]$Username = 'root',
        [string]$Password = 'root'
    )
    if ($Token) { return $Token }
    $base = $ServerUrl.TrimEnd('/')
    $body = @{ username = $Username; password = $Password } | ConvertTo-Json -Compress
    $login = Invoke-RestMethod -Method Post -Uri "$base/api/auth/login" -NoProxy -ContentType 'application/json' -Body $body
    if (-not $login.token) { throw "BuildWorld login failed at $base" }
    return [string]$login.token
}

function Invoke-BuildWorldApi {
    param(
        [Parameter(Mandatory = $true)][string]$ServerUrl,
        [Parameter(Mandatory = $true)][string]$Token,
        [Parameter(Mandatory = $true)][string]$Method,
        [Parameter(Mandatory = $true)][string]$Path,
        [object]$Body = $null
    )
    $base = $ServerUrl.TrimEnd('/')
    $params = @{
        Method  = $Method
        Uri     = "$base$Path"
        Headers = @{ Authorization = "Bearer $Token" }
        NoProxy = $true
    }
    if ($null -ne $Body) {
        $params.ContentType = 'application/json'
        $params.Body = ($Body | ConvertTo-Json -Depth 12 -Compress)
    }
    return Invoke-RestMethod @params
}

function Read-BuildWorldRegistry {
    param([string]$RegistryPath)
    if (-not (Test-Path -LiteralPath $RegistryPath)) { throw "registry not found: $RegistryPath" }
    $registry = Get-Content -LiteralPath $RegistryPath -Raw | ConvertFrom-Json -AsHashtable
    if ($registry.schema -ne 1) { throw "unsupported registry schema: $($registry.schema)" }
    if (-not $registry.projects -or @($registry.projects).Count -eq 0) { throw 'registry has no projects' }
    return $registry
}