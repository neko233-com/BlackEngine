// BlackEngine WebGPU VirtualGeometry pipeline.
// Compute cull (WGSL from src/graphics/VirtualGeometryGpu.wang) writes compact
// visible ids and DrawIndirect records; one drawIndexedIndirect renders only
// the records produced by the compute pass. Node tests cover pure packing,
// reference culling and async page loading; browser acceptance uses a real
// WebGPU device.
export const RENDER_SHADER = `struct VgOut {
    @builtin(position) position: vec4f,
    @location(0) color: vec4f,
};

@vertex
fn vertex(@builtin(vertex_index) packedIndex: u32) -> VgOut {
    var corners = array<vec2f, 6>(
        vec2f(-0.18, -0.65), vec2f(0.18, -0.65), vec2f(-0.18, 0.65),
        vec2f(-0.18, 0.65), vec2f(0.18, -0.65), vec2f(0.18, 0.65)
    );
    let clusterId = packedIndex / 6u;
    let corner = packedIndex % 6u;
    let slot = f32(clusterId);
    let center = vec2f((slot - 2.0) * 0.5, 0.0);
    let palette = array<vec4f, 4>(
        vec4f(0.0, 0.0, 0.0, 1.0), vec4f(0.95, 0.2, 0.2, 1.0),
        vec4f(0.2, 0.85, 0.3, 1.0), vec4f(0.25, 0.4, 0.95, 1.0)
    );
    var out: VgOut;
    out.position = vec4f(corners[corner] + center, 0.0, 1.0);
    out.color = palette[min(clusterId, 3u)];
    return out;
}

@fragment
fn fragment(input: VgOut) -> @location(0) vec4f {
    return input.color;
}
`;

export function pageFileName(id) { return `page-${id}.vgp`; }

export async function loadPagesAsync(ids, load, {concurrency = 4} = {}) {
  if (typeof load !== "function") throw Error("page loader must be a function");
  if (!Number.isInteger(concurrency) || concurrency < 1 || concurrency > 64) throw Error("concurrency must be 1..64");
  const unique = [];
  const seen = new Set();
  for (const id of ids) {
    if (!Number.isInteger(id) || id < 1) throw Error("page id must be a positive integer");
    if (!seen.has(id)) { seen.add(id); unique.push(id); }
  }
  const results = new Map();
  let next = 0;
  async function worker() {
    while (next < unique.length) {
      const id = unique[next++];
      const data = await load(id);
      if (!(data instanceof Uint8Array) || data.length === 0) throw Error(`page ${id}: empty payload`);
      results.set(id, data);
    }
  }
  const workers = [];
  for (let i = 0; i < Math.min(concurrency, unique.length); i++) workers.push(worker());
  await Promise.all(workers);
  return results;
}

export function createFetchPageLoader(baseUrl, fetchImpl = fetch) {
  const base = baseUrl.endsWith("/") ? baseUrl.slice(0, -1) : baseUrl;
  return async id => {
    const response = await fetchImpl(`${base}/${pageFileName(id)}`);
    if (!response.ok) throw Error(`page ${id}: HTTP ${response.status}`);
    return new Uint8Array(await response.arrayBuffer());
  };
}

function readZigZag64(bytes, offset) {
  let raw = 0n;
  for (let i = 0; i < 8; i++) raw |= BigInt(bytes[offset + i]) << BigInt(8 * i);
  return raw % 2n === 0n ? raw / 2n : -(raw / 2n) - 1n;
}

export function decodePageHeader(bytes) {
  if (!(bytes instanceof Uint8Array) || bytes.length < 48) throw Error("short page header");
  if (bytes[0] !== 86 || bytes[1] !== 71 || bytes[2] !== 83 || bytes[3] !== 80) throw Error("bad page magic");
  if (bytes[4] !== 1 || bytes[5] !== 0 || bytes[6] !== 0 || bytes[7] !== 0) throw Error("unsupported page version");
  const id = readZigZag64(bytes, 8);
  const clusterStart = readZigZag64(bytes, 16);
  const clusterCount = readZigZag64(bytes, 24);
  const triStart = readZigZag64(bytes, 32);
  const triEnd = readZigZag64(bytes, 40);
  if (id < 1n || clusterStart < 0n || clusterCount < 1n || triStart < 0n || triEnd < triStart) {
    throw Error("invalid page fields");
  }
  const expected = 48n + clusterCount * 88n + (triEnd - triStart) * 48n;
  if (expected !== BigInt(bytes.length)) throw Error("page length mismatch");
  return { id: Number(id), clusterStart: Number(clusterStart), clusterCount: Number(clusterCount),
    triStart: Number(triStart), triEnd: Number(triEnd), bytes: bytes.length };
}

export function decodePage(bytes) {
  const page = decodePageHeader(bytes);
  const clusters = [];
  let at = 48;
  for (let i = 0; i < page.clusterCount; i++) {
    const id = readZigZag64(bytes, at);
    const triStart = readZigZag64(bytes, at + 8);
    const triCount = readZigZag64(bytes, at + 16);
    const minX = readZigZag64(bytes, at + 24), minY = readZigZag64(bytes, at + 32), minZ = readZigZag64(bytes, at + 40);
    const maxX = readZigZag64(bytes, at + 48), maxY = readZigZag64(bytes, at + 56), maxZ = readZigZag64(bytes, at + 64);
    const error = readZigZag64(bytes, at + 72), parent = readZigZag64(bytes, at + 80);
    if (id < 0n || triCount <= 0n || error < 0n || minX > maxX || minY > maxY || minZ > maxZ) {
      throw Error("invalid cluster record");
    }
    clusters.push({ id: Number(id), triStart: Number(triStart), triCount: Number(triCount), parent: Number(parent),
      minX: Number(minX) / 65536, minY: Number(minY) / 65536, minZ: Number(minZ) / 65536,
      maxX: Number(maxX) / 65536, maxY: Number(maxY) / 65536, maxZ: Number(maxZ) / 65536,
      error: Number(error) });
    at += 88;
  }
  return { page, clusters };
}

export async function loadBakedClusters(manifest, loadPage, { concurrency = 4, geometry = false, leavesOnly = false } = {}) {
  if (!manifest || manifest.format !== "blackengine.vg/1" || !Array.isArray(manifest.pages) || manifest.pages.length === 0) {
    throw Error("invalid virtual geometry manifest");
  }
  const ids = manifest.pages.map(p => Number(p.id));
  const loaded = await loadPagesAsync(ids, loadPage, { concurrency });
  const all = [];
  const reports = [];
  for (const row of manifest.pages) {
    const id = Number(row.id);
    const bytes = loaded.get(id);
    const decoded = decodePage(bytes);
    if (decoded.page.id !== id || decoded.page.clusterCount !== Number(row.clusterCount) ||
        decoded.page.clusterStart !== Number(row.clusterStart) || decoded.page.triStart !== Number(row.triStart) ||
        decoded.page.triEnd !== Number(row.triEnd) || bytes.length !== Number(row.bytes)) {
      throw Error(`page ${id}: manifest mismatch`);
    }
    for (const c of decoded.clusters) all.push(c);
    reports.push({ id, clusters: decoded.clusters.length, bytes: bytes.length });
  }
  if (all.length !== Number(manifest.clusters)) throw Error("manifest cluster count mismatch");
  const parents = new Set(all.map(c => c.parent).filter(p => p !== 0));
  const chosen = (leavesOnly || geometry) ? all.filter(c => !parents.has(c.id)) : all;
  const clusters = chosen.map((c, i) => geometry
    ? { ...c, indexCount: c.triCount * 3, firstIndex: c.triStart * 3, baseVertex: 0 }
    : { ...c, indexCount: 6, firstIndex: i * 6, baseVertex: 0 });
  return { clusters, reports, parsed: all.length };
}

export function decodeGeometry(bytes) {
  if (!(bytes instanceof Uint8Array) || bytes.length < 16) throw Error("short VGG1 header");
  if (bytes[0] !== 86 || bytes[1] !== 71 || bytes[2] !== 71 || bytes[3] !== 49) throw Error("bad VGG1 magic");
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (view.getUint32(4, true) !== 1) throw Error("unsupported VGG1 version");
  const vertexCount = view.getUint32(8, true), indexCount = view.getUint32(12, true);
  if (vertexCount < 1 || vertexCount > 16777216 || indexCount < 3 || indexCount > 50331648 || indexCount % 3 !== 0) {
    throw Error("invalid VGG1 counts");
  }
  const expected = 16 + vertexCount * 12 + indexCount * 4;
  if (expected !== bytes.length) throw Error("VGG1 length mismatch");
  const vertices = new Float32Array(vertexCount * 3);
  let at = 16;
  for (let i = 0; i < vertexCount * 3; i++) { vertices[i] = view.getFloat32(at, true); at += 4; }
  const indices = new Uint32Array(indexCount);
  for (let i = 0; i < indexCount; i++) { indices[i] = view.getUint32(at, true); at += 4; }
  return { vertexCount, indexCount, vertices, indices };
}

export function frameCamera(clusters, aspect = 1, tanHalf = 0.6) {
  if (!clusters.length) throw Error("no clusters to frame");
  let minX = Infinity, minY = Infinity, minZ = Infinity, maxX = -Infinity, maxY = -Infinity, maxZ = -Infinity;
  for (const c of clusters) {
    minX = Math.min(minX, c.minX); minY = Math.min(minY, c.minY); minZ = Math.min(minZ, c.minZ);
    maxX = Math.max(maxX, c.maxX); maxY = Math.max(maxY, c.maxY); maxZ = Math.max(maxZ, c.maxZ);
  }
  const cx = (minX + maxX) * 0.5, cy = (minY + maxY) * 0.5, cz = (minZ + maxZ) * 0.5;
  const radius = Math.max(0.5, 0.5 * Math.hypot(maxX - minX, maxY - minY, maxZ - minZ));
  const dl = Math.hypot(0.35, 0.25, 0.9);
  const dx = 0.35 / dl, dy = 0.25 / dl, dz = 0.9 / dl;
  const safeAspect = Math.max(aspect, 0.5);
  const distance = radius * 1.25 / (tanHalf * Math.min(1, safeAspect));
  return { x: cx - dx * distance, y: cy - dy * distance, z: cz - dz * distance,
    dx, dy, dz, tanHalf, aspect, distance };
}

// Right-handed look-at + perspective remapped to WebGPU depth [0,1].
export function frameViewProj(camera) {
  const len = Math.hypot(camera.dx, camera.dy, camera.dz);
  if (!(len > 0.000001)) throw Error("invalid camera direction");
  const fx = camera.dx / len, fy = camera.dy / len, fz = camera.dz / len;
  let rx = -fz, rz = fx, ry = 0;
  const rl = Math.hypot(rx, rz);
  if (rl <= 0.000001) { rx = 1; rz = 0; } else { rx /= rl; rz /= rl; }
  const ux = ry * fz - rz * fy, uy = rz * fx - rx * fz, uz = rx * fy - ry * fx;
  const ex = camera.x, ey = camera.y, ez = camera.z;
  const view = [
    rx, ux, -fx, 0,
    ry, uy, -fy, 0,
    rz, uz, -fz, 0,
    -(rx * ex + ry * ey + rz * ez), -(ux * ex + uy * ey + uz * ez), (fx * ex + fy * ey + fz * ez), 1,
  ];
  const tanHalf = Math.max(camera.tanHalf || 0.6, 0.01);
  const aspect = Math.max(camera.aspect || 1, 0.01);
  const distance = Math.max(camera.distance || 10, 1);
  const near = Math.max(0.01, distance * 0.05), far = Math.max(near * 100, distance * 20);
  const f = 1 / tanHalf;
  const proj = [
    f / aspect, 0, 0, 0,
    0, f, 0, 0,
    0, 0, far / (near - far), -1,
    0, 0, near * far / (near - far), 0,
  ];
  const out = new Float32Array(16);
  for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) {
    let v = 0;
    for (let k = 0; k < 4; k++) v += proj[k * 4 + r] * view[c * 4 + k];
    out[c * 4 + r] = v;
  }
  return out;
}

// CPU reference for the WGSL cull. Returns visible cluster ids sorted ascending.
export function cullReference(clusters, camera, limit) {
  const len = Math.hypot(camera.dx, camera.dy, camera.dz);
  if (!(len > 0.000001)) return [];
  const fx = camera.dx / len, fy = camera.dy / len, fz = camera.dz / len;
  const ids = [];
  for (const c of clusters) {
    if (c.error > limit || c.indexCount === 0) continue;
    const cx = (c.minX + c.maxX) * 0.5, cy = (c.minY + c.maxY) * 0.5, cz = (c.minZ + c.maxZ) * 0.5;
    const hx = (c.maxX - c.minX) * 0.5, hy = (c.maxY - c.minY) * 0.5, hz = (c.maxZ - c.minZ) * 0.5;
    const radius = Math.abs(hx) + Math.abs(hy) + Math.abs(hz);
    const ox = cx - camera.x, oy = cy - camera.y, oz = cz - camera.z;
    const forward = ox * fx + oy * fy + oz * fz;
    if (forward < -radius) continue;
    const diagonal = Math.sqrt(1 + camera.aspect * camera.aspect);
    const bound = (forward + radius) * camera.tanHalf * diagonal + radius;
    const d2 = ox * ox + oy * oy + oz * oz;
    const lateral = Math.max(0, d2 - forward * forward);
    if (lateral > bound * bound) continue;
    ids.push(c.id);
  }
  ids.sort((a, b) => a - b);
  return ids;
}

export function packCamera(camera, limit, clusterCount) {
  const buffer = new ArrayBuffer(48);
  const f = new Float32Array(buffer);
  f[0] = camera.x; f[1] = camera.y; f[2] = camera.z; f[3] = limit;
  f[4] = camera.dx; f[5] = camera.dy; f[6] = camera.dz; f[7] = camera.tanHalf;
  f[8] = camera.aspect;
  new DataView(buffer).setUint32(36, clusterCount, true);
  return buffer;
}

export function packClusters(clusters) {
  const buffer = new ArrayBuffer(Math.max(1, clusters.length) * 48);
  const f = new Float32Array(buffer);
  const u = new Uint32Array(buffer);
  clusters.forEach((c, i) => {
    const base = i * 12;
    f[base] = c.minX; f[base + 1] = c.minY; f[base + 2] = c.minZ; f[base + 3] = c.error;
    f[base + 4] = c.maxX; f[base + 5] = c.maxY; f[base + 6] = c.maxZ; f[base + 7] = c.id;
    u[base + 8] = c.indexCount; u[base + 9] = c.firstIndex; u[base + 10] = c.baseVertex || 0; u[base + 11] = 0;
  });
  return buffer;
}

export const BAKED_RENDER_SHADER = `struct RenderCamera {
    vp: mat4x4f,
};
@group(0) @binding(0) var<uniform> renderCamera: RenderCamera;
struct VgOut {
    @builtin(position) position: vec4f,
    @location(0) color: vec4f,
};
@vertex
fn vertex(@location(0) position: vec3f) -> VgOut {
    let h = clamp((position.y + 0.5) * 0.5, 0.0, 1.0);
    let d = clamp(position.x * 0.02, 0.0, 1.0);
    var out: VgOut;
    out.position = renderCamera.vp * vec4f(position, 1.0);
    out.color = vec4f(0.25 + 0.5 * h, 0.35 + 0.4 * d, 0.85 - 0.35 * h, 1.0);
    return out;
}
@fragment
fn fragment(input: VgOut) -> @location(0) vec4f {
    return input.color;
}
`;

export async function createVirtualGeometryPipeline(device, format, cullShader, { baked = false } = {}) {
  if (!device || !format || typeof cullShader !== "string" || cullShader.length < 100) throw Error("missing WebGPU pipeline inputs");
  const cullModule = device.createShaderModule({code: cullShader});
  if (cullModule.getCompilationInfo) {
    const info = await cullModule.getCompilationInfo();
    const errors = info.messages.filter(m => m.type === "error");
    if (errors.length) throw Error("cull shader: " + errors.map(e => `${e.lineNum}:${e.message}`).join(" | "));
  }
  const compute = await device.createComputePipelineAsync({layout: "auto", compute: {module: cullModule, entryPoint: "main"}});
  const renderModule = device.createShaderModule({code: baked ? BAKED_RENDER_SHADER : RENDER_SHADER});
  if (baked && renderModule.getCompilationInfo) {
    const info = await renderModule.getCompilationInfo();
    const errors = info.messages.filter(m => m.type === "error");
    if (errors.length) throw Error("baked render shader: " + errors.map(e => `${e.lineNum}:${e.message}`).join(" | "));
  }
  const render = await device.createRenderPipelineAsync({
    layout: "auto",
    vertex: {module: renderModule, entryPoint: "vertex", buffers: baked
      ? [{arrayStride: 12, attributes: [{shaderLocation: 0, offset: 0, format: "float32x3"}]}]
      : []},
    fragment: {module: renderModule, entryPoint: "fragment", targets: [{format}]},
    primitive: {topology: "triangle-list", cullMode: "none"},
  });
  return new VirtualGeometryPipeline(device, compute, render, baked);
}

export class VirtualGeometryPipeline {
  constructor(device, compute, render, baked = false) {
    this.device = device;
    this.compute = compute;
    this.renderPipeline = render;
    this.baked = baked;
    this.index = null;
    this.vertex = null;
    this.uniform = null;
    this.renderBind = null;
    this.buffers = null;
    this.count = 0;
    this.ids = [];
  }

  upload(clusters, geometry = null) {
    this.destroyBuffers();
    this.ids = clusters.map(c => c.id);
    this.count = clusters.length;
    this.clusters = clusters;
    const device = this.device;
    const n = Math.max(1, clusters.length);
    if (this.baked) {
      if (!geometry || !(geometry.vertices instanceof Float32Array) || !(geometry.indices instanceof Uint32Array) ||
          geometry.vertices.length < 3 || geometry.indices.length < 3) throw Error("baked pipeline requires VGG1 geometry");
      this.vertex = device.createBuffer({size: Math.max(12, geometry.vertices.byteLength), usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST});
      device.queue.writeBuffer(this.vertex, 0, geometry.vertices);
      this.index = device.createBuffer({size: Math.max(4, geometry.indices.byteLength), usage: GPUBufferUsage.INDEX | GPUBufferUsage.COPY_DST});
      device.queue.writeBuffer(this.index, 0, geometry.indices);
      this.uniform = device.createBuffer({size: 64, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
      this.renderBind = device.createBindGroup({layout: this.renderPipeline.getBindGroupLayout(0), entries: [{binding: 0, resource: {buffer: this.uniform}}]});
    } else {
      this.index = device.createBuffer({size: n * 24, usage: GPUBufferUsage.INDEX | GPUBufferUsage.COPY_DST});
      const indices = new Uint32Array(n * 6);
      for (let i = 0; i < clusters.length; i++) for (let k = 0; k < 6; k++) indices[i * 6 + k] = clusters[i].id * 6 + k;
      device.queue.writeBuffer(this.index, 0, indices);
    }
    this.buffers = {
      params: device.createBuffer({size: 48, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST}),
      clusters: device.createBuffer({size: n * 48, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST}),
      count: device.createBuffer({size: 4, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST}),
      ids: device.createBuffer({size: n * 4, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC}),
      draws: device.createBuffer({size: n * 20, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.INDIRECT | GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST}),
    };
    this.bindGroup = device.createBindGroup({layout: this.compute.getBindGroupLayout(0), entries: [
      {binding: 0, resource: {buffer: this.buffers.params}},
      {binding: 1, resource: {buffer: this.buffers.clusters}},
      {binding: 2, resource: {buffer: this.buffers.count}},
      {binding: 3, resource: {buffer: this.buffers.ids}},
      {binding: 4, resource: {buffer: this.buffers.draws}},
    ]});
  }

  async attachMask(maskShader, maskHeader, tileOccupancy, viewProjBuffer = null) {
    if (!this.buffers) throw Error("upload clusters before attaching visibility mask");
    const mod = this.device.createShaderModule({code: maskShader});
    if (mod.getCompilationInfo) {
      const info = await mod.getCompilationInfo();
      const errors = info.messages.filter(m => m.type === "error");
      if (errors.length) throw Error("mask cull shader: " + errors.map(e => `${e.lineNum}:${e.message}`).join(" | "));
    }
    this.compute = await this.device.createComputePipelineAsync({layout: "auto", compute: {module: mod, entryPoint: "main"}});
    this.maskViewProj = viewProjBuffer || this.uniform || this.device.createBuffer({size: 64, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
    this.bindGroup = this.device.createBindGroup({layout: this.compute.getBindGroupLayout(0), entries: [
      {binding: 0, resource: {buffer: this.buffers.params}},
      {binding: 1, resource: {buffer: this.buffers.clusters}},
      {binding: 2, resource: {buffer: this.buffers.count}},
      {binding: 3, resource: {buffer: this.buffers.ids}},
      {binding: 4, resource: {buffer: this.buffers.draws}},
      {binding: 5, resource: {buffer: maskHeader}},
      {binding: 6, resource: {buffer: tileOccupancy}},
      {binding: 7, resource: {buffer: this.maskViewProj}},
    ]});
    this.maskFeedback = true;
    this.maskRefs = {maskHeader, tileOccupancy, viewProjBuffer: this.maskViewProj};
    return this;
  }

  // Synchronous rebind after upload() replaces visibleIds/draws buffers.
  rebindMask() {
    if (!this.maskRefs) return false;
    const {maskHeader, tileOccupancy, viewProjBuffer} = this.maskRefs;
    this.bindGroup = this.device.createBindGroup({layout: this.compute.getBindGroupLayout(0), entries: [
      {binding: 0, resource: {buffer: this.buffers.params}},
      {binding: 1, resource: {buffer: this.buffers.clusters}},
      {binding: 2, resource: {buffer: this.buffers.count}},
      {binding: 3, resource: {buffer: this.buffers.ids}},
      {binding: 4, resource: {buffer: this.buffers.draws}},
      {binding: 5, resource: {buffer: maskHeader}},
      {binding: 6, resource: {buffer: tileOccupancy}},
      {binding: 7, resource: {buffer: viewProjBuffer}},
    ]});
    return true;
  }

  encodeCull(encoder, {camera, limit}) {
    if (!this.buffers || !this.count) throw Error("virtual geometry has no clusters");
    const n = this.count;
    this.device.queue.writeBuffer(this.buffers.params, 0, packCamera(camera, limit, n));
    this.device.queue.writeBuffer(this.buffers.clusters, 0, packClusters(this.clusters));
    this.device.queue.writeBuffer(this.buffers.count, 0, new Uint32Array([0]));
    this.device.queue.writeBuffer(this.buffers.draws, 0, new Uint8Array(n * 20));
    if (this.baked) this.device.queue.writeBuffer(this.uniform, 0, frameViewProj(camera));
    const computePass = encoder.beginComputePass();
    computePass.setPipeline(this.compute);
    computePass.setBindGroup(0, this.bindGroup);
    computePass.dispatchWorkgroups(Math.ceil(n / 64));
    computePass.end();
    return n;
  }

  encode(encoder, {camera, limit, targetView, clear = [0, 0, 0, 1], load = false}) {
    const n = this.encodeCull(encoder, {camera, limit});
    const pass = encoder.beginRenderPass({colorAttachments: [{view: targetView, clearValue: {r: clear[0], g: clear[1], b: clear[2], a: clear[3]},
      loadOp: load ? "load" : "clear", storeOp: "store"}]});
    pass.setPipeline(this.renderPipeline);
    if (this.baked) {
      pass.setBindGroup(0, this.renderBind);
      pass.setVertexBuffer(0, this.vertex);
      pass.setIndexBuffer(this.index, "uint32");
    } else {
      pass.setIndexBuffer(this.index, "uint32");
    }
    pass.drawIndexedIndirect(this.buffers.draws, 0, n);
    pass.end();
  }

  render(options) {
    const encoder = this.device.createCommandEncoder();
    this.encode(encoder, options);
    this.device.queue.submit([encoder.finish()]);
  }

  async readback() {
    const n = Math.max(1, this.count);
    const device = this.device;
    const countStage = device.createBuffer({size: 4, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
    const idsStage = device.createBuffer({size: n * 4, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
    const drawsStage = device.createBuffer({size: n * 20, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
    const encoder = device.createCommandEncoder();
    encoder.copyBufferToBuffer(this.buffers.count, 0, countStage, 0, 4);
    encoder.copyBufferToBuffer(this.buffers.ids, 0, idsStage, 0, n * 4);
    encoder.copyBufferToBuffer(this.buffers.draws, 0, drawsStage, 0, n * 20);
    device.queue.submit([encoder.finish()]);
    await Promise.all([countStage.mapAsync(GPUMapMode.READ), idsStage.mapAsync(GPUMapMode.READ), drawsStage.mapAsync(GPUMapMode.READ)]);
    const count = new Uint32Array(countStage.getMappedRange())[0];
    const ids = Array.from(new Uint32Array(idsStage.getMappedRange())).slice(0, count);
    const raw = new Uint32Array(drawsStage.getMappedRange());
    const draws = [];
    for (let i = 0; i < count; i++) {
      const a = raw.subarray(i * 5, i * 5 + 5);
      draws.push({indexCount: a[0], instanceCount: a[1], firstIndex: a[2], baseVertex: a[3], firstInstance: a[4]});
    }
    countStage.unmap(); idsStage.unmap(); drawsStage.unmap();
    countStage.destroy(); idsStage.destroy(); drawsStage.destroy();
    return {count, ids, draws};
  }

  destroyBuffers() {
    if (this.index) { this.index.destroy(); this.index = null; }
    if (this.vertex) { this.vertex.destroy(); this.vertex = null; }
    if (this.uniform) { this.uniform.destroy(); this.uniform = null; }
    this.renderBind = null;
    if (this.buffers) {
      for (const b of Object.values(this.buffers)) b.destroy();
      this.buffers = null;
    }
    this.count = 0;
  }

  destroy() { this.destroyBuffers(); }
}
