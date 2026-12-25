import {test} from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {fileURLToPath} from "node:url";
import {bakedGeometry} from "./geometry.mjs";
import {GI_MAX_TRIANGLES, GI_RAY_COUNT, packParams, sceneTriangles} from "./lumen_gi.mjs";

function triangle(rgb = 16711680) {
  const words = new Float32Array(33);
  words[0] = -1; words[1] = 0; words[2] = 0;
  words[11] = 1; words[12] = 0; words[13] = 0;
  words[22] = 0; words[23] = 1; words[24] = 0;
  words[6] = words[17] = words[28] = rgb;
  return words;
}

test("sceneTriangles converts BE2/BEM3 VBO into GPU GI triangle soup", () => {
  const vbo = new Float32Array(66);
  vbo.set(triangle(16711680), 0);
  vbo.set(triangle(65280), 33);
  const {data, count} = sceneTriangles(vbo);
  assert.equal(count, 2);
  assert.equal(data.length, 32);
  assert.deepEqual(Array.from(data.slice(0, 4)), [-1, 0, 0, 1]);
  assert.deepEqual(Array.from(data.slice(12, 16)), [1, 0, 0, 1]);
  assert.deepEqual(Array.from(data.slice(28, 32)), [0, 1, 0, 1]);
  assert.throws(() => sceneTriangles(new Float32Array(10)), /invalid BE2\/BEM3 VBO/);
});

test("baked cooked scene packs bounded triangles and uniform GI parameters", async () => {
  const bytes = await readFile(fileURLToPath(new URL("../build/scene-check.bemesh", import.meta.url)));
  const {vertices} = bakedGeometry(bytes);
  const {count} = sceneTriangles(vertices);
  assert.equal(count, 32);
  assert.ok(count <= GI_MAX_TRIANGLES);
  const buf = packParams({grid: [8, 4, 8, count], boundsMin: [-2.5, -1, -2.5],
    boundsMax: [2.5, 2.5, 2.5], sun: [0.35, 0.9, 0.25], rays: GI_RAY_COUNT});
  assert.equal(buf.byteLength, 80);
  const u = new Uint32Array(buf), f = new Float32Array(buf);
  assert.deepEqual(Array.from(u.slice(0, 4)), [8, 4, 8, 32]);
  assert.equal(f[16], GI_RAY_COUNT);
  assert.ok(Math.abs(f[15] - 0.6) < 1e-6);
});

test("compute GI shader contains deterministic ray tracing and probe output", async () => {
  const src = await readFile(fileURLToPath(new URL("./lumen_gi.wgsl", import.meta.url)), "utf8");
  assert.match(src, /@compute @workgroup_size\(64\)/);
  assert.match(src, /fn rayTriangle/);
  assert.match(src, /fn fibonacciDir/);
  assert.match(src, /probes\[index\]\.radiance/);
  assert.doesNotMatch(src, /\b(rand|random|time)\b/);
});
