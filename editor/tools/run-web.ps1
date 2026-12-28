#requires -Version 7.7
# Loopback only. Serve the completed site, never the project or directory lists.
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/build-helpers.ps1"
Assert-Physical $Directory $true
$mime=@{'.html'='text/html; charset=utf-8';'.js'='text/javascript';'.mjs'='text/javascript';'.json'='application/json';'.wasm'='application/wasm';'.png'='image/png';'.wgsl'='text/plain'}
$probe=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
$probe.Start();$port=$probe.LocalEndpoint.Port;$probe.Stop()
$http=[Net.HttpListener]::new()
$url="http://127.0.0.1:$port/"
$http.Prefixes.Add($url)
try{
    $http.Start();[Console]::WriteLine($url);[Console]::Out.Flush()
    while($http.IsListening){
        $request=$http.GetContextAsync()
        if(!$request.Wait(900000)){break}
        $ctx=$request.Result
        try{
            $name=$ctx.Request.Url.AbsolutePath.Substring(1)
            if(!$name){$name='index.html'}
            if($ctx.Request.HttpMethod -notin 'GET','HEAD' -or $name -notmatch '^[a-z0-9_-][a-z0-9_.-]*$' -or ![IO.File]::Exists("$Directory/$name")){
                $ctx.Response.StatusCode=404;continue
            }
            Assert-Physical "$Directory/$name" $false
            $ctx.Response.ContentType=$mime[[IO.Path]::GetExtension($name)] ?? 'application/octet-stream'
            $file=[IO.File]::OpenRead("$Directory/$name")
            try{
                $ctx.Response.ContentLength64=$file.Length
                if($ctx.Request.HttpMethod -eq 'GET'){$file.CopyTo($ctx.Response.OutputStream)}
            }finally{$file.Dispose()}
        }catch{$ctx.Response.Abort()}finally{$ctx.Response.Close()}
    }
}finally{$http.Close()}
