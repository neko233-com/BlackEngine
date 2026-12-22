#requires -Version 7.5
# Explicit Build action for trusted local gameplay projects. No server or deployment.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Project,
    [ValidateSet('default','disabled','low','medium','high')][string]$StripLevel='default'
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest

. "$PSScriptRoot/export-staging.ps1"
Invoke-LocalExport $Project web {
    # Keep the compiler's progress separate from the Editor's one-line JSON protocol.
    $log=& pwsh -NoProfile -File "$PSScriptRoot/player.ps1" web -Project $Project -OutDir $stage -StripLevel $StripLevel 2>&1
    if ($LASTEXITCODE) { throw "Web player build failed: $($log -join [Environment]::NewLine)" }
    Check-Stage
    $html=[IO.File]::ReadAllText("$stage/index.html")
    if (!$html.Contains('data-application-id="'+$identity.applicationId+'"') -or
        !$html.Contains('data-app-version="'+$identity.version+'"') -or
        !$html.Contains('data-app-build="'+$identity.build+'"') -or
        [IO.File]::ReadAllText("$stage/updates.json") -cne 'null' -or
        [IO.File]::Exists("$stage/post.mjs") -ne ($null -ne $post -and $post.enabled)) {
        throw 'Unexpected Web player identity, feed or post settings'
    }
    # Recheck the three published files together after the player copied them into this stage.
    $modules=Read-BePlayerModules $stage 'web' $identity.applicationId $identity.version $identity.build -PublishedWeb
    if ($StripLevel -ne 'default' -and $modules.Manifest.plan.level -cne $StripLevel.ToLowerInvariant()) {
        throw 'Unexpected Web module stripping level'
    }
    [ordered]@{platform='web';backend='webgpu';fallback='webgl2';localOnly=$true;output=$dest;entry='index.html'
        applicationId=$identity.applicationId;post=$post} | ConvertTo-Json -Compress
}
