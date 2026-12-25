import {test} from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {fileURLToPath} from "node:url";
import {bakedGeometry} from "./geometry.mjs";
import {buildBvh, packBvh, packParams} from "./rt_accel.mjs";

test("BVH acceleration structure is deterministic and bounded", async () => {
  const bytes = await readFile(fileURLToPath(new URL("../build/scene-check.bemesh", import.meta.url)));
  const {vertices} = bakedGeometry(bytes);
  const triangles = [];
  for (let i = 0; i < 32; i++) {
    const o = i * 33, d = i * 16;
    for (const [s, t] of [[0,0],[11,4],[22,8]]) for (let k = 0; k < 3; k++) triangles[d + t + k] = vertices[o + s + k];
    for (let k = 0; k < 12; k++) triangles[d + 4 + k] = 1;
    for (let k = 12; k < 16; k++) triangles[d + k] = 1;
  }
  const a = buildBvh(triangles), b = buildBvh(triangles);
  assert.equal(a.triangles, 32);
  assert.ok(a.nodes.length > 1 && a.nodes.length <= 64);
  assert.deepEqual(a.nodes, b.nodes);
  assert.deepEqual(Array.from(a.indices), Array.from(b.indices));
  const packed = new Uint32Array(packBvh(a));
  assert.equal(packed.byteLength, a.nodes.length * 48);
  assert.notEqual(packed[8], 0xffffffff); // root has a left child
  assert.ok(Math.abs(new Float32Array(packParams({probes: 256, sunIntensity: 0.8}))[15] - 0.8) < 1e-6);
  assert.throws(() => buildBvh([]), /triangle count/);
});
