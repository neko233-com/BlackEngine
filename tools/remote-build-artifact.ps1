#requires -Version 7.5
# Short-lived binary artifact server for the pure Wang remote build service.
# Started by tools/remote-build.ps1 with a one-time token; serves only exact
# job artifact paths from .be/remote-build/jobs/<id>/artifact.zip.
param(
    [Parameter(Mandatory)][ValidateRange(1024,65535)][int]$Port,
    [Parameter(Mandatory)][string]$Token,
    [Parameter(Mandatory)][string]$JobsRoot,
    [string]$Bind = '127.0.0.1'
)
$ErrorActionPreference = 'Stop'
$jobs = [IO.Path]::GetFullPath($JobsRoot)
$listener = [Net.HttpListener]::new()
$prefixHost = if ($Bind -in @('0.0.0.0','*','::')) { if ($IsWindows) { '+' } else { '*' } } else { $Bind }
$listener.Prefixes.Add("http://${prefixHost}:$Port/")
$listener.Start()
[Console]::Out.WriteLine("Artifact server ready: $Port")
[Console]::Out.Flush()
while ($listener.IsListening) {
    try { $ctx = $listener.GetContext() } catch { break }
    try {
        $path = $ctx.Request.Url.AbsolutePath
        $query = [Web.HttpUtility]::ParseQueryString($ctx.Request.Url.Query)
        $ok = $path -cmatch '^/artifact/([0-9]+-[0-9]+)$' -and $query['token'] -ceq $Token
        $file = if ($ok) { Join-Path $jobs "$($Matches[1])/artifact.zip" } else { '' }
        if (!$file -or !(Test-Path -LiteralPath $file -PathType Leaf)) {
            $ctx.Response.StatusCode = if (!$ok) { 401 } else { 404 }
            $ctx.Response.Close()
            continue
        }
        $item = Get-Item -LiteralPath $file -Force
        if ($item.LinkType) { $ctx.Response.StatusCode = 403; $ctx.Response.Close(); continue }
        $ctx.Response.StatusCode = 200
        $ctx.Response.ContentType = 'application/zip'
        $ctx.Response.ContentLength64 = $item.Length
        $ctx.Response.Headers.Add('X-Artifact-Sha256', (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant())
        $stream = [IO.File]::OpenRead($file)
        try { $stream.CopyTo($ctx.Response.OutputStream) }
        finally { $stream.Dispose() }
    } finally { $ctx.Response.Close() }
}
