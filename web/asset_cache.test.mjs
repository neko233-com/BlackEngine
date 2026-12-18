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
