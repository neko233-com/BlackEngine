import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync, existsSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {assemble, inspect} from '../package.mjs';

const wxId = 'wx0123456789abcdef';
const gameplay = `function createBlackEngineGame(){return function(){return {
_BEGameInit(){},_BEGameCreate(){return 1;},_BEGameFrame(){return 1;},
_BEGameSprites(){return 1;},_BEGameDestroy(){},_malloc(){return 0;},_free(){},HEAPF32:[]
};};}`;

function stageDir(extra = {}) {
  const root = mkdtempSync(join(tmpdir(), 'be-package-test-'));
  const stage = join(root, 'stage');
  mkdirSync(stage);
  const atlas = Buffer.alloc(12 + 512 * 512 * 4);
  atlas.write('BTX1', 0, 'latin1');
  atlas.writeUInt32LE(512, 4);
  atlas.writeUInt32LE(512, 8);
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
    assert.deepEqual(inspect(fixture.out, 'wechat'), summary);
    assert.throws(() => inspect(fixture.out, 'douyin'), /host/);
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
    assert.match(entry, /loadSubpackage\(\{name,success:resolve,fail:reject\}\)/);
    assert.match(entry, /\.then\(\(\)=>loadPackage\('pkg1'\)\)/);
    assert.match(entry, /require\('\.\/pkg1\/gameplay\.js'\)/);
    assert.equal(existsSync(join(fixture.out, 'gameplay.js')), false);
    assert.equal(existsSync(join(fixture.out, 'pkg1', 'gameplay.js')), true);
    assert.equal(existsSync(join(fixture.out, 'pkg1', 'assets', 'sprites.png')), true);
    assert.equal(existsSync(join(fixture.out, 'pkg1', 'assets', 'sprites.bin')), true);
    assert.equal(existsSync(join(fixture.out, 'assets', 'sprites.png')), false);
    const line = entry.match(/^const config=(.+);$/m);
    const config = JSON.parse(line[1]);
    assert.equal(config.atlas, 'pkg1/assets/sprites.png');
    assert.equal(config.atlasBytes, 'pkg1/assets/sprites.bin');
    assert.deepEqual(inspect(fixture.out, 'wechat'), summary);
  } finally {
    rmSync(fixture.root, {recursive: true, force: true});
  }
});

test('subpackage planner honors package limit, package count and mode off', () => {
  {
    const fixture = stageDir({subpackages: {mode: 'auto', mainLimitMB: 1, packageLimitMB: 1, maxPackages: 2}});
    try {
      const summary = assemble(fixture.stage, fixture.out);
      assert.equal(summary.subpackages, 2);
      const game = JSON.parse(readFileSync(join(fixture.out, 'game.json'), 'utf8'));
      assert.deepEqual(game.subpackages.map(p => p.name), ['pkg1', 'pkg2']);
      const entry = readFileSync(join(fixture.out, 'game.js'), 'utf8');
      assert.match(entry, /loadPackage\('pkg1'\)[\s\S]*loadPackage\('pkg2'\)/);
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