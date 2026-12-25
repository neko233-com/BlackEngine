import {test} from "node:test";
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {fileURLToPath} from "node:url";
import {bakedGeometry} from "./geometry.mjs";
import {buildLiveClusters, cameraFromViewProj, LIVE_LEVELS} from "./live_clusters.mjs";

test("live clusters build a multi-level hierarchy from baked BEM3 VBO", async () => {
  const bytes = await readFile(fileURLToPath(new URL("../build/scene-check.bemesh", import.meta.url)));
  const {vertices} = bakedGeometry(bytes);
  const built = buildLiveClusters(vertices, {maxTriangles: 64});
  assert.equal(built.triangles, 32);
  assert.equal(built.levels, LIVE_LEVELS);
  assert.ok(built.clusters.length >= 3);
  assert.ok(built.geometry.vertices.length === built.triangles * LIVE_LEVELS * 9);
  assert.ok(built.geometry.indices.length === built.triangles * LIVE_LEVELS * 3);
  const ids = new Set();
  for (const c of built.clusters) {
    assert.ok(c.id > 0 && !ids.has(c.id)); ids.add(c.id);
    assert.ok(c.error > 0 && c.indexCount >= 3 && c.indexCount % 3 === 0);
    assert.ok(c.minX <= c.maxX && c.minY <= c.maxY && c.minZ <= c.maxZ);
    assert.ok(c.firstIndex + c.indexCount <= built.geometry.indices.length);
    assert.ok(c.baseVertex + c.indexCount / 3 * 3 <= built.geometry.vertices.length);
  }
  assert.throws(() => buildLiveClusters(new Float32Array(5)), /invalid BE2\/BEM3 VBO/);
});

test("cameraFromViewProj recovers camera rays from the scene VP matrix", async () => {
  const bytes = await readFile(fileURLToPath(new URL("../build/scene-check.bemesh", import.meta.url)));
  const {uniforms} = bakedGeometry(bytes);
  const cam = cameraFromViewProj(uniforms.slice(0, 16), 16 / 9);
  assert.ok(cam, "expected invertible scene VP");
  assert.ok([cam.x, cam.y, cam.z, cam.dx, cam.dy, cam.dz, cam.tanHalf].every(Number.isFinite));
  assert.ok(Math.abs(Math.hypot(cam.dx, cam.dy, cam.dz) - 1) < 1e-6);
  assert.equal(cameraFromViewProj(new Float32Array(16), 16 / 9), null);
});
