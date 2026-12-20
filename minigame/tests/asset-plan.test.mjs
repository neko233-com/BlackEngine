import test from 'node:test';
import assert from 'node:assert/strict';
import {buildAssetPlan, buildSmartPlan, parseAssetPlan, placementFor, wechatSubpackages, streamSchedule} from '../asset-plan.mjs';

const bundle = (name, pkg, assets, kind = 'dlc', deps = [], size = 10) => ({name, package: pkg, kind, size, assets, deps});
const asset = (address, b, pkg, kind = 'dlc', size = 10, streamOrder = 0) => ({address, bundle: b, package: pkg, kind, size, streamOrder});
function fixture() {
  const bundles = [
    bundle('core_boot', 'main', ['atlas', 'atlasBytes', 'gameplay'], 'core', [], 30),
    bundle('audio_main', 'pkg1', ['audio/1'], 'dlc', [], 10),
    bundle('hd_set', 'pkg2', ['hd/0'], 'dlc', [], 10),
    bundle('stream_world', 'pkg2', ['stream/one', 'stream/two'], 'stream', [], 20),
    bundle('cdn_audio', 'remote', ['audio/2'], 'remote', [], 15),
  ];
  const assets = [
    asset('atlas', 'core_boot', 'main', 'core'), asset('atlasBytes', 'core_boot', 'main', 'core'),
    asset('gameplay', 'core_boot', 'main', 'core'), asset('audio/1', 'audio_main', 'pkg1'),
    asset('hd/0', 'hd_set', 'pkg2'), asset('audio/2', 'cdn_audio', 'remote', 'remote', 15),
    asset('stream/two', 'stream_world', 'pkg2', 'stream', 10, 1),
    asset('stream/one', 'stream_world', 'pkg2', 'stream', 10, 2),
  ];
  return {
    ok: true, format: 'blackengine.assetplan/1', mainBytes: 30, localBytes: 70, remoteBytes: 15,
    packages: 3, streamOrder: ['stream/two', 'stream/one'], bundles, assets,
  };
}

test('asset plan parses and emits exporter placement/subpackages/stream schedule', () => {
  const plan = fixture();
  const parsed = parseAssetPlan(JSON.stringify(plan));
  assert.equal(parsed.assets.size, 8);
  const entries = [
    {key: 'atlas', path: 'assets/sprites.png', movable: true},
    {key: 'atlasBytes', path: 'assets/sprites.bin', movable: true},
    {key: 'gameplay', path: 'gameplay.js', movable: true},
    {key: 'audio:1', path: 'assets/1.wav', movable: true},
    {key: 'audio:2', path: 'assets/2.wav', movable: true},
    {key: 'hd:0', path: 'assets/hd/0.png', movable: true},
    {key: 'scene', path: 'assets/main.scene.json', movable: false},
  ];
  const placed = placementFor(parsed, entries, new Set(['audio:2']));
  assert.deepEqual(placed.packages, ['pkg1', 'pkg2']);
  assert.deepEqual(placed.corePackages, []);
  assert.equal(placed.placement.atlas, 'assets/sprites.png');
  assert.equal(placed.placement['audio:1'], 'pkg1/assets/1.wav');
  assert.equal(placed.placement['hd:0'], 'pkg2/assets/hd/0.png');
  assert.deepEqual(wechatSubpackages(parsed), [
    {name: 'pkg1', root: 'pkg1/'}, {name: 'pkg2', root: 'pkg2/'},
  ]);
  assert.deepEqual(streamSchedule(parsed), [
    {address: 'stream/two', bundle: 'stream_world', package: 'pkg2', size: 10, order: 1},
    {address: 'stream/one', bundle: 'stream_world', package: 'pkg2', size: 10, order: 2},
  ]);
});

test('asset plan rejects malformed, misbound and conflicting inputs', () => {
  const badFormat = {...fixture(), format: 'other'};
  assert.throws(() => parseAssetPlan(badFormat), /Invalid asset plan header/);
  const badPkg = fixture();
  badPkg.assets[3].package = 'pkg2';
  assert.throws(() => parseAssetPlan(badPkg), /Invalid asset plan asset/);
  const badStream = fixture();
  badStream.assets[6].streamOrder = 2;
  assert.throws(() => parseAssetPlan(badStream), /stream order mismatch/);
  const entries = [
    {key: 'atlas', path: 'assets/sprites.png', movable: true},
    {key: 'audio:1', path: 'assets/1.wav', movable: true},
  ];
  const missing = fixture();
  missing.assets = missing.assets.filter(a => a.address !== 'audio/1');
  for (const b of missing.bundles) b.assets = b.assets.filter(a => a !== 'audio/1');
  assert.throws(() => placementFor(missing, entries), /missing movable resource/);
  assert.throws(() => placementFor(fixture(), entries, new Set(['audio:1'])), /conflicts with remote config/);
  assert.throws(() => placementFor(fixture(), [
    {key: 'audio:2', path: 'assets/2.wav', movable: true},
  ], new Set()), /places resource in remote/);
});
test('buildAssetPlan mirrors exporter placement and round-trips', () => {
  const entries = [
    {key: 'atlas', path: 'assets/sprites.png', size: 20, movable: true},
    {key: 'atlasBytes', path: 'assets/sprites.bin', size: 30, movable: true},
    {key: 'gameplay', path: 'gameplay.js', size: 40, movable: true},
    {key: 'audio:1', path: 'assets/1.wav', size: 10, movable: true},
    {key: 'audio:2', path: 'assets/2.wav', size: 15, movable: true},
    {key: 'scene', path: 'assets/main.scene.json', size: 5, movable: false},
  ];
  const remote = new Set(['audio:2']);
  const placement = {'audio:1': 'pkg1/assets/1.wav'};
  const plan = buildAssetPlan(entries, remote, placement);
  const parsed = parseAssetPlan(plan);
  assert.equal(parsed.assets.size, 5);
  assert.equal(parsed.bundles.size, 3);
  assert.equal(plan.mainBytes, 90);
  assert.equal(plan.remoteBytes, 15);
  assert.equal(plan.localBytes, 100);
  assert.equal(plan.packages, 1);
  const placed = placementFor(parsed, entries, remote);
  assert.deepEqual(placed.placement, {...placement, atlas: 'assets/sprites.png', atlasBytes: 'assets/sprites.bin', gameplay: 'gameplay.js'});
  assert.deepEqual(placed.packages, ['pkg1']);
  assert.deepEqual(placed.corePackages, []);
  const independent = buildAssetPlan(entries, remote, {}, {independent: true});
  assert.equal(independent.assets.filter(a => a.package === 'indep').length, 4);
  assert.equal(independent.packages, 1);
});

test('buildSmartPlan generates dependency-aware packages from asset graph', () => {
  const entries = [
    {key: 'atlas', path: 'assets/sprites.png', size: 20, movable: true},
    {key: 'atlasBytes', path: 'assets/sprites.bin', size: 30, movable: true},
    {key: 'gameplay', path: 'gameplay.js', size: 40, movable: true},
    {key: 'audio:1', path: 'assets/1.wav', size: 50, movable: true},
    {key: 'audio:2', path: 'assets/2.wav', size: 50, movable: true},
    {key: 'hd:0', path: 'assets/hd/0.png', size: 10, movable: true},
    {key: 'audio:3', path: 'assets/3.wav', size: 90, movable: true},
  ];
  const graph = {assets: [
    {address: 'atlas', group: 'boot', kind: 'core'},
    {address: 'atlasBytes', group: 'boot', kind: 'core'},
    {address: 'gameplay', group: 'boot', kind: 'core', deps: ['hd/0']},
    {address: 'audio/1', group: 'dlc', kind: 'dlc', deps: ['atlas']},
    {address: 'audio/2', group: 'dlc', kind: 'dlc'},
    {address: 'hd/0', group: 'world', kind: 'stream', order: 2},
    {address: 'audio/3', group: 'cdn', kind: 'remote'},
  ]};
  const remote = new Set(['audio:3']);
  const plan = buildSmartPlan(entries, remote, {graph, mainBytes: 100, packageBytes: 100, maxPackages: 4});
  assert.equal(plan.mainBytes, 90);
  assert.equal(plan.remoteBytes, 90);
  assert.deepEqual(plan.streamOrder, ['hd/0']);
  const parsed = parseAssetPlan(plan);
  assert.equal(parsed.assets.get('audio/1').package, 'pkg1');
  assert.equal(parsed.assets.get('audio/2').package, 'pkg1');
  assert.equal(parsed.assets.get('hd/0').package, 'pkg2');
  assert.equal(parsed.assets.get('audio/3').package, 'remote');
  assert.deepEqual(parsed.assets.get('hd/0').streamOrder, 1);
  const boot = plan.bundles.find(b => b.name === 'core_boot');
  assert.deepEqual(boot.deps, ['stream_world']);
  assert.throws(() => buildSmartPlan(entries, remote, {graph: {assets: [
    {address: 'atlas', group: 'boot', kind: 'core', deps: ['audio/1']},
    {address: 'audio/1', group: 'boot', kind: 'core', deps: ['atlas']},
    {address: 'atlasBytes', group: 'boot', kind: 'core'},
    {address: 'gameplay', group: 'boot', kind: 'core'},
    {address: 'audio/2', group: 'dlc', kind: 'dlc'},
    {address: 'hd/0', group: 'world', kind: 'stream', order: 2},
    {address: 'audio/3', group: 'cdn', kind: 'remote'},
  ]}}), /cyclic/);
});
