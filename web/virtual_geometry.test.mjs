import test from "node:test";
import assert from "node:assert/strict";
import {
  RENDER_SHADER, BAKED_RENDER_SHADER, cullReference, decodeGeometry, decodePage, decodePageHeader, loadBakedClusters,
  frameCamera, frameViewProj, loadPagesAsync, packCamera, packClusters, pageFileName, createFetchPageLoader,
} from "./virtual_geometry.mjs";

function putZigZag(bytes, offset, value) {
  let zz = value >= 0 ? BigInt(value) * 2n : BigInt(-value) * 2n - 1n;
  for (let i = 0; i < 8; i++) { bytes[offset + i] = Number(zz % 256n); zz /= 256n; }
}

function pageBytes(clusterCount, triStart, triEnd) {
  const span = triEnd - triStart;
  const bytes = new Uint8Array(48 + clusterCount * 88 + span * 48);
  bytes.set([86, 71, 83, 80, 1, 0, 0, 0]);
  putZigZag(bytes, 8, 2);
  putZigZag(bytes, 16, 0);
  putZigZag(bytes, 24, clusterCount);
  putZigZag(bytes, 32, triStart);
  putZigZag(bytes, 40, triEnd);
  return bytes;
}

function bakedPage(id, clusterId, minX, minY, minZ, maxX, maxY, maxZ, error) {
  const bytes = pageBytes(1, 0, 1);
  bytes.set([86, 71, 83, 80, 1, 0, 0, 0]);
  putZigZag(bytes, 8, id); putZigZag(bytes, 16, 0); putZigZag(bytes, 24, 1);
  putZigZag(bytes, 32, 0); putZigZag(bytes, 40, 1);
  putZigZag(bytes, 48, clusterId); putZigZag(bytes, 56, 0); putZigZag(bytes, 64, 1);
  putZigZag(bytes, 72, minX); putZigZag(bytes, 80, minY); putZigZag(bytes, 88, minZ);
  putZigZag(bytes, 96, maxX); putZigZag(bytes, 104, maxY); putZigZag(bytes, 112, maxZ);
  putZigZag(bytes, 120, error); putZigZag(bytes, 128, 0);
  return bytes;
}

const clusters = [
  {id: 1, minX: 10, minY: 0, minZ: -1, maxX: 11, maxY: 1, maxZ: 1, error: 100, indexCount: 6, firstIndex: 0},
  {id: 2, minX: 10, minY: 20, minZ: 0, maxX: 11, maxY: 21, maxZ: 1, error: 100, indexCount: 6, firstIndex: 0},
  {id: 3, minX: -20, minY: 0, minZ: 0, maxX: -19, maxY: 1, maxZ: 1, error: 100, indexCount: 6, firstIndex: 0},
  {id: 4, minX: 10, minY: 0, minZ: 0, maxX: 11, maxY: 1, maxZ: 1, error: 2000, indexCount: 6, firstIndex: 0},
  {id: 5, minX: 10, minY: 0, minZ: 0, maxX: 11, maxY: 1, maxZ: 1, error: 100, indexCount: 0, firstIndex: 0},
];
const camera = {x: 0, y: 0, z: 0, dx: 1, dy: 0, dz: 0, tanHalf: 0.5, aspect: 1};

test("CPU reference matches the WGSL test fixture", () => {
  assert.deepEqual(cullReference(clusters, camera, 1000), [1]);
  assert.deepEqual(cullReference(clusters, camera, 50), []);
  assert.deepEqual(cullReference(clusters, {...camera, dx: -1}, 1000), [3]);
  assert.deepEqual(cullReference(clusters, {...camera, dx: 0, dy: 0, dz: 0}, 1000), []);
});

test("camera and cluster packing follows the 48-byte WGSL layout", () => {
  const c = new Float32Array(packCamera(camera, 1000, 5));
  assert.equal(c.length, 12);
  assert.deepEqual([...c.slice(0, 4)], [0, 0, 0, 1000]);
  assert.deepEqual([...c.slice(4, 8)], [1, 0, 0, 0.5]);
  assert.equal(c[8], 1);
  assert.equal(new DataView(packCamera(camera, 1000, 5)).getUint32(36, true), 5);
  const bytes = packClusters(clusters);
  assert.equal(bytes.byteLength, 5 * 48);
  const f = new Float32Array(bytes);
  const u = new Uint32Array(bytes);
  assert.deepEqual([...f.slice(0, 8)], [10, 0, -1, 100, 11, 1, 1, 1]);
  assert.deepEqual([...u.slice(8, 12)], [6, 0, 0, 0]);
  const shader = RENDER_SHADER;
  assert.match(shader, /@vertex/);
  assert.match(shader, /@fragment/);
});

test("page header decoder accepts the VGSP container and rejects corruption", () => {
  const bytes = pageBytes(2, 3, 5);
  assert.deepEqual(decodePageHeader(bytes), {id: 2, clusterStart: 0, clusterCount: 2, triStart: 3, triEnd: 5, bytes: bytes.length});
  assert.throws(() => decodePageHeader(bytes.slice(0, 47)), /short page header/);
  const magic = bytes.slice(); magic[0] = 0;
  assert.throws(() => decodePageHeader(magic), /bad page magic/);
  const version = bytes.slice(); version[4] = 2;
  assert.throws(() => decodePageHeader(version), /unsupported page version/);
  assert.throws(() => decodePageHeader(bytes.slice(0, bytes.length - 1)), /page length mismatch/);
});

test("page loading deduplicates, keeps first order and bounds concurrency", async () => {
  const order = [];
  let active = 0, peak = 0;
  const delays = {1: 30, 2: 5, 3: 15};
  const load = async id => {
    order.push(id); active += 1; peak = Math.max(peak, active);
    await new Promise(r => setTimeout(r, delays[id] || 1));
    active -= 1;
    return pageBytes(1, 0, 1);
  };
  const pages = await loadPagesAsync([3, 1, 3, 2], load, {concurrency: 2});
  assert.deepEqual([...pages.keys()].sort((a, b) => a - b), [1, 2, 3]);
  assert.equal(peak, 2);
  assert.deepEqual([...order].sort((a, b) => a - b), [1, 2, 3]);
  assert.equal(pages.get(2).length, 48 + 88 + 48);
  await assert.rejects(loadPagesAsync([1, 99], async id => id === 99 ? new Uint8Array(0) : pageBytes(1, 0, 1)), /empty payload/);
  await assert.rejects(loadPagesAsync([0], load), /positive integer/);
  await assert.rejects(loadPagesAsync([1], load, {concurrency: 0}), /concurrency/);
});

test("fetch page loader maps filenames and rejects HTTP errors", async () => {
  const seen = [];
  const fetchImpl = async url => {
    seen.push(url);
    if (url.endsWith("page-9.vgp")) return {ok: false, status: 404};
    return {ok: true, arrayBuffer: async () => pageBytes(1, 0, 1).buffer};
  };
  const load = createFetchPageLoader("https://example.test/pages/", fetchImpl);
  const data = await load(2);
  assert.equal(data.length, 48 + 88 + 48);
  assert.equal(seen[0], "https://example.test/pages/" + pageFileName(2));
  await assert.rejects(load(9), /HTTP 404/);
});


test("baked page decoding and manifest loading flatten clusters in first-request order", async () => {
  const page1 = bakedPage(1, 1, 10 * 65536, 0, -65536, 11 * 65536, 65536, 65536, 100);
  const page2 = bakedPage(2, 2, 12 * 65536, 0, 0, 13 * 65536, 65536, 0, 200);
  const decoded = decodePage(page2);
  assert.equal(decoded.page.id, 2);
  assert.equal(decoded.clusters.length, 1);
  assert.deepEqual(decoded.clusters[0], {id: 2, triStart: 0, triCount: 1, parent: 0,
    minX: 12, minY: 0, minZ: 0, maxX: 13, maxY: 1, maxZ: 0, error: 200});
  const manifest = {format: "blackengine.vg/1", clusters: 2, bytes: page1.length + page2.length, pages: [
    {id: 1, clusterStart: 0, clusterCount: 1, triStart: 0, triEnd: 1, bytes: page1.length},
    {id: 2, clusterStart: 0, clusterCount: 1, triStart: 0, triEnd: 1, bytes: page2.length},
  ]};
  const loaded = await loadBakedClusters(manifest, async id => id === 1 ? page1 : page2);
  assert.deepEqual(loaded.clusters.map(c => c.id), [1, 2]);
  assert.deepEqual(loaded.clusters.map(c => c.firstIndex), [0, 6]);
  assert.equal(loaded.clusters[0].indexCount, 6);
  const camera = frameCamera(loaded.clusters, 16 / 9);
  assert.ok(camera.x < 11.5 && camera.z < 0);
  assert.deepEqual(cullReference(loaded.clusters, camera, 1000), [1, 2]);
  await assert.rejects(loadBakedClusters({...manifest, clusters: 3}, async id => id === 1 ? page1 : page2), /cluster count mismatch/);
  await assert.rejects(loadBakedClusters({...manifest, pages: [{...manifest.pages[0], id: 2}]},
    async () => page1), /manifest mismatch/);
  await assert.rejects(loadBakedClusters({format: "bad", pages: []}, async () => page1), /invalid virtual geometry manifest/);
});


function geometryBytes(vertices, indices) {
  const bytes = new Uint8Array(16 + vertices.length * 4 + indices.length * 4);
  bytes.set([86, 71, 71, 49]);
  const view = new DataView(bytes.buffer);
  view.setUint32(4, 1, true); view.setUint32(8, vertices.length / 3, true); view.setUint32(12, indices.length, true);
  vertices.forEach((v, i) => view.setFloat32(16 + i * 4, v, true));
  indices.forEach((v, i) => view.setUint32(16 + vertices.length * 4 + i * 4, v, true));
  return bytes;
}

test("VGG1 geometry decoding and baked leaf indirect draws", async () => {
  const bytes = geometryBytes([1, 2, 3, 4, 5, 6, 7, 8, 9], [0, 1, 2]);
  const decoded = decodeGeometry(bytes);
  assert.equal(decoded.vertexCount, 3);
  assert.equal(decoded.indexCount, 3);
  assert.deepEqual([...decoded.vertices], [1, 2, 3, 4, 5, 6, 7, 8, 9]);
  assert.deepEqual([...decoded.indices], [0, 1, 2]);
  assert.throws(() => decodeGeometry(bytes.slice(0, 15)), /short VGG1/);
  const magic = bytes.slice(); magic[0] = 0;
  assert.throws(() => decodeGeometry(magic), /bad VGG1 magic/);
  const version = bytes.slice(); version[4] = 2;
  assert.throws(() => decodeGeometry(version), /version/);
  assert.throws(() => decodeGeometry(bytes.slice(0, bytes.length - 1)), /length mismatch/);
  assert.match(BAKED_RENDER_SHADER, /@location\(0\) position: vec3f/);
  assert.match(BAKED_RENDER_SHADER, /renderCamera.vp/);

  // Two clusters in one page: id 1 is a leaf (parent 2), id 2 is the parent.
  const page = new Uint8Array(48 + 2 * 88 + 48);
  page.set([86, 71, 83, 80, 1, 0, 0, 0]);
  putZigZag(page, 8, 1); putZigZag(page, 16, 0); putZigZag(page, 24, 2); putZigZag(page, 32, 0); putZigZag(page, 40, 1);
  const records = [
    [1, 0, 1, 65536, 0, 0, 131072, 65536, 0, 0, 2],
    [2, 0, 1, 65536, 0, 0, 131072, 65536, 0, 0, 0],
  ];
  records.forEach((r, ci) => r.forEach((v, k) => putZigZag(page, 48 + ci * 88 + k * 8, v)));
  const manifest = {format: "blackengine.vg/1", clusters: 2, bytes: page.length, pages: [
    {id: 1, clusterStart: 0, clusterCount: 2, triStart: 0, triEnd: 1, bytes: page.length},
  ]};
  const proxy = await loadBakedClusters(manifest, async () => page);
  assert.deepEqual(proxy.clusters.map(c => c.id), [1, 2]);
  assert.deepEqual(proxy.clusters.map(c => c.indexCount), [6, 6]);
  const baked = await loadBakedClusters(manifest, async () => page, {geometry: true});
  assert.deepEqual(baked.clusters.map(c => c.id), [1]);
  assert.equal(baked.clusters[0].indexCount, 3);
  assert.equal(baked.clusters[0].firstIndex, 0);
  assert.equal(baked.parsed, 2);
});

test("frameCamera and frameViewProj place baked geometry inside clip depth", () => {
  const camera = frameCamera([{minX: 10, minY: 0, minZ: 0, maxX: 11, maxY: 1, maxZ: 0}], 16 / 9);
  assert.ok(camera.distance > 0);
  const m = frameViewProj(camera);
  assert.equal(m.length, 16);
  const project = (x, y, z) => {
    const v = [x, y, z, 1], out = [0, 0, 0, 0];
    for (let r = 0; r < 4; r++) for (let c = 0; c < 4; c++) out[r] += m[c * 4 + r] * v[c];
    return out;
  };
  const center = project(10.5, 0.5, 0);
  assert.ok(center[3] > 0);
  assert.ok(Math.abs(center[0] / center[3]) < 0.3 && Math.abs(center[1] / center[3]) < 0.3);
  assert.ok(center[2] / center[3] > 0 && center[2] / center[3] < 1);
  const other = project(11, 1, 0);
  assert.ok(other[3] > 0);
  assert.ok(other[2] / other[3] > 0 && other[2] / other[3] < 1);
  assert.ok(Math.abs(other[0] / other[3]) < 1 && Math.abs(other[1] / other[3]) < 1);
});
