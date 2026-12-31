import test from 'node:test';
import assert from 'node:assert/strict';
import {resolveProfile, buildPlatformFiles, subpackagePlanLimits, platformHardLimits, MAX_SETTINGS_BYTES} from '../settings.mjs';

const base = {title: '小岛 Game', width: 1920, height: 1080};
const wxId = 'wx0123456789abcdef';
const ttId = 'ttABCDEFGHIJKLMNOPQRSTUVWX';

function rejects(text, platform, defaults, pattern) {
  assert.throws(() => resolveProfile(text, platform, defaults), pattern);
}

test('legacy string AppIds keep canonical output unchanged', () => {
  const resolved = resolveProfile(JSON.stringify({wechat: wxId}), 'wechat', base);
  assert.equal(resolved.appid, wxId);
  assert.equal(resolved.backend, 'auto');
  assert.equal(resolved.orientation, 'landscape');
  assert.equal(resolved.hd, true);
  assert.equal(resolved.ui, null);
  assert.deepEqual(resolved.subpackages, {mode: 'auto', loading: 'lazy', prefetch: true, independent: false});
  const files = buildPlatformFiles({platform: 'wechat', title: base.title, width: 1920, height: 1080, appid: wxId});
  assert.deepEqual(files.project, {projectname: base.title, setting: {es6: true, enhance: true}, compileType: 'game', appid: wxId});
  assert.deepEqual(files.game, {deviceOrientation: 'landscape'});
});

test('rich platform profile canonicalizes every supported parameter', () => {
  const text = JSON.stringify({
    wechat: {
      appid: wxId,
      title: '定制标题',
      backend: 'webgl2',
      orientation: 'landscapeLeft',
      showStatusBar: true,
      resizable: false,
      networkTimeout: {downloadFile: 20000, request: 10000},
      hd: false,
      projectConfig: {
        libVersion: '3.8.10',
        setting: {minified: true, es6: true, enhance: true}
      },
      ui: {
        input: 'touch',
        touch: {
          drag: false,
          zones: [{label: '返回', h: 0.2, w: 0.15, y: 0.7, x: 0.7, key: 'K'}],
          choice: 'off',
          tap: true,
          menu: true
        }
      }
    }
  });
  const resolved = resolveProfile(text, 'wechat', base);
  assert.deepEqual(resolved, {
    appid: wxId,
    title: '定制标题',
    width: 1920,
    height: 1080,
    backend: 'webgl2',
    orientation: 'landscapeLeft',
    showStatusBar: true,
    resizable: false,
    networkTimeout: {request: 10000, downloadFile: 20000},
    projectConfig: {libVersion: '3.8.10', setting: {es6: true, enhance: true, minified: true}},
    ui: {
      input: 'touch',
      touch: {
        tap: true, drag: false, menu: true, choice: 'off',
        zones: [{key: 'K', x: 0.7, y: 0.7, w: 0.15, h: 0.2, label: '返回'}]
      }
    },
    hd: false,
    remote: null,
    devServer: null,
    subpackages: {mode: 'auto', loading: 'lazy', prefetch: true, independent: false}
  });
  const files = buildPlatformFiles({platform: 'wechat', ...resolved, packages: ['pkg1', 'pkg2']});
  assert.deepEqual(Object.keys(files.project), ['projectname', 'setting', 'compileType', 'libVersion', 'appid']);
  assert.deepEqual(files.game.subpackages, [{name: 'pkg1', root: 'pkg1/'}, {name: 'pkg2', root: 'pkg2/'}]);
  assert.deepEqual(Object.keys(files.project.setting), ['es6', 'enhance', 'minified']);
  assert.deepEqual(files.project.setting, {es6: true, enhance: true, minified: true});
  assert.deepEqual(files.game, {
    deviceOrientation: 'landscapeLeft',
    showStatusBar: true,
    resizable: false,
    networkTimeout: {request: 10000, downloadFile: 20000},
    subpackages: [{name: 'pkg1', root: 'pkg1/'}, {name: 'pkg2', root: 'pkg2/'}]
  });
});

test('douyin profile rejects wechat-only backend and projectConfig', () => {
  const resolved = resolveProfile(JSON.stringify({
    douyin: {appid: ttId, showStatusBar: false, resizable: true, orientation: 'portrait'}
  }), 'douyin', base);
  assert.equal(resolved.backend, 'webgpu');
  assert.equal(resolved.orientation, 'portrait');
  assert.equal(resolved.projectConfig, null);
  rejects(JSON.stringify({douyin: {backend: 'webgl2'}}), 'douyin', base, /Douyin requires WebGPU/);
  rejects(JSON.stringify({douyin: {backend: 'auto'}}), 'douyin', base, /Douyin requires WebGPU/);
  rejects(JSON.stringify({douyin: {projectConfig: {setting: {es6: false}}}}), 'douyin', base, /projectConfig.*wechat/);
  rejects(JSON.stringify({douyin: {orientation: 'landscapeLeft'}}), 'douyin', base, /orientation/);
});

test('platform allowlists, types and sizes reject unknown or malformed input', () => {
  rejects('{"wechat":{}}', 'wechat', {...base, title: ''}, /Invalid title/);
  assert.equal(resolveProfile('', 'wechat', base).title, base.title);
  rejects('[]', 'wechat', base, /minigame.settings.json/);
  rejects('{"unknown":"x"}', 'wechat', base, /Unexpected mini-game platform/);
  rejects(`{"wechat":"wrong"}`, 'wechat', base, /AppId/);
  rejects('{"wechat":false}', 'wechat', base, /AppId/);
  rejects(`{"wechat":{"appid":"wx123"}}`, 'wechat', base, /AppId/);
  rejects('{"wechat":{"title":""}}', 'wechat', base, /title/);
  rejects('{"wechat":{"title":"a\\u0001"}}', 'wechat', base, /title/);
  rejects('{"wechat":{"backend":"webgl1"}}', 'wechat', base, /backend/);
  rejects('{"wechat":{"orientation":"sideways"}}', 'wechat', base, /orientation/);
  rejects('{"wechat":{"showStatusBar":"yes"}}', 'wechat', base, /showStatusBar/);
  rejects('{"wechat":{"resizable":1}}', 'wechat', base, /resizable/);
  rejects('{"wechat":{"hd":"no"}}', 'wechat', base, /hd/);
  rejects('{"wechat":{"projectConfig":{"libVersion":"bad version"}}}', 'wechat', base, /libVersion/);
  rejects('{"wechat":{"projectConfig":{"setting":{"es6":"yes"}}}}', 'wechat', base, /setting\.es6/);
  rejects('{"wechat":{"projectConfig":{"setting":{"unknown":true}}}}', 'wechat', base, /setting/);
  rejects('{"wechat":{"projectConfig":{"other":true}}}', 'wechat', base, /projectConfig/);
  rejects('{"wechat":{"networkTimeout":{"request":0}}}', 'wechat', base, /networkTimeout/);
  rejects('{"wechat":{"networkTimeout":{"other":10}}}', 'wechat', base, /networkTimeout/);
  rejects('{"wechat":{"networkTimeout":{}}}', 'wechat', base, /networkTimeout/);
  rejects('{"wechat":{"extra":1}}', 'wechat', base, /Unknown wechat setting/);
  rejects('{"wechat":"wx0123456789abcdef","wechat":"wx0123456789abcdef"}', 'wechat', base, /Duplicate/);
  rejects('{"wechat":{"ui":{"input":"touch"},"ui":{}}}', 'wechat', base, /Duplicate/);
  rejects(`{"wechat":${'"' + 'x'.repeat(MAX_SETTINGS_BYTES) + '"'}}`, 'wechat', base, /AppId/);
});

test('ui touch policy validates input, flags, choices and zone geometry', () => {
  rejects('{"wechat":{"ui":{}}}', 'wechat', base, /Invalid ui/);
  rejects('{"wechat":{"ui":{"input":"keyboard"}}}', 'wechat', base, /ui\.input/);
  rejects('{"wechat":{"ui":{"other":1}}}', 'wechat', base, /Unknown ui/);
  rejects('{"wechat":{"ui":{"input":"touch","touch":{}}}}', 'wechat', base, /ui\.touch/);
  rejects('{"wechat":{"ui":{"touch":{"tap":1}}}}', 'wechat', base, /ui\.touch\.tap/);
  rejects('{"wechat":{"ui":{"touch":{"choice":"halves"}}}}', 'wechat', base, /choice/);
  rejects('{"wechat":{"ui":{"touch":{"zones":[]}}}}', 'wechat', base, /zones/);
  rejects('{"wechat":{"ui":{"touch":{"zones":{}}}}}', 'wechat', base, /zones/);
  rejects('{"wechat":{"ui":{"touch":{"zones":[{"key":"X","x":0,"y":0,"w":1,"h":1}]}}}}', 'wechat', base, /zone 0 key/);
  rejects('{"wechat":{"ui":{"touch":{"zones":[{"key":"K","x":0.8,"y":0,"w":0.3,"h":1}]}}}}', 'wechat', base, /zone 0 rect/);
  rejects('{"wechat":{"ui":{"touch":{"zones":[{"key":"K","x":0,"y":0,"w":0,"h":1}]}}}}', 'wechat', base, /zone 0 rect/);
  rejects('{"wechat":{"ui":{"touch":{"zones":[{"key":"K","x":0,"y":0,"w":1,"h":1,"extra":1}]}}}}', 'wechat', base, /zone 0 setting/);
  rejects('{"wechat":{"ui":{"touch":{"zones":[{"key":"K","x":0,"y":0,"w":1,"h":1,"label":""}]}}}}', 'wechat', base, /zone 0 label/);
  const nine = Array.from({length: 9}, () => ({key: 'K', x: 0, y: 0, w: 0.1, h: 0.1}));
  rejects(JSON.stringify({wechat: {ui: {touch: {zones: nine}}}}), 'wechat', base, /zones/);
});

test('subpackage policy validates platform limits and canonicalizes targets', () => {
  assert.deepEqual(resolveProfile('{"wechat":{"subpackages":"off"}}', 'wechat', base).subpackages,
    {mode: 'off', loading: 'lazy', prefetch: true, independent: false});
  assert.deepEqual(resolveProfile('{"wechat":{"subpackages":{"mode":"auto","loading":"eager","prefetch":false,"mainLimitMB":3,"totalLimitMB":25,"packageLimitMB":2,"maxPackages":8}}}', 'wechat', base).subpackages,
    {mode: 'auto', loading: 'eager', prefetch: false, independent: false, mainLimitMB: 3, totalLimitMB: 25, packageLimitMB: 2, maxPackages: 8});
  assert.equal(resolveProfile('{"douyin":{"subpackages":{"totalLimitMB":20}}}', 'douyin', base).subpackages.totalLimitMB, 20);
  rejects('{"wechat":{"subpackages":{}}}', 'wechat', base, /subpackages/);
  rejects('{"wechat":{"subpackages":{"mode":"manual"}}}', 'wechat', base, /subpackages\.mode/);
  rejects('{"wechat":{"subpackages":{"loading":"lazyish"}}}', 'wechat', base, /subpackages\.loading/);
  rejects('{"wechat":{"subpackages":{"prefetch":"yes"}}}', 'wechat', base, /subpackages\.prefetch/);
  rejects('{"wechat":{"subpackages":{"independent":"yes"}}}', 'wechat', base, /subpackages\.independent/);
  rejects('{"wechat":{"subpackages":{"extra":1}}}', 'wechat', base, /Unknown subpackages/);
  rejects('{"wechat":{"subpackages":{"mainLimitMB":5}}}', 'wechat', base, /mainLimitMB.*limit/);
  rejects('{"wechat":{"subpackages":{"totalLimitMB":31}}}', 'wechat', base, /totalLimitMB.*limit/);
  rejects('{"douyin":{"subpackages":{"totalLimitMB":21}}}', 'douyin', base, /totalLimitMB.*limit/);
  rejects('{"wechat":{"subpackages":{"packageLimitMB":31}}}', 'wechat', base, /packageLimitMB.*limit/);
  rejects('{"wechat":{"subpackages":{"maxPackages":1}}}', 'wechat', base, /maxPackages/);
  rejects('{"wechat":{"subpackages":{"maxPackages":65}}}', 'wechat', base, /maxPackages/);
  rejects('{"wechat":{"subpackages":{"totalLimitMB":2,"mainLimitMB":3}}}', 'wechat', base, /mainLimitMB/);
  rejects('{"wechat":{"subpackages":{"totalLimitMB":2,"mainLimitMB":1,"packageLimitMB":3}}}', 'wechat', base, /packageLimitMB/);
  assert.equal(subpackagePlanLimits('auto', 'wechat').mainBytes, 4 * 1024 * 1024);
  assert.equal(subpackagePlanLimits('auto', 'wechat').totalBytes, 30 * 1024 * 1024);
  assert.equal(subpackagePlanLimits('auto', 'wechat').packageBytes, 4 * 1024 * 1024);
  assert.equal(subpackagePlanLimits('auto', 'douyin').totalBytes, 20 * 1024 * 1024);
  assert.equal(subpackagePlanLimits({mode: 'auto', mainLimitMB: 2, totalLimitMB: 10, packageLimitMB: 3, maxPackages: 8}, 'wechat').packageBytes, 3 * 1024 * 1024);
  assert.equal(subpackagePlanLimits({mode: 'auto', mainLimitMB: 1, totalLimitMB: 2}, 'wechat').packageBytes, 2 * 1024 * 1024);
  assert.equal(platformHardLimits('wechat').totalBytes, 30 * 1024 * 1024);
  assert.equal(platformHardLimits('douyin').totalBytes, 20 * 1024 * 1024);
});

test('CLI overrides fail on conflict and win when the profile omits them', () => {
  const text = JSON.stringify({wechat: {appid: wxId, backend: 'webgl2'}});
  assert.equal(resolveProfile(text, 'wechat', {...base, appid: wxId}).appid, wxId);
  rejects(text, 'wechat', {...base, appid: 'wxffffffffffffffff'}, /AppId conflicts/);
  rejects(text, 'wechat', {...base, backend: 'auto'}, /GraphicsBackend conflicts/);
  assert.equal(resolveProfile(text, 'wechat', {...base, backend: 'webgl2'}).backend, 'webgl2');
  assert.equal(resolveProfile('{}', 'wechat', {...base, backend: 'webgl2'}).backend, 'webgl2');
  assert.equal(resolveProfile('{}', 'douyin', base).backend, 'webgpu');
  rejects('{}', 'douyin', {...base, backend: 'webgl2'}, /Douyin requires WebGPU/);
});

test('remote CDN and independent subpackage profiles validate and canonicalize', () => {
  const resolved = resolveProfile(JSON.stringify({wechat: {
    remote: {baseUrl: 'https://cdn.example.com/game/', assets: ['hd', 'atlas']},
    subpackages: {independent: true, loading: 'eager'}
  }}), 'wechat', base);
  assert.deepEqual(resolved.remote, {
    baseUrl: 'https://cdn.example.com/game', cache: true, assets: ['atlas', 'hd'], manifest: true
  });
  assert.equal(resolved.subpackages.independent, true);
  assert.equal(resolved.subpackages.loading, 'eager');
  const files = buildPlatformFiles({platform: 'wechat', title: base.title, width: 1920, height: 1080,
    remote: resolved.remote, packages: ['pkg1'], independent: true});
  assert.deepEqual(files.project.packOptions, {ignore: [{type: 'folder', value: 'remote'}]});
  assert.deepEqual(files.game.subpackages, [
    {name: 'pkg1', root: 'pkg1/'}, {name: 'indep', root: 'indep/', independent: true}
  ]);
  const only = buildPlatformFiles({platform: 'wechat', title: base.title, width: 1920, height: 1080,
    packages: [], independent: true});
  assert.deepEqual(only.game.subpackages, [{name: 'indep', root: 'indep/', independent: true}]);
  for (const remote of [
    {}, {baseUrl: 'http://cdn.example.com/game'}, {baseUrl: 'https://u:p@cdn.example.com/x'},
    {baseUrl: 'https://cdn.example.com/x?y=1'}, {baseUrl: 'https://cdn.example.com/x#y'},
    {baseUrl: 'https://cdn.example.com/a b'}, {baseUrl: 'not a url'},
    {baseUrl: 'https://cdn.example.com/game', cache: 'yes'},
    {baseUrl: 'https://cdn.example.com/game', assets: []},
    {baseUrl: 'https://cdn.example.com/game', assets: ['atlas', 'atlas']},
    {baseUrl: 'https://cdn.example.com/game', assets: ['scene']},
    {baseUrl: 'https://cdn.example.com/game', manifest: 'yes'},
    {baseUrl: 'https://cdn.example.com/game', extra: true}
  ]) {
    rejects(JSON.stringify({wechat: {remote}}), 'wechat', base, /remote/);
  }
  assert.equal(resolveProfile(JSON.stringify({douyin: {subpackages: {independent: true}}}), 'douyin', base).subpackages.independent, true);
  assert.equal(subpackagePlanLimits({independent: true}, 'wechat').independent, true);
  assert.equal(subpackagePlanLimits({independent: true}, 'wechat').independentBytes, 4 * 1024 * 1024);
  assert.equal(platformHardLimits('douyin').independentBytes, 4 * 1024 * 1024);
});

test('devServer switch and loopback HTTP remote base validate', () => {
  const local = resolveProfile(JSON.stringify({wechat: {
    remote: {baseUrl: 'http://127.0.0.1:17890/'},
    devServer: {enabled: true, port: 17901}
  }}), 'wechat', base);
  assert.deepEqual(local.remote, {baseUrl: 'http://127.0.0.1:17890', cache: true, assets: ['atlas', 'audio', 'hd'], manifest: true});
  assert.deepEqual(local.devServer, {enabled: true, port: 17901});
  assert.deepEqual(resolveProfile(JSON.stringify({wechat: {devServer: true}}), 'wechat', base).devServer, {enabled: true, port: 6570});
  assert.deepEqual(resolveProfile(JSON.stringify({wechat: {devServer: false}}), 'wechat', base).devServer, {enabled: false, port: 6570});
  for (const host of ['http://localhost:8080/game', 'http://[::1]:8080/game']) {
    assert.equal(resolveProfile(JSON.stringify({wechat: {remote: {baseUrl: host}}}), 'wechat', base).remote.baseUrl, host);
  }
  for (const remote of [{baseUrl: 'http://192.168.1.20:8080/game'}, {baseUrl: 'http://cdn.example.com'}]) {
    rejects(JSON.stringify({wechat: {remote}}), 'wechat', base, /remote/);
  }
  for (const devServer of [{}, {port: 70000}, {port: '17890'}, {enabled: 'yes'}, {enabled: true, extra: 1}, []]) {
    rejects(JSON.stringify({wechat: {devServer}}), 'wechat', base, /devServer/);
  }
});

test('cross-platform settings sections are validated without leaking wechat-only options', () => {
  rejects(JSON.stringify({douyin: 'wrong'}), 'wechat', base, /AppId/);
  rejects(JSON.stringify({wechat: 'wrong'}), 'douyin', base, /AppId/);
  rejects(JSON.stringify({wechat: {}, douyin: {projectConfig: {setting: {es6: false}}}}), 'wechat', base, /projectConfig.*wechat/);
  const resolved = resolveProfile(JSON.stringify({
    wechat: {projectConfig: {libVersion: '3.8.10', setting: {es6: false}}, showStatusBar: true},
    douyin: {showStatusBar: false}
  }), 'douyin', base);
  assert.equal(resolved.projectConfig, null);
  assert.equal(resolved.showStatusBar, false);
});

test('named profiles select a single platform and keep each WeChat identity isolated', () => {
  const profile = (input,defaults=base) => resolveProfile(input,'wechat',defaults,{named:true});
  const first = profile(JSON.stringify({wechat:{appid:wxId,title:'First',orientation:'portrait'}}));
  const second = profile('{"wechat":{"appid":"wx2222222222222222","title":"Second"}}');
  const firstFiles = buildPlatformFiles({...first,platform:'wechat'});
  const secondFiles = buildPlatformFiles({...second,platform:'wechat'});
  assert.equal(firstFiles.project.appid,wxId);
  assert.equal(firstFiles.game.deviceOrientation,'portrait');
  assert.equal(secondFiles.project.appid,'wx2222222222222222');
  assert.equal(secondFiles.project.projectname,'Second');
  assert.equal(secondFiles.game.deviceOrientation,'landscape');
  for(const text of ['', '{}', '{"douyin":{}}', '{"wechat":{}, "douyin":{}}'])
    assert.throws(()=>profile(text),/exactly one wechat/);
  assert.throws(()=>profile('{"wechat":{"secret":"no"}}'),/Unknown/);
  assert.throws(()=>profile('{"wechat":{},"wechat":{}}'),/Duplicate/);
  assert.throws(()=>profile(JSON.stringify({wechat:wxId}),{...base,appid:second.appid}),/conflicts/);
});

test('HD resident capacity profile is explicit, bounded and absent by default',()=>{
  const settings={wechat:{appid:wxId,backend:'webgl2',hdResidentLayers:2},
    douyin:{appid:ttId,backend:'webgpu',hdResidentLayers:64}};
  assert.equal(resolveProfile(JSON.stringify(settings),'wechat',base).hdResidentLayers,2);
  assert.equal(resolveProfile(JSON.stringify(settings),'douyin',base).hdResidentLayers,64);
  assert.equal(resolveProfile(JSON.stringify({wechat:{appid:wxId,hdResidentLayers:1}}),'wechat',{...base,backend:'webgpu'}).hdResidentLayers,1);
  assert.equal(Object.hasOwn(resolveProfile(JSON.stringify({wechat:wxId}),'wechat',base),'hdResidentLayers'),false);
  for(const bad of [0,65,1.5,'2',null,true]) rejects(JSON.stringify({wechat:{appid:wxId,backend:'webgl2',hdResidentLayers:bad}}),'wechat',base,/Invalid hdResidentLayers/);
  for(const backend of ['auto','metal']) rejects(JSON.stringify({wechat:{appid:wxId,backend,hdResidentLayers:2}}),'wechat',base,/Invalid hdResidentLayers/);
  rejects(JSON.stringify({wechat:{appid:wxId,hdResidentLayers:2}}),'wechat',base,/Invalid hdResidentLayers/);
  rejects(JSON.stringify({wechat:{appid:wxId,backend:'webgl2',hd:false,hdResidentLayers:2}}),'wechat',base,/Invalid hdResidentLayers/);
  rejects(JSON.stringify({douyin:{appid:ttId,hdResidentLayers:2}}),'douyin',base,/Invalid hdResidentLayers/);
});
