import test from "node:test";
import assert from "node:assert/strict";
import {bakedGeometry, BEM3_MAX_TRIANGLES, decodeScene, sceneLimit} from "./geometry.mjs";

function triangle(color = 0x112233, code = 0, x = 0) {
  const row = [];
  for (let v = 0; v < 3; v++) {
    row.push(x + v, 0, 0, 0, 1, 0, color, x, 0, 0, code);
  }
  return row;
}

function encodeBem3({behavior = false, triangles, chunkSize = 2}) {
  const prefix = behavior ? 120 : 21;
  const header = new Float32Array(prefix);
  for (let i = 0; i < 16; i++) header[i] = i % 5 === 0 ? 1 : 0;
  header[19] = 1; header[20] = 0.3;
  if (behavior) header[21] = -16777216;
  const values = [...header];
  for (const t of triangles) values.push(...t);
  const chunks = Math.ceil(triangles.length / chunkSize);
  const bytes = new Uint8Array(24 + prefix * 4 + chunks * 4 + values.length * 4 - prefix * 4);
  const view = new DataView(bytes.buffer);
  bytes.set([66, 69, 77, 51]);
  view.setUint32(4, 1, true); view.setUint32(8, behavior ? 1 : 0, true);
  view.setUint32(12, chunks, true); view.setUint32(16, triangles.length, true); view.setUint32(20, 0, true);
  let at = 24;
  for (let i = 0; i < prefix; i++) { view.setFloat32(at, header[i], true); at += 4; }
  for (let c = 0; c < chunks; c++) {
    const count = Math.min(chunkSize, triangles.length - c * chunkSize);
    view.setUint32(at, count, true); at += 4;
    for (let k = 0; k < count * 33; k++) { view.setFloat32(at, values[prefix + (c * chunkSize * 33) + k], true); at += 4; }
  }
  return bytes;
}

test("BEM3 chunks decode into the same BE2 vertex layout", () => {
  const tris = [triangle(0x112233), triangle(0x445566), triangle(0x778899, 0, 1)];
  const bytes = encodeBem3({triangles: tris, chunkSize: 2});
  assert.ok(bytes.length <= sceneLimit);
  const decoded = decodeScene(bytes);
  assert.equal(decoded.length, 21 + 3 * 33);
  const geometry = bakedGeometry(bytes);
  assert.equal(geometry.vertices.length, 3 * 33);
  assert.equal(geometry.vertices[6], 0x112233);
  assert.equal(geometry.vertices[33 + 6], 0x445566);
  assert.equal(geometry.vertices[66 + 6], 0x778899);
});

test("BEM3 rejects bad headers, chunks, lengths and finite values", () => {
  const bytes = encodeBem3({triangles: [triangle()]});
  const bad = (f) => { const copy = bytes.slice(); f(new DataView(copy.buffer)); return copy; };
  assert.throws(() => decodeScene(bad(v => v.setUint32(4, 2, true))), /version/);
  assert.throws(() => decodeScene(bad(v => v.setUint32(8, 2, true))), /flags/);
  assert.throws(() => decodeScene(bad(v => v.setUint32(20, 1, true))), /reserved/);
  assert.throws(() => decodeScene(bad(v => v.setUint32(12, 2, true))), /short BEM3/);
  assert.throws(() => decodeScene(bad(v => v.setUint32(16, 2, true))), /short BEM3|invalid BEM3 length/);
  assert.throws(() => decodeScene(bytes.slice(0, bytes.length - 1)), /short BEM3/);
  const nan = bytes.slice(); new DataView(nan.buffer).setFloat32(24 + 6 * 4, NaN, true);
  assert.throws(() => decodeScene(nan), /invalid BE2 value/);
});

test("BEM3 supports more than 65536 triangles", () => {
  const count = 65537;
  const tris = [];
  for (let i = 0; i < count; i++) tris.push(triangle(0xff0000 + (i % 256), 0, i * 0.001));
  const bytes = encodeBem3({triangles: tris, chunkSize: 4096});
  assert.ok(bytes.length <= sceneLimit);
  const geometry = bakedGeometry(bytes);
  assert.equal(geometry.vertices.length, count * 33);
  assert.equal(geometry.vertices[(count - 1) * 33 + 6], 0xff0000 + ((count - 1) % 256));
  assert.ok(count > 65536 && count <= BEM3_MAX_TRIANGLES);
});
