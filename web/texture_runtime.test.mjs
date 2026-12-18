import test from 'node:test';
import assert from 'node:assert/strict';
import { createTextureRuntime } from './texture_runtime.mjs';
import { createAssetLoader } from './asset_cache.mjs';

function bytes(text) { return new TextEncoder().encode(text); }

test('latest-wins async swaps dispose stale and old textures', async () => {
  let releaseA, releaseB;
  const gateA = new Promise(r => { releaseA = r; });
  const gateB = new Promise(r => { releaseB = r; });
  let calls = 0;
  const destroyed = [];
  const seen = [];
  const runtime = createTextureRuntime({
    upload: async (data) => {
      calls += 1;
      const id = calls;
      const gate = id === 1 ? gateA : gateB;
      await gate;
      return { id, data };
    },
    destroy: (item) => destroyed.push(item.id),
    onSwap: (cur, prev, meta) => seen.push({ id: cur.id, generation: meta.generation }),
  });
  const pA = runtime.swap(bytes('old'), 'v1', false);
  const pB = runtime.swap(bytes('new'), 'v2', true);
  releaseA();
  assert.equal(await pA, false);
  releaseB();
  assert.equal(await pB, true);
  assert.equal(runtime.current.id, 2);
  assert.equal(runtime.generation, 1);
  assert.deepEqual(destroyed, [1]);
  assert.equal(seen.length, 1);
  assert.equal(seen[0].id, 2);
  const before = runtime.current;
  assert.equal(runtime.replace({ id: 3 }, 'v3'), true);
  assert.equal(runtime.current.id, 3);
  assert.deepEqual(destroyed, [1, 2]);
  assert.equal(runtime.generation, 2);
  runtime.close();
  assert.deepEqual(destroyed, [1, 2, 3]);
  assert.equal(runtime.current, null);
  assert.equal(runtime.replace({ id: 4 }, 'v4'), false);
  assert.deepEqual(destroyed, [1, 2, 3, 4]);
});

test('failed upload keeps previous texture and increments rejected', async () => {
  let fail = false;
  const destroyed = [];
  const runtime = createTextureRuntime({
    upload: async (data) => {
      if (fail) throw new Error('bad png');
      return { data };
    },
    destroy: (item) => destroyed.push(item.data),
  });
  assert.equal(await runtime.swap(bytes('first'), '1', false), true);
  const first = runtime.current;
  fail = true;
  await assert.rejects(() => runtime.swap(bytes('broken'), '2'), /bad png/);
  assert.equal(runtime.current, first);
  assert.equal(runtime.generation, 1);
  assert.equal(runtime.stats().rejected, 1);
  assert.equal(destroyed.length, 0);
});

test('watcher swaps the texture when PNG bytes change and keeps old on failure', async () => {
  let version = 1;
  let corrupt = false;
  const loader = createAssetLoader({
    fetch: async () => ({ bytes: corrupt ? bytes('corrupt') : bytes('png-' + version), etag: 'e' + version }),
  });
  await loader.load('hero.png');
  const destroyed = [];
  const runtime = createTextureRuntime({
    upload: async (data) => {
      const text = new TextDecoder().decode(data);
      if (text === 'corrupt') throw new Error('decode failed');
      return { text };
    },
    destroy: (item) => destroyed.push(item.text),
    onSwap: () => {},
  });
  const initial = loader.getSync('hero.png');
  await runtime.swap(initial, '1', false);
  let changed = 0;
  const stop = loader.watch('hero.png', async (path, next) => {
    try { if (await runtime.swap(next, String(runtime.generation + 1))) changed += 1; }
    catch { /* rejected content keeps the old texture */ }
  });
  assert.equal(await loader.pollWatches(), 0);
  version = 2;
  assert.equal(await loader.pollWatches(), 1);
  assert.equal(changed, 1);
  assert.equal(runtime.current.text, 'png-2');
  assert.deepEqual(destroyed, ['png-1']);
  corrupt = true;
  assert.equal(await loader.pollWatches(), 1);
  assert.equal(runtime.current.text, 'png-2');
  assert.equal(runtime.stats().rejected, 1);
  stop();
  runtime.close();
  assert.deepEqual(destroyed, ['png-1', 'png-2']);
});
