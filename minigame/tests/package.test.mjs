import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync, existsSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import vm from 'node:vm';
import {crc32,deflateSync} from 'node:zlib';
import {assemble, inspect} from '../package.mjs';
import {resolveProfile} from '../settings.mjs';

const wxId = 'wx0123456789abcdef';
const gameplay = `function createBlackEngineGame(){return function(){return {
_BEGameInit(){},_BEGameCreate(){return 1;},_BEGameFrame(){return 1;},
_BEGameSprites(){return 1;},_BEGameDestroy(){},_malloc(){return 0;},_free(){},HEAPF32:[]
};};}`;

function stageDir(extra = {}, atlasHeight = 512) {
  const root = mkdtempSync(join(tmpdir(), 'be-package-test-'));
  const stage = join(root, 'stage');
  mkdirSync(stage);
  const atlas = Buffer.alloc(12 + 512 * atlasHeight * 4);
  atlas.write('BTX1', 0, 'latin1');
  atlas.writeUInt32LE(512, 4);
  atlas.writeUInt32LE(atlasHeight, 8);
  writeFileSync(join(stage, 'atlas.betex'), atlas);
  writeFileSync(join(stage, 'main.scene'), JSON.stringify({format: 'be.scene/1', nodes: [{}]}));
  writeFileSync(join(stage, 'gameplay.js'), gameplay);
  const exportOptions = {
    platform: 'wechat', backend: 'auto', appid: wxId, title: 'Profile Game',
    width: 1920, height: 1080, post: null, ...extra
  };
  writeFileSync(join(stage, 'export.json'), JSON.stringify(exportOptions));
  const out = join(root, 'out');
  mkdirSync(out);
  return {root, stage, out, exportOptions};
}

test('assemble and inspect carry per-platform packaging and ui policy', () => {
  const fixture = stageDir({
    orientation: 'portrait',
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
    }
  });
  try {
    const summary = assemble(fixture.stage, fixture.out);
    assert.equal(summary.platform, 'wechat');
    assert.equal(summary.backend, 'auto');
    assert.equal(summary.localOnly, false);
    assert.equal(summary.hdLayers, 0);
    const project = JSON.parse(readFileSync(join(fixture.out, 'project.config.json'), 'utf8'));
    assert.deepEqual(project, {
      projectname: 'Profile Game',
      setting: {es6: true, enhance: true, minified: true},
      compileType: 'game',
      libVersion: '3.8.10',
      appid: wxId
    });
    const game = JSON.parse(readFileSync(join(fixture.out, 'game.json'), 'utf8'));
    assert.deepEqual(game, {
      deviceOrientation: 'portrait',
      showStatusBar: true,
      resizable: false,
      networkTimeout: {request: 10000, downloadFile: 20000}
    });
    const entry = readFileSync(join(fixture.out, 'game.js'), 'utf8');
    assert.match(entry, /"ui":\{"input":"touch","touch":\{"tap":true,"drag":false,"menu":true,"choice":"off","zones":\[\{"key":"K","x":0\.7,"y":0\.7,"w":0\.15,"h":0\.2,"label":"返回"\}\]\}\}/);
    assert.doesNotMatch(entry, /"hd":/);
    assert.doesNotMatch(entry, /"backend":"webgpu"/);
    assert.deepEqual(readFileSync(join(fixture.out,'hd-residency.js')),readFileSync(new URL('../runtime/hd-residency.js',import.meta.url)));
    assert.deepEqual(inspect(fixture.out, 'wechat'), summary);
    assert.throws(() => inspect(fixture.out, 'douyin'), /host/);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('douyin export inspects with default non-wechat project settings', () => {
  const fixture = stageDir({platform: 'douyin', backend: 'webgpu', appid: 'ttABCDEFGHIJKLMNOPQRSTUVWX'});
  try {
    const summary = assemble(fixture.stage, fixture.out);
    assert.equal(summary.platform, 'douyin');
    assert.equal(summary.backend, 'webgpu');
    assert.deepEqual(inspect(fixture.out, 'douyin'), summary);
    assert.throws(() => inspect(fixture.out, 'wechat'), /host/);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('minimal export without ui keeps the original entry config shape', () => {
  const fixture = stageDir();
  try {
    assemble(fixture.stage, fixture.out);
    const entry = readFileSync(join(fixture.out, 'game.js'), 'utf8');
    assert.doesNotMatch(entry, /"ui":/);
    assert.doesNotMatch(entry, /"hd":/);
    assert.match(entry, /^const config=\{"width":1920,"height":1080,"backend":"auto".*\};$/m);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('auto subpackages split oversized main package and rewrite paths/boot', () => {
  const fixture = stageDir({subpackages: {mode: 'auto', mainLimitMB: 1, packageLimitMB: 2}});
  try {
    const summary = assemble(fixture.stage, fixture.out);
    assert.equal(summary.subpackages, 1);
    assert(summary.mainBytes < 1024 * 1024);
    const game = JSON.parse(readFileSync(join(fixture.out, 'game.json'), 'utf8'));
    assert.deepEqual(game.subpackages, [{name: 'pkg1', root: 'pkg1/'}]);
    const entry = readFileSync(join(fixture.out, 'game.js'), 'utf8');
    assert.match(entry, /function createLoader\(names\)/);
    assert.match(entry, /loadSubpackage\(\{name:name,success:/);
    assert.match(entry, /attempts<2/);
    assert.match(entry, /showLoading\(\{title:'加载中',mask:true\}\)/);
    assert.match(entry, /Promise\.all\(\["pkg1"\]\.map\(function\(name\)\{ return loader\.load\(name\); \}\)\)/);
    assert.match(entry, /require\('\.\/gameplay\.js'\)/);
    assert.equal(existsSync(join(fixture.out, 'gameplay.js')), true);
    assert.equal(existsSync(join(fixture.out, 'pkg1', 'gameplay.js')), false);
    assert.equal(existsSync(join(fixture.out, 'assets', 'sprites.png')), true);
    assert.equal(existsSync(join(fixture.out, 'pkg1', 'assets', 'sprites.bin')), true);
    const line = entry.match(/^const config=(.+);$/m);
    const config = JSON.parse(line[1]);
    assert.equal(config.atlas, 'assets/sprites.png');
    assert.equal(config.atlasBytes, 'pkg1/assets/sprites.bin');
    assert.deepEqual(config.subpackages, {core: ['pkg1'], loading: 'lazy', prefetch: true});
    assert.deepEqual(inspect(fixture.out, 'wechat'), summary);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('subpackage planner honors package limit, package count and mode off', () => {
  {
    const fixture = stageDir({subpackages: {mode: 'auto', mainLimitMB: 0.6, packageLimitMB: 2, maxPackages: 2}});
    writeFileSync(join(fixture.stage, 'gameplay.js'), gameplay + '\n//' + 'x'.repeat(1700000) + '\n');
    try {
      const summary = assemble(fixture.stage, fixture.out);
      assert.equal(summary.subpackages, 2);
      assert(summary.mainBytes < 0.6 * 1024 * 1024);
      const game = JSON.parse(readFileSync(join(fixture.out, 'game.json'), 'utf8'));
      assert.deepEqual(game.subpackages.map(p => p.name), ['pkg1', 'pkg2']);
      const entry = readFileSync(join(fixture.out, 'game.js'), 'utf8');
      assert.match(entry, /createLoader\(\["pkg1","pkg2"\]\)/);
      assert.match(entry, /require\('\.\/pkg1\/gameplay\.js'\)/);
      const config = JSON.parse(entry.match(/^const config=(.+);$/m)[1]);
      assert.equal(config.atlas, 'assets/sprites.png');
      assert.equal(config.atlasBytes, 'pkg2/assets/sprites.bin');
      assert.deepEqual(config.subpackages.core, ['pkg1', 'pkg2']);
      assert.equal(existsSync(join(fixture.out, 'pkg2', 'assets', 'sprites.bin')), true);
      assert.equal(existsSync(join(fixture.out, 'pkg1', 'gameplay.js')), true);
      assert.deepEqual(inspect(fixture.out, 'wechat'), summary);
    } finally {
      rmSync(fixture.root, {recursive: true, force: true});
    }
  }
  {
    const fixture = stageDir({subpackages: {mode: 'off', mainLimitMB: 1}});
    try {
      assert.throws(() => assemble(fixture.stage, fixture.out), /main package .* exceeds limit/);
      assert.deepEqual(readdirSync(fixture.out), []);
    } finally {
      rmSync(fixture.root, {recursive: true, force: true});
    }
  }
  {
    const fixture = stageDir({subpackages: {mode: 'auto', mainLimitMB: 0.5, totalLimitMB: 0.8, packageLimitMB: 0.5}});
    try {
      assert.throws(() => assemble(fixture.stage, fixture.out), /total package .* exceeds/);
      assert.deepEqual(readdirSync(fixture.out), []);
    } finally {
      rmSync(fixture.root, {recursive: true, force: true});
    }
  }
  {
    const fixture = stageDir({subpackages: {mode: 'auto', mainLimitMB: 0.5, packageLimitMB: 0.5}});
    try {
      assert.throws(() => assemble(fixture.stage, fixture.out), /exceeds subpackage limit/);
      assert.deepEqual(readdirSync(fixture.out), []);
    } finally {
      rmSync(fixture.root, {recursive: true, force: true});
    }
  }
});

test('generated boot loader retries, reports progress, hides once and falls back when loadSubpackage is missing', async () => {
  const fixture = stageDir({backend: 'webgl2', subpackages: {mode: 'auto', mainLimitMB: 0.6, packageLimitMB: 2, maxPackages: 2}});
  writeFileSync(join(fixture.stage, 'gameplay.js'), gameplay + '\n//' + 'y'.repeat(1700000) + '\n');
  try {
    assemble(fixture.stage, fixture.out);
    const entry = readFileSync(join(fixture.out, 'game.js'), 'utf8');
    const attempts = [], loading = [], hidden = [], modals = [], required = [], starts = [];
    const wx = {
      showLoading: option => loading.push(option),
      hideLoading: () => hidden.push(1),
      showModal: option => modals.push(option),
      loadSubpackage({name, success, fail}) {
        attempts.push(name);
        if (name === 'pkg1' && attempts.filter(x => x === 'pkg1').length === 1) fail({errMsg: 'network'});
        else success();
      }
    };
    const requireStub = id => {
      required.push(id);
      if (/^\.\/(?:pkg[1-9][0-9]?\/)?gameplay\.js$/.test(id)) return () => ({game: true});
      if (id === './webgl2.js') return {createWebGL2() { return {limit: 4096}; }};
      if (id === './runtime.js') return {start: (api, game, config, fallback, loader) => {
        starts.push({api, game, config, fallback, loader});
        return Promise.resolve({session: true});
      }};
      throw Error('unexpected require ' + id);
    };
    const context = {require: requireStub, wx, console, console, Promise, setTimeout, clearTimeout, GameGlobal: {}};
    vm.runInNewContext(entry, context);
    for (let i = 0; i < 4; i++) await new Promise(resolve => setTimeout(resolve, 0));
    assert.equal(loading.length, 1);
    assert.deepEqual({...loading[0]}, {title: '加载中', mask: true});
    assert.deepEqual(attempts, ['pkg1', 'pkg1', 'pkg2']);
    assert.equal(modals.length, 0);
    assert.deepEqual(context.GameGlobal.BlackEngine, {session: true});
    assert.equal(starts.length, 1);
    const loader = starts[0].loader;
    assert.deepEqual([...loader.packages], ['pkg1', 'pkg2']);
    assert.deepEqual([...loader.loaded()], ['pkg1', 'pkg2']);
    assert.equal(loader.isLoaded('pkg1'), true);
    assert.equal(hidden.length, 0);
    loader.hide(); loader.hide();
    assert.equal(hidden.length, 1);
    assert.match(required.join(' '), /pkg1\/gameplay\.js/);
    await assert.rejects(loader.load('pkgX'), /Unknown subpackage/);

    const legacy = {showLoading: wx.showLoading, hideLoading: wx.hideLoading, unknown: true};
    let legacyStarts = 0;
    const legacyContext = {require: id => id === './runtime.js'
      ? {start: () => { legacyStarts++; return Promise.resolve({legacy: true}); }}
      : requireStub(id), wx: legacy, console, Promise, setTimeout, clearTimeout, GameGlobal: {}};
    vm.runInNewContext(entry, legacyContext);
    for (let i = 0; i < 4; i++) await new Promise(resolve => setTimeout(resolve, 0));
    assert.equal(legacyStarts, 1);
    assert.deepEqual(legacyContext.GameGlobal.BlackEngine, {legacy: true});
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('assemble rejects invalid policy before publishing and honors hd=false', () => {
  const bad = stageDir({ui: {touch: {zones: [{key: 'K', x: 0.9, y: 0, w: 0.2, h: 1}]}}});
  try {
    assert.throws(() => assemble(bad.stage, bad.out), /touch zone 0 rect/);
    assert.deepEqual(readdirSync(bad.out), []);
  } finally {
    rmSync(bad.root, {recursive: true, force: true});
  }
  const disabled = stageDir({hd: false});
  try {
    mkdirSync(join(disabled.stage, 'hd'));
    assert.throws(() => assemble(disabled.stage, disabled.out), /HD layer pack conflicts/);
  } finally {
    rmSync(disabled.root, {recursive: true, force: true});
  }
  const douyinBad = stageDir({platform: 'douyin', appid: 'ttABCDEFGHIJKLMNOPQRSTUVWX', projectConfig: {setting: {es6: false}}});
  try {
    assert.throws(() => assemble(douyinBad.stage, douyinBad.out), /projectConfig.*wechat/);
    assert.deepEqual(readdirSync(douyinBad.out), []);
  } finally {
    rmSync(douyinBad.root, {recursive: true, force: true});
  }
});

test('remote CDN assets move out of package budget and publish upload files', () => {
  const fixture = stageDir({
    remote: {baseUrl: 'https://cdn.example.com/game/'},
    subpackages: {mode: 'auto', independent: true, loading: 'lazy', prefetch: true}
  });
  try {
    const summary = assemble(fixture.stage, fixture.out);
    assert.equal(summary.independent, true);
    assert.equal(summary.subpackages, 0);
    assert(summary.remoteBytes > 1024 * 1024);
    assert(summary.bytes < 1024 * 1024);
    assert.equal(existsSync(join(fixture.out, 'remote', 'assets', 'sprites.png')), true);
    assert.equal(existsSync(join(fixture.out, 'remote', 'assets', 'sprites.bin')), true);
    assert.equal(existsSync(join(fixture.out, 'remote', 'manifest.json')), true);
    assert.equal(existsSync(join(fixture.out, 'indep', 'game.js')), true);
    assert.equal(existsSync(join(fixture.out, 'indep', 'assets', 'sprites.png')), false);
    assert.equal(existsSync(join(fixture.out, 'indep', 'assets', 'main.scene.json')), true);
    const project = JSON.parse(readFileSync(join(fixture.out, 'project.config.json'), 'utf8'));
    assert.deepEqual(project.packOptions, {ignore: [{type: 'folder', value: 'remote'}]});
    const game = JSON.parse(readFileSync(join(fixture.out, 'game.json'), 'utf8'));
    assert.deepEqual(game.subpackages, [{name: 'indep', root: 'indep/', independent: true}]);
    const entry = readFileSync(join(fixture.out, 'game.js'), 'utf8');
    const config = JSON.parse(entry.match(/^const config=(.+);$/m)[1]);
    assert.equal(config.atlas, 'remote/assets/sprites.png');
    assert.equal(config.atlasBytes, 'remote/assets/sprites.bin');
    assert.deepEqual(config.remote, {
      baseUrl: 'https://cdn.example.com/game', cache: true, assets: ['atlas', 'audio', 'hd'], manifest: true
    });
    assert.equal(config.subpackages, undefined);
    const indep = readFileSync(join(fixture.out, 'indep', 'game.js'), 'utf8');
    const indepConfig = JSON.parse(indep.match(/^const config=(.+);$/m)[1]);
    assert.equal(indepConfig.atlas, 'remote/assets/sprites.png');
    assert.equal(indepConfig.subpackages, undefined);
    assert.deepEqual(inspect(fixture.out, 'wechat'), summary);
    // Any drift between the independent copy and main package is rejected.
    const target = join(fixture.out, 'indep', 'gameplay.js');
    const original = readFileSync(target);
    writeFileSync(target, Buffer.concat([original, Buffer.from('\n')]));
    assert.throws(() => inspect(fixture.out, 'wechat'), /Independent resource drift|Independent gameplay drift/);
    writeFileSync(target, original);
    // Remote staging files must match the local atlas pair.
    const remote = join(fixture.out, 'remote', 'assets', 'sprites.bin');
    const bin = readFileSync(remote);
    const originalBin = Buffer.from(bin);
    bin[0] ^= 0xff;
    writeFileSync(remote, bin);
    assert.throws(() => inspect(fixture.out, 'wechat'), /RGBA atlas mismatch/);
    writeFileSync(remote, bin.subarray(0,1)); // now mismatch manifest size/hash (atlas also fails)
    const manifestPath=join(fixture.out,'remote','manifest.json');
    const originalManifest=readFileSync(manifestPath);
    const manifest=JSON.parse(originalManifest.toString('utf8'));
    manifest.version='0'.repeat(64);
    writeFileSync(manifestPath,JSON.stringify(manifest));
    writeFileSync(remote,originalBin);
    assert.throws(() => inspect(fixture.out, 'wechat'), /Remote manifest does not match/);
    writeFileSync(manifestPath,originalManifest);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('remote-only main over 4 MiB still moves local gameplay into a subpackage', () => {
  const fixture = stageDir({remote: {baseUrl: 'https://cdn.example.com/game'}});
  writeFileSync(join(fixture.stage, 'gameplay.js'), gameplay + '\n//' + 'z'.repeat(4_130_000));
  try {
    const summary = assemble(fixture.stage, fixture.out);
    assert.equal(summary.subpackages, 1);
    assert(summary.mainBytes < 4 * 1024 * 1024);
    assert.equal(existsSync(join(fixture.out, 'pkg1', 'gameplay.js')), true);
    assert.equal(existsSync(join(fixture.out, 'remote', 'assets', 'sprites.png')), true);
    assert.deepEqual(inspect(fixture.out, 'wechat'), summary);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('devServer forces loopback CDN base and disables remote cache', () => {
  const fixture = stageDir({
    remote: {baseUrl: 'https://cdn.example.com/game/'},
    devServer: {enabled: true, port: 17901},
    subpackages: {mode: 'auto', independent: true, loading: 'lazy', prefetch: true}
  });
  try {
    const summary = assemble(fixture.stage, fixture.out);
    assert.equal(summary.independent, true);
    const entry = readFileSync(join(fixture.out, 'game.js'), 'utf8');
    const config = JSON.parse(entry.match(/^const config=(.+);$/m)[1]);
    assert.deepEqual(config.remote, {
      baseUrl: 'http://127.0.0.1:17901', cache: false, assets: ['atlas', 'audio', 'hd'], manifest: true
    });
    const indep = readFileSync(join(fixture.out, 'indep', 'game.js'), 'utf8');
    const indepConfig = JSON.parse(indep.match(/^const config=(.+);$/m)[1]);
    assert.deepEqual(indepConfig.remote, config.remote);
    assert.deepEqual(inspect(fixture.out, 'wechat'), summary);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
  const missing = stageDir({devServer: true});
  try {
    assert.throws(() => assemble(missing.stage, missing.out), /devServer requires remote/);
    assert.deepEqual(readdirSync(missing.out), []);
  } finally {
    rmSync(missing.root, {recursive: true, force: true});
  }
  const bad = stageDir({devServer: {port: 70000}});
  try {
    assert.throws(() => assemble(bad.stage, bad.out), /devServer/);
    assert.deepEqual(readdirSync(bad.out), []);
  } finally {
    rmSync(bad.root, {recursive: true, force: true});
  }
});

test('independent subpackage rejects local payloads over the 4 MiB cap without publishing', () => {
  const fixture = stageDir({subpackages: {mode: 'auto', independent: true, mainLimitMB: 1, packageLimitMB: 4}});
  writeFileSync(join(fixture.stage, 'gameplay.js'), gameplay + '\n//' + 'z'.repeat(3.2 * 1024 * 1024) + '\n');
  try {
    assert.throws(() => assemble(fixture.stage, fixture.out), /independent package .* exceeds .* limit/);
    assert.deepEqual(readdirSync(fixture.out), []);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('explicit blackengine asset plan overrides FFD placement', () => {
  const fixture = stageDir();
  try {
    // Derive exact movable lengths from the same owned baseline export; placement assertions stay unchanged.
    const baseline = join(fixture.root, 'baseline'); mkdirSync(baseline);
    assemble(fixture.stage, baseline);
    const lengths = {gameplay: readFileSync(join(baseline, 'gameplay.js')).length,
      atlas: readFileSync(join(baseline, 'assets/sprites.png')).length,
      atlasBytes: readFileSync(join(baseline, 'assets/sprites.bin')).length};
    const asset = (address, bundle, pkg, kind = 'core') => ({address, bundle, package: pkg, kind, size: lengths[address], streamOrder: 0});
    const assetPlan = {
      ok: true, format: 'blackengine.assetplan/1', mainBytes: lengths.gameplay, localBytes: lengths.gameplay + lengths.atlas + lengths.atlasBytes, remoteBytes: 0,
      packages: 2, streamOrder: [],
      bundles: [
        {name: 'core_boot', package: 'main', kind: 'core', size: lengths.gameplay, assets: ['gameplay'], deps: []},
        {name: 'tex_a', package: 'pkg1', kind: 'core', size: lengths.atlas, assets: ['atlas'], deps: []},
        {name: 'tex_b', package: 'pkg2', kind: 'core', size: lengths.atlasBytes, assets: ['atlasBytes'], deps: []},
      ],
      assets: [
        asset('gameplay', 'core_boot', 'main'),
        asset('atlas', 'tex_a', 'pkg1'),
        asset('atlasBytes', 'tex_b', 'pkg2'),
      ],
    };
    fixture.exportOptions.assetPlan = assetPlan;
    writeFileSync(join(fixture.stage, 'export.json'), JSON.stringify(fixture.exportOptions));
    const summary = assemble(fixture.stage, fixture.out);
    assert.equal(summary.subpackages, 2);
    const game = JSON.parse(readFileSync(join(fixture.out, 'game.json'), 'utf8'));
    assert.deepEqual(game.subpackages, [{name: 'pkg1', root: 'pkg1/'}, {name: 'pkg2', root: 'pkg2/'}]);
    const entry = readFileSync(join(fixture.out, 'game.js'), 'utf8');
    const config = JSON.parse(entry.match(/^const config=(.+);$/m)[1]);
    assert.equal(config.atlas, 'pkg1/assets/sprites.png');
    assert.equal(config.atlasBytes, 'pkg2/assets/sprites.bin');
    assert.equal(existsSync(join(fixture.out, 'gameplay.js')), true);
    assert.equal(existsSync(join(fixture.out, 'pkg1', 'assets', 'sprites.png')), true);
    assert.equal(existsSync(join(fixture.out, 'pkg2', 'assets', 'sprites.bin')), true);
    assert.deepEqual(inspect(fixture.out, 'wechat'), summary);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('assemble --write-plan emits a reusable asset plan matching the export', () => {
  const fixture = stageDir({remote: {baseUrl: 'https://cdn.example.com/plan/', assets: ['atlas']}});
  try {
    const planPath = join(fixture.root, 'asset-plan.json');
    const writeWithPlan = (stage, out, extra = {}, planOut = planPath) => {
      const opts = {...fixture.exportOptions, ...extra};
      writeFileSync(join(stage, 'export.json'), JSON.stringify(opts));
      return assemble(stage, out, {writePlan: planOut});
    };
    const first = writeWithPlan(fixture.stage, fixture.out);
    const plan = JSON.parse(readFileSync(planPath, 'utf8'));
    assert.equal(plan.format, 'blackengine.assetplan/1');
    assert.equal(plan.assets.find(a => a.address === 'atlas').package, 'remote');
    assert.equal(plan.assets.find(a => a.address === 'atlasBytes').package, 'remote');
    const out2 = join(fixture.root, 'out2'); mkdirSync(out2);
    const second = writeWithPlan(fixture.stage, out2, {assetPlan: plan}, join(fixture.root, 'asset-plan-2.json'));
    assert.equal(second.sha256, first.sha256);
    assert.equal(second.bytes, first.bytes);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});


test('exact full exporter refuses stale written-plan bytes before publishing files',()=>{
  const fixture=stageDir({backend:'webgpu'});
  const asset=(address,bundle,pkg)=>({address,bundle,package:pkg,kind:'core',size:10,streamOrder:0});
  const stale={ok:true,format:'blackengine.assetplan/1',mainBytes:30,localBytes:30,remoteBytes:0,packages:1,streamOrder:[],
    bundles:[{name:'core_boot',package:'main',kind:'core',size:30,assets:['atlas','atlasBytes','gameplay'],deps:[]}],
    assets:[asset('atlas','core_boot','main'),asset('atlasBytes','core_boot','main'),asset('gameplay','core_boot','main')]};
  fixture.exportOptions.assetPlan=stale;
  writeFileSync(join(fixture.stage,'export.json'),JSON.stringify(fixture.exportOptions));
  const planOut=join(fixture.root,'should-not-exist.json');
  try {
    assert.throws(()=>assemble(fixture.stage,fixture.out,{writePlan:planOut}),/asset plan resource size mismatch/i);
    assert.deepEqual(readdirSync(fixture.out),[]);assert.equal(existsSync(planOut),false);
  } finally {rmSync(fixture.root,{recursive:true,force:true});}
});

function tinyHdPng(color) {
  const chunk=(tag,data)=>{
    const b=Buffer.alloc(12+data.length);b.writeUInt32BE(data.length,0);b.write(tag,4,'latin1');data.copy(b,8);
    b.writeUInt32BE(crc32(b.subarray(4,8+data.length))>>>0,8+data.length);return b;
  };
  const ihdr=Buffer.alloc(13);ihdr.writeUInt32BE(16,0);ihdr.writeUInt32BE(8,4);ihdr[8]=8;ihdr[9]=6;
  const raw=Buffer.alloc((1+16*4)*8);
  for(let y=0;y<8;y++)for(let x=0;x<16;x++) {
    const at=y*(1+16*4)+1+x*4;raw[at]=color;raw[at+3]=255;
  }
  return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',ihdr),chunk('IDAT',deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]);
}

test('HD resident capacity exports exact primary and independent config without changing remote archives',()=>{
  const profile=resolveProfile(JSON.stringify({wechat:{appid:wxId,backend:'webgl2',hdResidentLayers:2,
    subpackages:{independent:true},remote:{baseUrl:'https://cdn.example.invalid/game',assets:['hd'],bundle:true}}}),
    'wechat',{title:'Profile Game',width:1920,height:1080});
  const fixture=stageDir({backend:profile.backend,hdResidentLayers:profile.hdResidentLayers,
    subpackages:profile.subpackages,remote:profile.remote});
  try {
    const hd=join(fixture.stage,'hd');mkdirSync(hd);
    const names=['0.png','1.png','2.png'];
    writeFileSync(join(hd,'manifest.json'),JSON.stringify({format:'be.hdmini/1',width:16,height:8,layers:3,files:names}));
    names.forEach((name,i)=>writeFileSync(join(hd,name),tinyHdPng(20+i)));
    const summary=assemble(fixture.stage,fixture.out);
    assert.deepEqual(inspect(fixture.out,'wechat'),summary);assert.equal(summary.hdLayers,3);assert.equal(summary.independent,true);
    const configAt=(dir,entry='game.js')=>JSON.parse(readFileSync(join(dir,entry),'utf8').match(/^const config=(.+);$/m)[1]);
    const wanted={width:16,height:8,files:names.map(name=>'remote/assets/hd/'+name),residentLayers:2};
    assert.deepEqual(configAt(fixture.out).hd,wanted);assert.deepEqual(configAt(fixture.out,'indep/game.js').hd,wanted);
    const readRemote=dir=>new Map(['manifest.json','bundles/remote_hd.assetbundle'].map(name=>[name,readFileSync(join(dir,'remote',name))]));
    const actual=readRemote(fixture.out);
    const update=join(fixture.root,'update');mkdirSync(update);
    assemble(fixture.stage,update,{assetsOnly:true});
    assert.deepEqual(readRemote(update),actual);assert.equal(existsSync(join(update,'game.js')),false);
    const baseline=join(fixture.root,'baseline-dir');mkdirSync(baseline);
    const {hdResidentLayers,...defaultOptions}=fixture.exportOptions;
    writeFileSync(join(fixture.stage,'export.json'),JSON.stringify(defaultOptions));
    assemble(fixture.stage,baseline);
    assert.deepEqual(readRemote(baseline),actual);
    assert.equal(Object.hasOwn(configAt(baseline).hd,'residentLayers'),false);
    assert.equal(Object.hasOwn(configAt(baseline,'indep/game.js').hd,'residentLayers'),false);
    const entry=join(fixture.out,'game.js'),original=readFileSync(entry,'utf8');
    writeFileSync(entry,original.replace('"residentLayers":2','"residentLayers":4'));
    assert.throws(()=>inspect(fixture.out,'wechat'),/Invalid HD resident layer capacity/);
    writeFileSync(entry,original);
    const ind=join(fixture.out,'indep/game.js'),originalInd=readFileSync(ind,'utf8');
    writeFileSync(ind,originalInd.replace('"residentLayers":2','"residentLayers":1'));
    assert.throws(()=>inspect(fixture.out,'wechat'),/Independent entry does not match/);
    writeFileSync(ind,originalInd);assert.deepEqual(inspect(fixture.out,'wechat'),summary);
    for(const options of [{hdResidentLayers:4},{hdResidentLayers:0},{hdResidentLayers:null},{backend:'auto'},{backend:'metal'},{hd:false}]){
      const invalid=join(fixture.root,'invalid-'+Object.keys(options)[0]+'-'+String(Object.values(options)[0]));mkdirSync(invalid);
      writeFileSync(join(fixture.stage,'export.json'),JSON.stringify({...fixture.exportOptions,...options}));
      assert.throws(()=>assemble(fixture.stage,invalid),/hdResidentLayers/);
      assert.deepEqual(readdirSync(invalid),[]);
    }
    rmSync(hd,{recursive:true});
    const missing=join(fixture.root,'missing');mkdirSync(missing);
    writeFileSync(join(fixture.stage,'export.json'),JSON.stringify(fixture.exportOptions));
    assert.throws(()=>assemble(fixture.stage,missing),/hdResidentLayers requires cooked HD/);
    assert.deepEqual(readdirSync(missing),[]);
  } finally { rmSync(fixture.root,{recursive:true,force:true}); }
});
