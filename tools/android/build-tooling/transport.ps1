# Parse once. The canonical URL is compiled as a Java string; Android's
# cleartext policy takes a hostname, not a URL, port or path.
function Resolve-AndroidFeed([string]$Address) {
    $url = $null
    if ($Address -notmatch '\Ahttps?://[^/@?#\\\s]+(?:/[^?#\\\p{Cc}]*)?\z' -or
        ![Uri]::TryCreate($Address,[UriKind]::Absolute,[ref]$url) -or $url.Port -le 0 -or
        $url.UserInfo -or $url.Query -or $url.Fragment -or $url.Host.EndsWith('.') -or
        $url.HostNameType -notin 'Dns','IPv4','IPv6' -or $url.IdnHost.Contains('%')) {
        throw 'UpdateUrl must be an absolute HTTP(S) directory without credentials, query or fragment'
    }
    $authority = [UriBuilder]::new($url)
    $authority.Host = $url.IdnHost
    $canonical = $authority.Uri
    if ($canonical.AbsoluteUri -match '["\\\p{Cc}]') { throw 'Invalid update origin' }
    $policy = ''
    if ($canonical.Scheme -eq 'http') {
        $domain = [Security.SecurityElement]::Escape($canonical.Host)
        $policy = @"
<network-security-config>
    <base-config cleartextTrafficPermitted="false" />
    <domain-config cleartextTrafficPermitted="true">
        <domain includeSubdomains="false">$domain</domain>
    </domain-config>
</network-security-config>
"@
    }
    [pscustomobject]@{ Address=$canonical.AbsoluteUri.TrimEnd('/'); Policy=$policy }
}
