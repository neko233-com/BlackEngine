// TapTap simulated-host verifier. Deterministic contract double only; never a
// real device, official IDE, or GPU hardware probe.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {join, resolve} from 'node:path';
import {createHash} from 'node:crypto';
import vm from 'node:vm';
import {createRequire} from 'node:module';
import {platform} from '../../minigame/tests/host.mjs';

const requireRuntime = createRequire(import.meta.url);
const {selectBackend} = requireRuntime('../../minigame/runtime/backend_policy.js');

const [dirArg, scenarioArg = 'auto'] = process.argv.slice(2);
const scenarios = {
  auto: {os: 'ios', capabilities: {metalBridge: false, metalDevice: false, webgpu: true, webgpuAdapter: true, webgl2: true}, backend: 'webgpu', render: 'webgpu'},
  webgpu: {os: 'ios', capabilities: {metalBridge: false, metalDevice: false, webgpu: true, webgpuAdapter: true, webgl2: true}, backend: 'webgpu', render: 'webgpu'},
  metal: {os: 'ios', capabilities: {metalBridge: true, metalDevice: true, webgpu: true, webgpuAdapter: true, webgl2: true}, backend: 'metal', render: 'metal'},
  webgl2: {os: 'android', capabilities: {metalBridge: false, metalDevice: false, webgpu: false, webgpuAdapter: false, webgl2: true}, backend: 'webgl2', render: 'none'}
};
assert(scenarios[scenarioArg], 'Unknown TapTap simulated host scenario: ' + scenarioArg);
const scenario = scenarios[scenarioArg];
const dir = resolve(dirArg);
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const load = file => {
  assert(/^(?:game|gameplay|runtime|sha256|asset-manager|asset-bundle|webgpu|webgl2|post|backend_policy|metal|taptap\.manifest|project\.config|game)\.js$/.test(file) ||
    /^(?:game|taptap\.manifest|project\.config)\.json$/.test(file) ||
    /^assets\/(?:sprites\.(?:png|bin)|[0-9]+\.wav)$/.test(file), 'unexpected package file: ' + file);
  return readFileSync(join(dir, file));
};
const manifest = JSON.parse(load('taptap.manifest.json').toString('utf8'));
assert.equal(manifest.format, 'be.taptap-export/1');
assert.equal(manifest.platform, 'taptap');
assert.equal(manifest.deviceVerified, false);
assert.equal(manifest.webViewFallback, false);
assert.deepEqual(manifest.graphicsPriority, ['metal', 'webgpu', 'webgl2']);
assert.equal(sha(load('post.js')), manifest.sharedPost.sha256, 'post.js is not the shared runtime copy');
const config = JSON.parse(load('game.js').toString('utf8').match(/^const config=(.+);$/m)[1]);
assert.equal(config.backend, manifest.backend);
assert.equal(manifest.backend, scenarioArg === 'auto' ? 'auto' : scenarioArg, 'Backend does not match requested export');
assert.deepEqual(config.sdkMacros || [], manifest.macros, 'SDK macro gate drift between entry and manifest');

// Shared backend-policy checks: priority chain and explicit unsupported rejections.
const selection = selectBackend({platform: 'wechat', os: scenario.os,
  requested: config.backend, capabilities: scenario.capabilities});
assert.equal(selection.backend, scenario.backend, 'Simulated host selected unexpected backend');
if (scenarioArg === 'auto' && scenario.os === 'ios') {
  assert.deepEqual(selection.chain, ['metal', 'webgpu', 'webgl2'], 'TapTap priority must be Metal -> WebGPU -> WebGL2');
}
const rejectedBackends = [];
for (const candidate of ['metal', 'webgpu', 'webgl2']) {
  try {
    selectBackend({platform: 'wechat', os: scenario.os, requested: candidate, capabilities: scenario.capabilities});
  } catch (error) {
    rejectedBackends.push({backend: candidate, reason: error.message});
  }
}
if (scenario.backend !== 'webgl2') {
  assert(rejectedBackends.every(row => row.backend !== scenario.backend),
    'Selected backend must not be rejected');
}

let evidence = {
  ok: true,
  target: 'taptap',
  host: 'simulated',
  scenario: scenarioArg,
  deviceVerified: false,
  os: scenario.os,
  capabilities: scenario.capabilities,
  requestedBackend: config.backend,
  selectedBackend: selection.backend,
  chain: selection.chain,
  fallbackReason: selection.fallbackReason,
  rejectedBackends,
  renderLoopVerified: false,
  sdkMacros: config.sdkMacros || manifest.macros,
  sharedPostSha256: manifest.sharedPost.sha256
};

if (scenario.render !== 'none') {
  assert(config.backend === 'auto' || config.backend === scenario.backend,
    'Simulated host cannot render requested backend: ' + config.backend);
  // A typed view retains its byte range across the simulated VM boundary.
  const host = platform({load, wx: false, binary: true, binaryView: true});
  const logs = [];
  // Keep application diagnostics out of the verifier's JSON stdout.
  const counts={debug:0,info:0,warn:0};
  const context = vm.createContext({
    tap: null, GameGlobal: {}, ...host.clock,
    console: {log(){counts.info++;},debug(){counts.debug++;},info(){counts.info++;},warn(){counts.warn++;}, error: (...args) => logs.push(args.join(' '))},
    setTimeout, clearTimeout, performance: {now: () => performance.now()}
  }, {codeGeneration: {strings: false, wasm: true}});
  vm.runInContext('globalThis.WebAssembly=WebAssembly;', context);
  const cache = new Map();
  function localRequire(name) {
    assert(/^\.\/(?:game(?:play)?|runtime|sha256|asset-manager|asset-bundle|webgpu|webgl2|post|backend_policy|metal)\.js$/.test(name),
      'unexpected require: ' + name);
    if (cache.has(name)) return cache.get(name).exports;
    const mod = {exports: {}};
    cache.set(name, mod);
    const source = load(name.slice(2)).toString('utf8');
    vm.runInContext('(function(module,exports,require){\n' + source + '\n})', context, {filename: name})(mod, mod.exports, localRequire);
    return mod.exports;
  }
  const api = host.api;
  const baseInfo = api.getSystemInfoSync;
  api.platform = 'taptap';
  api.getSystemInfoSync = () => {
    const info = baseInfo();
    const dpr = info.pixelRatio || 1;
    return {...info, platform: scenario.os, system: scenario.os,
      bw: Math.round(info.windowWidth * dpr), bh: Math.round(info.windowHeight * dpr)};
  };
  let metalDraws = 0;
  if (scenario.render === 'metal') {
    let atlas, sampler;
    api.createCanvas = () => ({getContext(name) { assert.notEqual(name, 'webgpu', 'Metal host must not request WebGPU'); return null; }});
    api.createMetalContext = () => ({
      createLibrary: code => ({code}),
      createRenderPipeline: (library, vs, fs) => ({library, vs, fs}),
      createTexture({width, height, pixels}) {
        assert.equal(width, 512);
        assert.equal(height, 512);
        assert.equal(pixels.byteLength, width * height * 4);
        assert.equal(sha(pixels), sha(load('assets/sprites.bin')));
        atlas = {width, height};
        return atlas;
      },
      createSampler(desc) {
        assert.equal(desc.minFilter, 'linear');
        assert.equal(desc.magFilter, 'linear');
        sampler = desc;
        return sampler;
      },
      createBuffer: size => ({size, write() {}}),
      beginRenderPass(canvas, clear) {
        let textureBound = false, samplerBound = false;
        return {
          setPipeline() {}, setVertexBuffer() {}, setSpriteBuffer() {}, endEncoding() {},
          setFragmentTexture(texture, slot) { textureBound = texture === atlas && slot === 0; },
          setFragmentSamplerState(state, slot) { samplerBound = state === sampler && slot === 0; },
          drawPrimitives() {
            assert(atlas && sampler && textureBound && samplerBound);
            metalDraws++;
          }
        };
      },
      commit() {}, destroy() {}
    });
  }
  context.tap = api;
  const appRef = () => context.GameGlobal.BlackEngine;
  try {
    localRequire('./game.js');
    const waitStart = Date.now();
    while (!appRef() && !logs.length && Date.now() - waitStart < 10000) {
      await new Promise(resolve => setTimeout(resolve, 10));
    }
    assert.deepEqual(logs, [], 'Simulated host startup error: ' + logs.join(' | '));
    const app = appRef();
    assert(app, 'TapTap simulated host did not start');
    const step = ms => { host.pump(ms); return app.stats(); };
    const start = step(0);
    assert.equal(start.backend, scenario.backend);
    if (scenario.render === 'webgpu') {
      assert.equal(start.gpu.source, 'api.gpu');
      assert.equal(start.gpu.draws, host.draws.length);
      assert.equal(start.gpu.postDraws, host.postDraws.length);
      assert.equal(start.gpu.postDraws, config.post?.enabled ? start.gpu.draws : 0);
    } else {
      assert.equal(start.gpu.source, 'native.metal');
      assert.equal(start.gpu.backend, 'metal');
      assert(metalDraws > 0, 'Metal bridge did not draw');
    }
    assert(start.sprites > 0 && start.sprites <= 1024);
    const hit = (phase, u, v, view) => host.touch(phase, view.x + u * view.width, view.y + v * view.height);
    hit('Start', .3, .4, start.viewport);
    hit('Move', .6, .4, start.viewport);
    const moved = step(1000);
    assert(moved.frames > start.frames);
    assert.equal(moved.buttons, 2);
    host.emit('Hide'); host.stopped(); host.emit('Show');
    const resumed = step(30000);
    assert.equal(resumed.hidden, false);
    assert.equal(resumed.buttons, 0);
    host.resize(480, 850);
    const view = app.stats().viewport;
    assert.equal(view.bw, 960);
    assert.equal(view.bh, 1700);
    hit('Start', .95, .05, view); hit('End', .95, .05, view);
    const reset = step(30017);
    assert.equal(reset.buttons, 128);
    assert.equal(reset.audio.errors, 0);
    evidence = {
      ...evidence,
      renderLoopVerified: true,
      draws: scenario.render === 'webgpu' ? host.draws.length : metalDraws,
      postDraws: scenario.render === 'webgpu' ? host.postDraws.length : 0,
      sprites: [start.sprites, moved.sprites],
      frames: [start.frames, moved.frames, reset.frames],
      ticks: moved.pose[0],
      audioPlayed: host.played,
      gameplaySha256: sha(load('gameplay.js')),
      atlasSha256: sha(load('assets/sprites.png'))
    };
  } finally {
    if (appRef()) appRef().close();
    host.clean();
  }
  assert.deepEqual(logs, []);
  evidence.logCounts=counts;
} else {
  evidence.note = 'Simulated host contract double covers WebGPU/Metal only; WebGL2 backend selection verified, render loop not simulated.';
}

console.log(JSON.stringify(evidence));
