import test from 'node:test';
import assert from 'node:assert/strict';
import {parseAssetPlan, placementFor, wechatSubpackages, streamSchedule} from '../asset-plan.mjs';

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