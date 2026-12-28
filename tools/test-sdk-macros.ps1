#requires -Version 7.5
<#
.SYNOPSIS
Headless regression test for tools/sdk-macros.ps1 (App + mini-game feature gating).
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../scripts/guard.ps1')

$tool = Join-Path $PSScriptRoot 'sdk-macros.ps1'
$sourceRoot = Join-Path ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))) '../BlackEngine-SDK-TapTap/src'
$scratch = Join-Path ([IO.Path]::GetTempPath()) ("sdk-macros-test-" + [Guid]::NewGuid().ToString('N'))
$cases = 0

function Assert-True([bool]$Condition, [string]$Message) {
    if (!$Condition) { throw "assertion_failed:$Message" }
}

function Emit-Json([object]$Value) {
    ConvertTo-Json -InputObject $Value -Compress -Depth 6
}

function Write-Project([string]$Name, [object]$Macros) {
    $path = Join-Path $scratch $Name
    $obj = [ordered]@{ format = 'blackengine.project/1'; name = $Name }
    if ($null -ne $Macros) { $obj['macros'] = $Macros }
    [IO.File]::WriteAllText($path, (ConvertTo-Json -InputObject $obj -Compress -Depth 6), [Text.UTF8Encoding]::new($false))
    return $path
}

function Invoke-Stage([string]$ProjectPath, [string]$StageDir, [string]$Platform, [string[]]$Extra = @()) {
    $argv = @('-NoProfile', '-File', $tool, '-Project', $ProjectPath, '-StageDir', $StageDir, '-Platform', $Platform) + $Extra
    $raw = (& pwsh @argv 2>&1 | Out-String).Trim()
    $code = $LASTEXITCODE
    $lines = @($raw -split '\r?\n' | Where-Object { $_ -ne '' })
    Assert-True ($lines.Count -eq 1) "single_line_json:$(($lines -join ' | '))"
    $json = $lines[0] | ConvertFrom-Json
    return [pscustomobject]@{ ExitCode = $code; Json = $json; Raw = $lines[0] }
}

function Assert-Files([string]$StageDir, [string[]]$Expected) {
    $actual = @(Get-ChildItem -LiteralPath $StageDir -Force | ForEach-Object { $_.Name } | Sort-Object -CaseSensitive)
    $want = @($Expected | Sort-Object -CaseSensitive)
    Assert-True (($actual -join ',') -ceq ($want -join ',')) "staged_files:expected=[$($want -join ',')] actual=[$($actual -join ',')]"
}

function Assert-Success($Result, [int64]$Mask, [string]$Canonical, [string[]]$Adapters) {
    Assert-True ($Result.ExitCode -eq 0) "expected_success:$($Result.Raw)"
    Assert-True ($Result.Json.ok -eq $true) "ok_flag:$($Result.Raw)"
    Assert-True ([int64]$Result.Json.mask -eq $Mask) "mask:expected=$Mask actual=$($Result.Json.mask)"
    Assert-True ($Result.Json.canonical -ceq $Canonical) "canonical:expected=$Canonical actual=$($Result.Json.canonical)"
    Assert-True ((@($Result.Json.adapters) -join ',') -ceq ($Adapters -join ',')) "adapters:$($Result.Json.adapters)"
}

function Assert-Error($Result, [string]$Fragment) {
    Assert-True ($Result.ExitCode -ne 0) "expected_failure:$($Result.Raw)"
    Assert-True ($Result.Json.ok -eq $false) "error_ok_flag:$($Result.Raw)"
    Assert-True ($Result.Raw.Contains($Fragment)) "error_fragment:$Fragment actual=$($Result.Raw)"
}

try {
    [void][IO.Directory]::CreateDirectory($scratch)
    $cases += 1
    $pApp = Write-Project 'p-app.json' @('SDK_TAPTAP', 'SDK_ALIPAY', 'SDK_PHONE_LOGIN')
    $sApp = Join-Path $scratch 'stage-app'
    $r = Invoke-Stage $pApp $sApp 'app'
    Assert-Success $r 49 'SDK_ALIPAY,SDK_PHONE_LOGIN,SDK_TAPTAP' @('SdkAliPay.wang', 'SdkPhoneLogin.wang', 'SdkTapTap.wang')
    Assert-Files $sApp @('FeatureConfig.wang', 'SdkAliPay.wang', 'SdkPhoneLogin.wang', 'SdkTapTap.wang')
    Assert-True ($r.Json.buildKind -ceq 'app') 'app_build_kind'

    $cases += 1
    $pIos = Write-Project 'p-ios.json' ([ordered]@{ SDK_IOS = $true; SDK_TENCENT = $true; SDK_GOOGLE_PLAY = $false })
    $sIos = Join-Path $scratch 'stage-ios'
    $r = Invoke-Stage $pIos $sIos 'ios'
    Assert-Success $r 132 'SDK_IOS,SDK_TENCENT' @('SdkIos.wang', 'SdkTencent.wang')
    Assert-Files $sIos @('FeatureConfig.wang', 'SdkIos.wang', 'SdkTencent.wang')
    Assert-True (!(Test-Path -LiteralPath (Join-Path $sIos 'SdkGooglePlay.wang'))) 'disabled_google_play_absent'

    $cases += 1
    $pOverride = Write-Project 'p-override.json' @('SDK_IOS', 'SDK_TAPTAP')
    $sOverride = Join-Path $scratch 'stage-override'
    $r = Invoke-Stage $pOverride $sOverride 'app' @('-Macros', 'SDK_TAPTAP')
    Assert-Success $r 32 'SDK_TAPTAP' @('SdkTapTap.wang')
    Assert-Files $sOverride @('FeatureConfig.wang', 'SdkTapTap.wang')
    $r = Invoke-Stage $pOverride $sOverride 'app' @('-Macros', '!SDK_IOS')
    Assert-Success $r 32 'SDK_TAPTAP' @('SdkTapTap.wang')
    Assert-Files $sOverride @('FeatureConfig.wang', 'SdkTapTap.wang')

    $cases += 1
    $pWx = Write-Project 'p-wx.json' @('SDK_MINIGAME_WX')
    $sWx = Join-Path $scratch 'stage-wx'
    $r = Invoke-Stage $pWx $sWx 'wechat'
    Assert-Success $r 8 'SDK_MINIGAME_WX' @('SdkMiniGameWx.wang')
    Assert-Files $sWx @('FeatureConfig.wang', 'SdkMiniGameWx.wang')
    Assert-True ($r.Json.buildKind -ceq 'minigame') 'wechat_build_kind'

    $cases += 1
    $pEmpty = Write-Project 'p-empty.json' @()
    $sDy = Join-Path $scratch 'stage-douyin'
    $r = Invoke-Stage $pEmpty $sDy 'douyin'
    Assert-Success $r 0 '' @()
    Assert-Files $sDy @('FeatureConfig.wang')

    $cases += 1
    $sTaptap = Join-Path $scratch 'stage-taptap'
    $r = Invoke-Stage $pOverride $sTaptap 'taptap' @('-Macros', 'SDK_TAPTAP')
    Assert-Success $r 32 'SDK_TAPTAP' @('SdkTapTap.wang')
    Assert-True ($r.Json.buildKind -ceq 'minigame') 'taptap_build_kind'

    $cases += 1
    $appCfg = [IO.File]::ReadAllText((Join-Path $sApp 'FeatureConfig.wang'))
    $taptapCfg = [IO.File]::ReadAllText((Join-Path $sTaptap 'FeatureConfig.wang'))
    $bitOf = { param([string]$Text) (@($Text -split '\r?\n' | Where-Object { $_ -like 'if (name == *' }) -join "`n") }
    Assert-True ((& $bitOf $appCfg) -ceq (& $bitOf $taptapCfg)) 'uniform_bit_table'
    Assert-True ($appCfg.Contains('pub fn FullMask() -> int64 { return 511; }')) 'uniform_full_mask'
    $pShared = Write-Project 'p-shared.json' @('SDK_TAPTAP')
    $sSharedApp = Join-Path $scratch 'stage-shared-app'
    $rApp = Invoke-Stage $pShared $sSharedApp 'app'
    Assert-True ($rApp.Json.mask -eq $r.Json.mask -and $rApp.Json.canonical -ceq $r.Json.canonical) 'same_mask_app_and_minigame'

    $cases += 1
    $sDetA = Join-Path $scratch 'stage-det-a'
    $sDetB = Join-Path $scratch 'stage-det-b'
    $dA = Invoke-Stage $pApp $sDetA 'app'
    $dB = Invoke-Stage $pApp $sDetB 'app'
    Assert-True ($dA.Json.mask -eq $dB.Json.mask -and $dA.Json.canonical -ceq $dB.Json.canonical) 'deterministic_json'
    foreach ($file in (Get-ChildItem -LiteralPath $sDetA -File)) {
        $other = Join-Path $sDetB $file.Name
        Assert-True (Test-Path -LiteralPath $other) "determinism_missing:$($file.Name)"
        Assert-True ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ceq (Get-FileHash -LiteralPath $other -Algorithm SHA256).Hash) "determinism_hash:$($file.Name)"
    }

    $cases += 1
    $sPrune = Join-Path $scratch 'stage-prune'
    $null = Invoke-Stage (Write-Project 'p-prune-a.json' @('SDK_IOS')) $sPrune 'ios'
    Assert-True (Test-Path -LiteralPath (Join-Path $sPrune 'SdkIos.wang')) 'prune_before'
    $r = Invoke-Stage $pOverride $sPrune 'app' @('-Macros', 'SDK_TAPTAP')
    Assert-Success $r 32 'SDK_TAPTAP' @('SdkTapTap.wang')
    Assert-Files $sPrune @('FeatureConfig.wang', 'SdkTapTap.wang')

    $cases += 1
    $r = Invoke-Stage (Write-Project 'p-unknown.json' @('SDK_FAKE')) (Join-Path $scratch 'stage-unknown') 'app'
    Assert-Error $r 'unknown_macro'
    $r = Invoke-Stage $pEmpty (Join-Path $scratch 'stage-unknown-cli') 'app' @('-Macros', 'SDK_NOPE')
    Assert-Error $r 'unknown_macro'

    $cases += 1
    $r = Invoke-Stage $pIos (Join-Path $scratch 'stage-bad-ios') 'android'
    Assert-Error $r 'incompatible_platform'
    $r = Invoke-Stage $pWx (Join-Path $scratch 'stage-bad-app') 'app'
    Assert-Error $r 'incompatible_platform'
    $r = Invoke-Stage $pWx (Join-Path $scratch 'stage-bad-wechat') 'wechat' @('-Macros', 'SDK_IOS')
    Assert-Error $r 'incompatible_platform'
    $r = Invoke-Stage $pEmpty (Join-Path $scratch 'stage-bad-platform') 'harmonyos'
    Assert-Error $r 'unknown_platform'

    $cases += 1
    $linkDir = Join-Path $scratch 'stage-link'
    [void][IO.Directory]::CreateSymbolicLink($linkDir, $sApp)
    $r = Invoke-Stage $pApp $linkDir 'app'
    Assert-Error $r 'symlink_rejected'
    $linkChild = Join-Path $sApp 'SdkLinked.wang'
    [void][IO.File]::CreateSymbolicLink($linkChild, (Join-Path $sourceRoot 'Lib.wang'))
    try {
        $r = Invoke-Stage $pApp $sApp 'app'
        Assert-Error $r 'symlink_rejected'
    } finally {
        [IO.File]::Delete($linkChild)
    }

    $cases += 1
    $emptySibling = Join-Path $scratch 'empty-siblings'
    [void][IO.Directory]::CreateDirectory($emptySibling)
    $r = Invoke-Stage $pApp (Join-Path $scratch 'stage-missing-repo') 'app' @('-SiblingRoot', $emptySibling)
    Assert-Error $r 'missing_sibling_repo'
    $r = Invoke-Stage $pApp (Join-Path $scratch 'stage-dotdot/../stage-dotdot') 'app'
    Assert-Error $r 'path_escape'
    $r = Invoke-Stage $pApp (Join-Path $scratch 'stage-escape-sibling') 'app' @('-SiblingRoot', ([IO.Path]::GetTempPath().TrimEnd([IO.Path]::DirectorySeparatorChar)))
    Assert-Error $r 'path_escape'

    $cases += 1
    foreach ($dir in @($sApp, $sIos, $sWx)) {
        foreach ($f in (Get-ChildItem -LiteralPath $dir -File)) {
            $text = [IO.File]::ReadAllText($f.FullName)
            Assert-True ($text -cnotmatch '(?i)(appsecret|private[_-]?key|api[_-]?key|access[_-]?token|password)\s*[:=]') "credential_scan:$($f.Name)"
        }
    }

    $cases += 1
    $w = Get-Wang
    Invoke-BeProcess $w -SlotWaitSeconds 30 @('check', (Join-Path $sWx 'FeatureConfig.wang'), '--ownership') 180 | Out-Null
    Invoke-BeProcess $w -SlotWaitSeconds 30 @('check', (Join-Path $sWx 'SdkMiniGameWx.wang'), '--ownership') 180 | Out-Null
    $testFile = Join-Path $scratch 'FrozenConfig.test.wang'
    [IO.File]::WriteAllText($testFile, @'
import "stage-wx/FeatureConfig.wang" as cfg;

@Test
fn frozen_config_matches_generated_mask() {
    AssertEq(cfg.Mask(), 8);
    AssertEq(cfg.FullMask(), 511);
    AssertEq(cfg.Canonical(), "SDK_MINIGAME_WX");
    AssertEq(cfg.Platform(), "wechat");
    AssertEq(cfg.BuildKind(), "minigame");
    Assert(cfg.Has("SDK_MINIGAME_WX"));
    Assert(!cfg.Has("SDK_IOS"));
    AssertEq(cfg.BitOf("SDK_TAPTAP"), 32);
    AssertEq(cfg.Enabled().Len(), 1);
}
'@, [Text.UTF8Encoding]::new($false))
    Invoke-BeProcess $w -SlotWaitSeconds 30 @('test', $testFile, '--strict', '-j', '1') 180 | Out-Null
    Invoke-BeProcess $w -SlotWaitSeconds 30 @('test', $testFile, '--strict', '-j', '1', '--native') 240 | Out-Null

    $cases += 1
    $pVoice = Write-Project 'p-voice.json' @('SDK_TEAMVOICE')
    $sVoice = Join-Path $scratch 'stage-voice'
    $r = Invoke-Stage $pVoice $sVoice 'taptap'
    Assert-Success $r 64 'SDK_TEAMVOICE' @('teamvoice/Bridge.wang','teamvoice/Const.wang','teamvoice/Frame.wang','teamvoice/Lib.wang','teamvoice/Session.wang','teamvoice/Types.wang')
    Assert-True (Test-Path -LiteralPath (Join-Path $sVoice 'teamvoice/Lib.wang')) 'teamvoice_core_staged'
    Assert-True (!(Test-Path -LiteralPath (Join-Path $sVoice 'SdkTapTap.wang'))) 'teamvoice_other_adapter_absent'
    Invoke-BeProcess $w -SlotWaitSeconds 30 @('check', (Join-Path $sVoice 'teamvoice/Lib.wang'), '--ownership') 180 | Out-Null
    $rDisabled = Invoke-Stage $pEmpty $sVoice 'taptap'
    Assert-True (!(Test-Path -LiteralPath (Join-Path $sVoice 'teamvoice'))) 'teamvoice_core_pruned'

    # Wwise is optional even on the test runner. Use an isolated, non-executable
    # fixture here. The independent repository tests the real staged client.
    $cases += 1
    $wwProject = Write-Project 'p-wwise.json' @('SDK_WWISE')
    $wwStage = Join-Path $scratch 'stage-wwise'
    $wwRoot = Join-Path $scratch 'wwise-siblings'
    [void][IO.Directory]::CreateDirectory($wwRoot)
    $opts = @('-SiblingRoot',$wwRoot)
    $repoTool = Join-Path $PSScriptRoot 'sdk-repos.ps1'
    $plan = & $repoTool ensure SDK_WWISE -SiblingRoot $wwRoot -DryRun | ConvertFrom-Json
    $pkg = $plan.packages[0]
    $bulk = & $repoTool ensure all -SiblingRoot $wwRoot -DryRun | ConvertFrom-Json
    Assert-True ($bulk.packages.macro -cnotcontains 'SDK_WWISE' -and $bulk.packages.macro -ccontains 'SDK_TEAMVOICE') 'wwise_explicit_only'
    Assert-True ($pkg.repo -ceq 'BlackEngine-Wwise' -and $pkg.url -ceq 'https://github.com/neko233-com/BlackEngine-Wwise.git' -and
        !$pkg.present -and !(Test-Path -LiteralPath $pkg.path)) 'wwise_registry'
    Assert-Success (Invoke-Stage $pEmpty $wwStage linux $opts) 0 '' @()
    Assert-Error (Invoke-Stage $wwProject $wwStage linux $opts) 'missing_sibling_repo:SDK_WWISE:BlackEngine-Wwise'
    $source = [IO.Directory]::CreateDirectory((Join-Path $pkg.path 'src')).FullName
    [IO.File]::WriteAllText("$source/Lib.wang",'// Wwise core')
    Assert-Error (Invoke-Stage $wwProject $wwStage linux $opts) 'adapter_not_file:wwise/Embed.wang'
    [void][IO.File]::CreateSymbolicLink("$source/Embed.wang","$source/Lib.wang")
    Assert-Error (Invoke-Stage $wwProject $wwStage linux $opts) 'symlink_rejected:wwise/Embed.wang'
    [IO.File]::Delete("$source/Embed.wang")
    [IO.File]::WriteAllText("$source/Embed.wang",'// Host binding')
    [IO.File]::WriteAllText("$source/Probe.wang",'// Test only')
    [IO.File]::WriteAllText("$source/Init.bnk",'fixture')
    foreach ($target in 'app','windows','macos','linux','android','ios') {
        $cases += 1
        $r = Invoke-Stage $wwProject $wwStage $target $opts
        Assert-Success $r 256 'SDK_WWISE' @('wwise/Lib.wang','wwise/Embed.wang')
        Assert-True ($r.Json.fullMask -eq 511 -and $r.Json.repos.SDK_WWISE -ceq $pkg.repo) "wwise_config:$target"
        Assert-Files $wwStage @('FeatureConfig.wang','wwise')
        Assert-Files "$wwStage/wwise" @('Lib.wang','Embed.wang')
        Assert-True ([IO.File]::ReadAllText("$wwStage/wwise/Embed.wang") -ceq '// Host binding') 'wwise_copy'
    }
    $cases += 1
    [IO.File]::WriteAllText("$wwStage/wwise/other.txt",'keep')
    Assert-Error (Invoke-Stage $pEmpty $wwStage linux $opts) 'unexpected_stage_child:wwise/other.txt'
    Assert-True ([IO.File]::ReadAllText("$wwStage/wwise/other.txt") -ceq 'keep') 'wwise_preserve_unknown'
    [IO.File]::Delete("$wwStage/wwise/other.txt")
    Assert-Success (Invoke-Stage $wwProject $wwStage linux ($opts + @('-Macros','!SDK_WWISE'))) 0 '' @()
    Assert-Files $wwStage @('FeatureConfig.wang')
    foreach ($target in 'wechat','douyin','taptap') {
        $cases += 1
        Assert-Error (Invoke-Stage $wwProject $wwStage $target $opts) "incompatible_platform:SDK_WWISE:$target"
    }
    Assert-Error (Invoke-Stage $wwProject $wwStage web $opts) 'unknown_platform:web'
    Assert-Error (Invoke-Stage $pVoice $wwStage linux $opts) 'incompatible_platform:SDK_TEAMVOICE:linux'
    Emit-Json ([ordered]@{ ok = $true; cases = $cases; tool = 'tools/sdk-macros.ps1' })
    exit 0
} catch {
    Emit-Json ([ordered]@{ ok = $false; cases = $cases; case = $cases; error = $_.Exception.Message })
    exit 1
} finally {
    if ([IO.Directory]::Exists($scratch)) {
        $item = Get-Item -LiteralPath $scratch -Force
        if ($item -is [IO.DirectoryInfo] -and !($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            [IO.Directory]::Delete($scratch, $true)
        }
    }
}
