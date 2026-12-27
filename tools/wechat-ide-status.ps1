#requires -Version 7.5
# The IDE CLI can exit zero after a logical failure. Return only fixed states,
# never raw CLI output (it may contain local account details).
function Get-WeChatCliStatus {
    param([Parameter(Mandatory)][ValidateSet('islogin','open')][string]$Command,
          [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
          [Parameter(Mandatory)][int]$ExitCode)
    $plain=$Text -replace '\x1B\[[0-9;]*m',''
    if ($plain -match 'service port (?:is )?disabled|服务端口已关闭') {
        return 'service-port-disabled'
    }
    if ($plain -match '\[error\]' -and $plain -match 'AppID' -and $plain -match '\bcode\s*:?\s*10\b') {
        return 'appid-rejected'
    }
    if ($ExitCode -ne 0 -or $plain -match '\[error\]|\b(?:error:|failed\b)|"(?:success|ok)"\s*:\s*false\b') {
        return 'failed'
    }
    if ($Command -eq 'islogin') {
        $answers=[regex]::Matches($plain,'"(?:islogin|login)"\s*:\s*(true|false)\b')
        if ($answers.Count -eq 1) {
            if ($answers[0].Groups[1].Value -ceq 'true') { return 'logged-in' }
            return 'signed-out'
        }
    } elseif ($plain -match '(?m)^\s*(?:\[success\]|[✔✓]\s+open\s*$)') {
        return 'open-requested'
    }
    return 'unconfirmed'
}
