import {test} from "node:test";
import assert from "node:assert/strict";
import {buildBvh, packBvh, probeRtCaps, selectRtMode, buildTlas, packTlas,
  createRtSceneAccel, destroyRtSceneAccel} from "./rt_accel.mjs";

globalThis.GPUBufferUsage = {STORAGE: 1, COPY_DST: 2};

function fakeBlas() {
  const tris = new Float32Array(16 * 3);
  for (let i = 0; i < 3; i++) {
    const o = i * 16;
    tris.set([-0.1 + i * 0.1, -0.1, 0, 1, 0.1 + i * 0.1, -0.1, 0, 1, i * 0.1, 0.1, 0, 1, 1, 0.2, 0.8, 1], o);
  }
  const bvh = buildBvh(tris);
  const packedNodes = packBvh(bvh);
  return {bvh, _packedNodes: packedNodes, _packedTris: tris.buffer,
    nodeBuffer: {size: packedNodes.byteLength, destroy(){}},
    indexBuffer: {size: Math.max(4, bvh.indices.byteLength), destroy(){}},
    triBuffer: {size: Math.max(64, tris.byteLength), destroy(){}}};
}

function fakeDevice(features = new Set()) {
  const writes = [], destroys = [];
  return {features, writes, destroys,
    createBuffer({size}) {
      return {size, destroy(){ destroys.push(size); },
        write(data) { writes.push(data); }};
    },
    queue: {writeBuffer(buf, off, data) { buf.write(data); }}};
}

test("two-level BLAS/TLAS is deterministic with explicit capability gating", async () => {
  const caps = probeRtCaps(fakeDevice(new Set(["experimental-ray-tracing"])));
  assert.equal(caps.backend, "webgpu");
  assert.equal(caps.hardware_extension, true);
  assert.equal(caps.hardware_rt, false);
  assert.throws(() => selectRtMode(caps, "hardware"), /hardware RT BLAS\/TLAS unavailable/);
  assert.equal(selectRtMode(caps, "auto").mode, "bvh2");
  assert.throws(() => selectRtMode(caps, "shader"), /unknown RT mode/);

  const blases = [fakeBlas(), fakeBlas()];
  const instances = [
    {blas: 0, xform: [0, 0, 0.5, 1, 0], mask: 1},
    {blas: 1, xform: [0.6, 0, 0.25, 1, Math.PI / 2], mask: 1},
    {blas: 0, xform: [-0.6, 0, 1, 1, 0], mask: 1}
  ];
  const a = buildTlas(blases, instances), b = buildTlas(blases, instances);
  assert.ok(a.nodes.length > 1 && a.nodes.length <= 2048);
  assert.deepEqual(a.nodes, b.nodes);
  assert.deepEqual(a.order, b.order);
  const packed = packTlas(a);
  assert.equal(packed.nodeBuffer.byteLength, a.nodes.length * 48);
  assert.equal(packed.instBuffer.byteLength, instances.length * 64);
  assert.equal(new Uint32Array(packed.instBuffer)[14], new Uint32Array(new Float32Array([1]).buffer)[0]);
  assert.throws(() => buildTlas(blases, [{blas: 5, xform: [0,0,0,1,0], mask: 1}]), /invalid BLAS/);
  assert.throws(() => buildTlas(blases, [{blas: 0, xform: [0,0,0,0,0], mask: 1}]), /invalid instance scale/);
  assert.throws(() => buildTlas(blases, []), /instance count/);

  const device = fakeDevice();
  const scene = await createRtSceneAccel(device, blases, instances);
  assert.equal(scene.mode, "bvh2");
  assert.equal(scene.caps.hardware_rt, false);
  assert.equal(scene.tlasNodeBuffer.size, packed.nodeBuffer.byteLength);
  assert.equal(scene.offsetBuffer.size, blases.length * 16);
  assert.equal(new Uint32Array(device.writes.find(d => d instanceof Uint32Array && d.length === blases.length * 4))[0], 0);
  assert.equal(scene.params.byteLength, 80);
  await assert.rejects(createRtSceneAccel(device, blases, instances, {requested: "hardware"}), /hardware RT/);
  destroyRtSceneAccel(scene);
  assert.equal(device.destroys.length, 7);
});
