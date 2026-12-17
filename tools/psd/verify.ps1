#requires -Version 7.7
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
. "$root/tools/wang.ps1"
$wang = Get-Wang
Push-Location $root
try {
    $dir = 'build/psd-' + [guid]::NewGuid().ToString('N')
    Write-Host "Evidence: $dir"
    & node "$PSScriptRoot/test.mjs" $dir
    if ($LASTEXITCODE) { throw 'PSD contract tests failed.' }
    $result = & "$root/tools/import-psd.ps1" -Psd "$dir/图层 测试.psd" -OutDir "$dir/cooked" | ConvertFrom-Json
    if (!$result.changed -or $result.written -ne 2) { throw 'Wrong first import result' }
    $raw = & "$root/tools/import-psd.ps1" -Psd "$dir/raw.psd" -OutDir "$dir/raw" | ConvertFrom-Json
    if ($raw.written -ne 1) { throw 'Wrong RAW import result' }
    @"
import "../../src/editor/psd_prefab.wang" as psd;
import "../../src/scene/prefab.wang" as pref;
import "../../src/assets/manager.wang" as assets;
import "../../src/core/scene.wang" as scene;
import fs;
@version("1")
@test
fn consume_real_psd() {
    let doc = psd.load("$dir/cooked");
    AssertEq(doc.error, "");
    AssertEq(doc.layers.Len(), 3);
    let sc = scene.scene_new();
    let mgr = assets.manager_new();
    let inst = pref.prefab_instantiate(doc.prefab, sc, mgr, 200);
    AssertEq(inst.entries.Len(), 2);
    AssertEq(sc.entities.Get(1 as int32).name, "按钮 改");
    Assert(!sc.entities.Get(1 as int32).visible);
    Assert(fs.exists(pref.prefab_asset(doc.prefab, 55)));
    let raw = psd.load("$dir/raw");
    AssertEq(raw.error, "");
    AssertEq(raw.layers.Get(0 as int32).name, "RGB");
    Assert(raw.layers.Get(0 as int32).id > 4294967295);
}
"@ | Set-Content -LiteralPath "$dir/consume.test.wang" -Encoding utf8NoBOM
    foreach ($suite in 'tests/psd_prefab.test.wang',"$dir/consume.test.wang") {
        try { Invoke-BeProcess $wang @('test',$suite) 600 }
        catch { throw "Wang interpreter tests failed. $_" }
        try { Invoke-BeProcess $wang @('test',$suite,'--native') 600 | Tee-Object -Variable log }
        catch { throw "Native tests failed. $_" }
        if (!($log -match '0 failed, 0 unsupported')) { throw 'Native tests failed.' }
    }
} finally { Pop-Location }
