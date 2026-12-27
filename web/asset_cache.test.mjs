import test from 'node:test';
import assert from 'node:assert/strict';
import { createAssetLoader, contentHash } from './asset_cache.mjs';

function bytes(text) { return new TextEncoder().encode(text); }

test('async load is default, sync read only hits cache and single-flight dedupes', async () => {
  let calls = 0;
  let release;
  const gate = new Promise(resolve => { release = resolve; });
  const loader = createAssetLoader({
    fetch: async (path) => { calls += 1; await gate; return { bytes: bytes('PNG:' + path), etag: 'e1' }; },
  });
  assert.equal(loader.getSync('a.png'), null);
  const p1 = loader.load('a.png');
  assert(p1 instanceof Promise);
  const p2 = loader.load('a.png');
  release();
  const [a, b] = await Promise.all([p1, p2]);
  assert.equal(calls, 1);
  assert.equal(a, b);
  assert.equal(new TextDecoder().decode(a), 'PNG:a.png');
  const sync = loader.getSync('a.png');
  assert.equal(sync, a);
  assert.equal(calls, 1);
  const stats = loader.stats();
  assert.equal(stats.deduped, 1);
  assert.equal(stats.misses, 1);
  assert.equal(stats.hits, 1);
  assert.equal(loader.peekSync('a.png').hash, contentHash(a));
});

test('polled watch refreshes changed bytes, ignores equal content and keeps old entry on error', async () => {
  let version = 1;
  let fail = false;
  const loader = createAssetLoader({
    fetch: async (path) => {
      if (fail) throw new Error('offline');
      return { bytes: bytes('png-v' + version), etag: 'e' + version };
    },
  });
  await loader.load('hero.png');
  const seen = [];
  const stop = loader.watch('hero.png', (path, next, meta) => seen.push({ path, text: new TextDecoder().decode(next), generation: meta.generation }));
  assert.equal(await loader.pollWatches(), 0);
  assert.equal(seen.length, 0);
  version = 2;
  assert.equal(await loader.pollWatches(), 1);
  assert.equal(seen.length, 1);
  assert.equal(seen[0].text, 'png-v2');
  assert.equal(seen[0].generation, 2);
  assert.equal(new TextDecoder().decode(loader.getSync('hero.png')), 'png-v2');
  assert.equal(loader.stats().reloads, 1);
  // Same bytes with new etag is a refresh, not a content reload.
  version = 2;
  assert.equal(await loader.refresh('hero.png'), false);
  assert.equal(loader.stats().refreshes, 2);
  assert.equal(loader.entryAt('hero.png').generation, 2);
  fail = true;
  assert.equal(await loader.pollWatches(), 0);
  assert.equal(loader.stats().watchErrors, 1);
  assert.equal(new TextDecoder().decode(loader.getSync('hero.png')), 'png-v2');
  stop();
  assert.equal(loader.stats().watchers, 0);
});

test('LRU budget evicts old entries and fetch errors retry cleanly', async () => {
  let fail = true;
  const loader = createAssetLoader({
    maxBytes: 20,
    maxEntries: 2,
    fetch: async (path) => {
      if (fail && path === 'bad.png') throw new Error('missing');
      return bytes(path.padEnd(8, '_'));
    },
  });
  assert.equal(await loader.pollWatches(), 0);
  await assert.rejects(() => loader.load('bad.png'), /missing/);
  fail = false;
  assert.equal(new TextDecoder().decode(await loader.load('bad.png')), 'bad.png_');
  await loader.load('b.png');
  // Touch bad.png so b.png becomes the oldest under LRU.
  assert.ok(loader.getSync('bad.png'));
  await loader.load('c.png');
  assert.equal(loader.getSync('b.png'), null);
  assert.ok(loader.getSync('bad.png'));
  assert.ok(loader.getSync('c.png'));
  const stats = loader.stats();
  assert.equal(stats.entries, 2);
  assert.equal(stats.evictions, 1);
  assert.equal(await loader.pollWatches(), 0);
});

// Point BE_PRELOAD_STAGE at a pack-web.ps1 output. This exercises the real
// Wang bundle and runtime without opening a browser or a graphics device.
if (process.env.BE_PRELOAD_STAGE) test('packaged Wang single-thread asset dispatch', async () => {
  const {readFile} = await import('node:fs/promises');
  const {pathToFileURL} = await import('node:url');
  const {join} = await import('node:path');
  const dir = process.env.BE_PRELOAD_STAGE;
  const load = name => readFile(join(dir, name));
  const module = name => import(pathToFileURL(join(dir, name)));
  const {createAssetDispatcher} = await module('asset_cache.mjs');
  const {sha256} = await module('updates.mjs');
  const html = (await load('index.html')).toString();
  const payload = await load('preload.json');
  assert.equal(await sha256(payload), html.match(/data-preload="([0-9a-f]{64})"/)[1]);
  const game = html.match(/data-game="([0-9a-f]{64})"/);
  let runtime;
  if (game) {
    const binary = await load('gameplay.wasm');
    assert.equal(await sha256(binary), game[1]);
    runtime = (await module('gameplay.mjs')).splitBundle(binary).wasm;
    await assert.rejects(load('wang_wasm.wasm'), {code:'ENOENT'});
  } else {
    runtime = await load('wang_wasm.wasm');
  }
  const {run: batch, close} = await createAssetDispatcher(runtime, payload);
  let active = 0, yielded = false;
  const seen = [];
  const task = (id, priority, speculative = false) => ({priority, speculative, async run() {
    assert.equal(active++, 0);
    if (!seen.length) setTimeout(() => { yielded = true; }, 0);
    else assert.equal(yielded, true);
    seen.push(id);
    await Promise.resolve();
    active--;
    return id;
  }});
  const result = await batch([task(0, 1), task(1, 4), task(2, 99, true), task(3, 4)]);
  assert.deepEqual(seen, [1, 3, 0, 2]);
  assert.deepEqual(result, [0, 1, 2, 3]);
  assert.deepEqual(await batch([task(7, 0), task(8, 1)]), [7, 8]);
  const stop = new AbortController();
  await assert.rejects(batch([{run: () => stop.abort()}, task(4, 0)], stop.signal), {name:'AbortError'});
  await assert.rejects(batch([{run: () => { throw Error('offline'); }}, task(5, 0)]), /offline/);
  await assert.rejects(batch(Array(257).fill(task(6, 0))), /queue full/);
  assert.deepEqual(await batch([task(9, 0)]), [9]);
  assert.deepEqual(seen, [1, 3, 0, 2, 8, 7, 9]);
  close();
  await assert.rejects(batch([task(10, 0)]), /closed/);
});

// BE_FRAME_STAGE is the wasm app build of tests/fixtures/FrameSchedulerWeb.wang.
// No asset manager, DOM, worker thread or graphics device participates.
if (process.env.BE_FRAME_STAGE) test('Wang Web frame scheduler resumes custom work after priority preemption', async () => {
  const {readFile} = await import('node:fs/promises');
  const {join} = await import('node:path');
  const load = name => readFile(join(process.env.BE_FRAME_STAGE, name));
  const decoder = new TextDecoder();
  let frame = 0, output = '', errors = '';
  const {instance: {exports: w}} = await WebAssembly.instantiate(await load('wang_wasm.wasm'), {env: {
    wang_host_now_ms: () => frame,
    wang_host_print(ptr, n, error) {
      const text = decoder.decode(new Uint8Array(w.memory.buffer, ptr, n));
      if (error) errors += text;
      else output += text;
    },
  }});
  const abi = w.wang_abi_version();
  assert.ok(abi === 1 || abi === 2);
  const bundle = await load('bundle.json');
  const ptr = w.wang_alloc(bundle.length);
  try {
    new Uint8Array(w.memory.buffer, ptr, bundle.length).set(bundle);
    // key, offset, count, sum of squares, notifications delivered
    const trace = [
      '11 0 2 5 0', '22 0 1 5 1', '11 2 2 30 1', '22 1 1 30 2',
      '11 4 2 91 2', '11 6 1 140 2', 'idle',
    ];
    if (abi === 1) {
      frame = -trace.length;
      assert.equal(w.wang_run_bundle(ptr, bundle.length), 0, errors);
      assert.equal(errors, '');
      assert.equal(output.trim().replace(/\s+/g, ' '), trace.join(' '));
      return;
    }
    assert.equal(w.wang_load_bundle(ptr, bundle.length), 0, errors);
    for (const expected of trace) {
      await new Promise(resolve => setImmediate(resolve));
      ++frame;
      output = '';
      assert.equal(w.wang_run_loaded(), 0, errors);
      assert.equal(errors, '');
      assert.equal(output.trim().replace(/\s+/g, ' '), expected, 'frame ' + frame);
    }
  } finally {
    if (abi === 2) w.wang_unload();
    w.wang_free(ptr, bundle.length);
  }
});
