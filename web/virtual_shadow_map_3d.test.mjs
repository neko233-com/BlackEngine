import test from "node:test";
import assert from "node:assert/strict";
import {VsmCache3D, lightBasis, pageCoordsForPoint, ATLAS_SLOTS} from "./virtual_shadow_map_3d.mjs";

const basis = lightBasis();

test("clipmap page coordinates are stable and bounded", () => {
  const origin = pageCoordsForPoint([0, 0, 0], basis, 1);
  assert.ok(origin.key >= 4 && origin.key <= 7);
  const far = pageCoordsForPoint([100, 100, 100], basis, 0);
  assert.ok(far.key >= 0 && far.key <= 3);
  assert.deepEqual(origin, pageCoordsForPoint([0, 0, 0], basis, 1));
});

test("cache requests, LRU evictions and caster invalidation drive dirty redraws", () => {
  const cache = new VsmCache3D(ATLAS_SLOTS);
  const fine = [4, 5, 6, 7];
  const dirty0 = cache.request(fine, 0);
  assert.equal(dirty0.length, 4);
  assert.equal(cache.resident(), 4);
  assert.equal(cache.allocations, 4);
  assert.equal(cache.commitRedraw(), 4);
  assert.equal(cache.request(fine, 1).length, 0);

  // Caster movement within one fine page invalidates only that key.
  const key = pageCoordsForPoint([0.1, 1, 0.1], basis, 1).key;
  const box = {min: [-0.1, 0.8, -0.1], max: [0.3, 1.2, 0.3]};
  const invalidated = cache.invalidateRegion(box, basis, 1);
  assert.ok(invalidated >= 1 && invalidated <= 4);
  assert.ok(cache.dirty.has(key));
  const dirty2 = cache.request(fine, 2);
  assert.equal(dirty2.length, cache.dirty.size);
  assert.equal(cache.commitRedraw(), dirty2.length);
  assert.equal(cache.evictions, 0);

  // Switching to coarse clipmap evicts LRU fine pages and allocates coarse pages.
  const coarse = [0, 1, 2, 3];
  const dirty3 = cache.request(coarse, 3);
  assert.equal(cache.evictions, 4);
  assert.equal(cache.resident(), 4);
  assert.equal(dirty3.length, 4);
  assert.equal(cache.commitRedraw(), 4);
  assert.deepEqual([...cache.pageTable()].slice(0, 4).sort((a, b) => a - b), [0, 1, 2, 3]);
  assert.ok([...cache.pageTable()].slice(4).every(v => v === 0xffffffff));
  assert.throws(() => cache.request(fine, 3), /frame must increase/);
  assert.throws(() => cache.request([99], 4), /invalid page key/);
});
