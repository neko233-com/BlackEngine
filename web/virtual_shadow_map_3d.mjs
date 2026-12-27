// 3D directional-light Virtual Shadow Map clipmap reference on WebGPU.
// CPU cache mirrors VirtualShadowMap.wang: bounded physical slots, priority
// request dedupe, LRU eviction, region invalidation and dirty-only redraw.
// GPU path renders dirty virtual pages into a depth32float physical atlas and
// samples them through a page table in a receiver pass.
export const PAGE_SIZE = 32;
export const ATLAS_SLOTS = 4; // 2x2 physical pages -> 64x64 depth atlas
export const LEVELS = 2;
export const PAGE_TABLE_SIZE = LEVELS * 4;

function keyOf(level, x, y) { return level * 4 + x * 2 + y; }
function spanOf(level) { return level === 0 ? 8 : 4; }
function pageWorldOf(level) { return level === 0 ? 4 : 2; }

function normalize3(x, y, z) {
  const l = Math.hypot(x, y, z);
  if (!(l > 0.000001)) throw Error("zero vector");
  return [x / l, y / l, z / l];
}
function cross(a, b) {
  return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}
function dot(a, b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }

export function lightBasis(dir = [0.35, 0.9, 0.25]) {
  const toward = normalize3(...dir);
  const forward = [-toward[0], -toward[1], -toward[2]];
  let right = cross(forward, [0, 1, 0]);
  if (Math.hypot(...right) < 0.000001) right = [1, 0, 0];
  right = normalize3(...right);
  const up = normalize3(...cross(right, forward));
  return {toward, forward: [-toward[0], -toward[1], -toward[2]], right, up};
}

export function pageCoordsForPoint(point, basis, level) {
  const span = spanOf(level), pageWorld = pageWorldOf(level);
  let px = Math.floor((dot(point, basis.right) + span * 0.5) / pageWorld);
  let py = Math.floor((dot(point, basis.up) + span * 0.5) / pageWorld);
  px = Math.max(0, Math.min(1, px));
  py = Math.max(0, Math.min(1, py));
  return {level, x: px, y: py, key: keyOf(level, px, py)};
}

export class VsmCache3D {
  constructor(physicalSlots = ATLAS_SLOTS) {
    if (physicalSlots < 1 || physicalSlots > 64) throw Error("invalid physical slot count");
    this.physicalSlots = physicalSlots;
    this.slots = new Array(physicalSlots).fill(-1);
    this.pageToSlot = new Map();
    this.lastUsed = new Map();
    this.dirty = new Set();
    this.frame = -1;
    this.allocations = 0;
    this.evictions = 0;
    this.redraws = 0;
    this.hits = 0;
  }

  pageTable() {
    const table = new Uint32Array(PAGE_TABLE_SIZE).fill(0xffffffff);
    for (const [key, slot] of this.pageToSlot) table[key] = slot;
    return table;
  }

  request(keys, frame) {
    if (frame <= this.frame) throw Error("frame must increase");
    if (keys.length > PAGE_TABLE_SIZE) throw Error("too many active pages");
    const wanted = new Set();
    for (const key of keys) {
      if (!Number.isInteger(key) || key < 0 || key >= PAGE_TABLE_SIZE) throw Error("invalid page key");
      wanted.add(key);
    }
    // Evict LRU resident pages not needed this frame; slot order breaks ties.
    for (let slot = 0; slot < this.physicalSlots; slot++) {
      const key = this.slots[slot];
      if (key >= 0 && !wanted.has(key)) {
        this.pageToSlot.delete(key);
        this.lastUsed.delete(key);
        this.dirty.delete(key);
        this.slots[slot] = -1;
        this.evictions++;
      }
    }
    for (const key of wanted) {
      if (this.pageToSlot.has(key)) { this.hits++; this.lastUsed.set(key, frame); continue; }
      let slot = this.slots.indexOf(-1);
      if (slot < 0) {
        let oldest = -1, oldestFrame = Infinity;
        for (let s = 0; s < this.physicalSlots; s++) {
          const resident = this.slots[s];
          if (!wanted.has(resident)) continue;
          const last = this.lastUsed.get(resident) ?? -1;
          if (last < oldestFrame) { oldestFrame = last; oldest = s; }
        }
        if (oldest < 0) continue; // all slots already serve this frame's set
        const victim = this.slots[oldest];
        this.pageToSlot.delete(victim);
        this.lastUsed.delete(victim);
        this.dirty.delete(victim);
        this.evictions++;
        slot = oldest;
      }
      this.slots[slot] = key;
      this.pageToSlot.set(key, slot);
      this.lastUsed.set(key, frame);
      this.dirty.add(key);
      this.allocations++;
    }
    this.frame = frame;
    return this.dirtySlots();
  }

  invalidateRegion(box, basis, level) {
    let count = 0;
    const corners = [];
    for (const x of [box.min[0], box.max[0]]) for (const y of [box.min[1], box.max[1]]) for (const z of [box.min[2], box.max[2]]) {
      corners.push([x, y, z]);
    }
    for (const c of corners) {
      const {key} = pageCoordsForPoint(c, basis, level);
      if (this.pageToSlot.has(key) && !this.dirty.has(key)) { this.dirty.add(key); count++; }
    }
    return count;
  }

  dirtySlots() {
    const out = [];
    for (let slot = 0; slot < this.physicalSlots; slot++) {
      const key = this.slots[slot];
      if (key >= 0 && this.dirty.has(key)) out.push({slot, key, level: Math.floor(key / 4), x: Math.floor((key % 4) / 2), y: key % 2});
    }
    return out;
  }

  commitRedraw() {
    const n = this.dirty.size;
    this.redraws += n;
    this.dirty.clear();
    return n;
  }

  resident() { return this.pageToSlot.size; }
}

const PAGE_SHADER = `struct PageUniform {
    vp: mat4x4f,
    pad: vec4f,
};
@group(0) @binding(0) var<uniform> page: PageUniform;
@vertex
fn vertex(@location(0) position: vec3f) -> @builtin(position) vec4f {
    return page.vp * vec4f(position, 1.0);
}`;

const CLEAR_TILE_SHADER = `@vertex
fn vertex(@builtin(vertex_index) index: u32) -> @builtin(position) vec4f {
    var corners = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
    return vec4f(corners[index], 1.0, 1.0);
}`;

const SAMPLE_SHADER = `struct SceneUniform {
    right: vec4f,
    up: vec4f,
    dir: vec4f,
    depth: vec4f,
};
@group(0) @binding(0) var atlas: texture_depth_2d;
@group(0) @binding(1) var<storage, read> pageTable: array<u32>;
@group(0) @binding(2) var<uniform> scene: SceneUniform;

@vertex
fn vertex(@builtin(vertex_index) index: u32) -> @builtin(position) vec4f {
    var corners = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
    return vec4f(corners[index], 0.0, 1.0);
}

@fragment
fn fragment(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    let wx = (pos.x / 64.0) * 4.0 - 2.0;
    let wz = (pos.y / 64.0) * 4.0 - 2.0;
    let world = vec3f(wx, 0.0, wz);
    let u = dot(world, scene.right.xyz);
    let v = dot(world, scene.up.xyz);
    let px0 = u32(clamp(floor((u + 4.0) / 4.0), 0.0, 1.0));
    let py0 = u32(clamp(floor((v + 4.0) / 4.0), 0.0, 1.0));
    var level: u32 = 0u;
    var span: f32 = 8.0;
    var pageWorld: f32 = 4.0;
    var px = px0;
    var py = py0;
    // Fine clipmap level 1 is selected by light-space footprint; level 0 is
    // the coarse fallback when the receiver falls outside its span.
    if (abs(u) < 2.0 && abs(v) < 2.0) {
        level = 1u; span = 4.0; pageWorld = 2.0;
        px = u32(clamp(floor((u + 2.0) / 2.0), 0.0, 1.0));
        py = u32(clamp(floor((v + 2.0) / 2.0), 0.0, 1.0));
    }
    let key = level * 4u + px * 2u + py;
    let slot = pageTable[key];
    if (slot == 4294967295u) {
        return vec4f(0.86, 0.86, 0.86, 1.0);
    }
    let originU = -span * 0.5 + f32(px) * pageWorld;
    let originV = -span * 0.5 + f32(py) * pageWorld;
    let lu = clamp((u - originU) / pageWorld, 0.0, 0.999999);
    let lv = clamp((v - originV) / pageWorld, 0.0, 0.999999);
    let ax = i32((slot % 2u) * 32u + u32(lu * 32.0));
    let ay = i32((slot / 2u) * 32u + u32(lv * 32.0));
    let occluder = textureLoad(atlas, vec2i(ax, ay), 0);
    let receiver = (dot(world, scene.dir.xyz) - scene.depth.x) / (scene.depth.y - scene.depth.x);
    if (receiver > occluder + 0.012) {
        return vec4f(0.12, 0.12, 0.12, 1.0);
    }
    return vec4f(0.86, 0.86, 0.86, 1.0);
}`;

function cubeTriangles(center, half) {
  const [cx, cy, cz] = center, h = half;
  const p = [
    [cx - h, cy - h, cz - h], [cx + h, cy - h, cz - h], [cx + h, cy + h, cz - h], [cx - h, cy + h, cz - h],
    [cx - h, cy - h, cz + h], [cx + h, cy - h, cz + h], [cx + h, cy + h, cz + h], [cx - h, cy + h, cz + h],
  ];
  const faces = [
    [0, 2, 1, 0, 3, 2], [4, 5, 6, 4, 6, 7], [0, 1, 5, 0, 5, 4],
    [2, 3, 7, 2, 7, 6], [0, 4, 7, 0, 7, 3], [1, 2, 6, 1, 6, 5],
  ];
  const out = [];
  for (const f of faces) for (const i of f) out.push(...p[i]);
  return new Float32Array(out);
}

function pageUniform(page, basis, near, far) {
  const span = spanOf(page.level), pageWorld = pageWorldOf(page.level);
  const originU = -span * 0.5 + page.x * pageWorld;
  const originV = -span * 0.5 + page.y * pageWorld;
  const s = 2 / pageWorld, ds = 1 / (far - near);
  const tx = -(originU + pageWorld * 0.5) * s;
  const ty = -(originV + pageWorld * 0.5) * s;
  const tz = -near * ds;
  const data = new Float32Array(20);
  data.set([basis.right[0] * s, basis.up[0] * s, basis.forward[0] * ds, 0], 0);
  data.set([basis.right[1] * s, basis.up[1] * s, basis.forward[1] * ds, 0], 4);
  data.set([basis.right[2] * s, basis.up[2] * s, basis.forward[2] * ds, 0], 8);
  data.set([tx, ty, tz, 1], 12);
  return data;
}

export class VirtualShadowMap3D {
  constructor(device, format = "rgba8unorm", basis = lightBasis()) {
    this.device = device;
    this.format = format;
    this.basis = basis;
    this.near = -4;
    this.far = 4;
    this.cache = new VsmCache3D();
    this.pageTableBuffer = device.createBuffer({size: PAGE_TABLE_SIZE * 4,
      usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
    this.pageUniforms = [];
    this.pageBinds = [];
    for (let slot = 0; slot < ATLAS_SLOTS; slot++) {
      const buffer = device.createBuffer({size: 80, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
      this.pageUniforms.push(buffer);
    }
    this.sceneUniform = device.createBuffer({size: 64, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
    const s = new Float32Array(16);
    s.set([...basis.right, 0], 0); s.set([...basis.up, 0], 4);
    s.set([...basis.forward, 0], 8); s.set([this.near, this.far, 0, 0], 12);
    device.queue.writeBuffer(this.sceneUniform, 0, s);
    this.atlas = device.createTexture({size: [PAGE_SIZE * 2, PAGE_SIZE * 2], format: "depth32float",
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_SRC});
    this.atlasView = this.atlas.createView();
    this.casterVertex = device.createBuffer({size: 4096, usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST});
    this.casterFloatCount = 0;
    this.destroyed = false;
  }

  async init() {
    const pageModule = this.device.createShaderModule({code: PAGE_SHADER});
    const clearModule = this.device.createShaderModule({code: CLEAR_TILE_SHADER});
    const sampleModule = this.device.createShaderModule({code: SAMPLE_SHADER});
    if (sampleModule.getCompilationInfo) {
      const info = await sampleModule.getCompilationInfo();
      const errors = info.messages.filter(m => m.type === "error");
      if (errors.length) throw Error("VSM3D sample shader: " + errors.map(e => `${e.lineNum}:${e.message}`).join(" | "));
    }
    const depth = {format: "depth32float", depthWriteEnabled: true, depthCompare: "less"};
    this.pagePipeline = await this.device.createRenderPipelineAsync({
      layout: "auto",
      vertex: {module: pageModule, entryPoint: "vertex", buffers: [{arrayStride: 12,
        attributes: [{shaderLocation: 0, offset: 0, format: "float32x3"}]}]},
      primitive: {topology: "triangle-list", cullMode: "none"},
      depthStencil: depth,
    });
    this.clearPipeline = await this.device.createRenderPipelineAsync({
      layout: "auto",
      vertex: {module: clearModule, entryPoint: "vertex"},
      primitive: {topology: "triangle-list", cullMode: "none"},
      depthStencil: {format: "depth32float", depthWriteEnabled: true, depthCompare: "always"},
    });
    for (let slot = 0; slot < ATLAS_SLOTS; slot++) {
      this.pageBinds.push(this.device.createBindGroup({
        layout: this.pagePipeline.getBindGroupLayout(0),
        entries: [{binding: 0, resource: {buffer: this.pageUniforms[slot]}}],
      }));
    }
    this.samplePipeline = await this.device.createRenderPipelineAsync({
      layout: "auto",
      vertex: {module: sampleModule, entryPoint: "vertex"},
      fragment: {module: sampleModule, entryPoint: "fragment", targets: [{format: this.format}]},
      primitive: {topology: "triangle-list", cullMode: "none"},
    });
    this.sampleBind = this.device.createBindGroup({
      layout: this.samplePipeline.getBindGroupLayout(0),
      entries: [
        {binding: 0, resource: this.atlasView},
        {binding: 1, resource: {buffer: this.pageTableBuffer}},
        {binding: 2, resource: {buffer: this.sceneUniform}},
      ],
    });
    // Clear the whole atlas once so untouched slots start at far depth 1.0.
    const encoder = this.device.createCommandEncoder();
    const pass = encoder.beginRenderPass({
      colorAttachments: [],
      depthStencilAttachment: {view: this.atlasView, depthClearValue: 1.0, depthLoadOp: "clear", depthStoreOp: "store"},
    });
    pass.setPipeline(this.clearPipeline);
    pass.setViewport(0, 0, PAGE_SIZE * 2, PAGE_SIZE * 2, 0, 1);
    pass.setScissorRect(0, 0, PAGE_SIZE * 2, PAGE_SIZE * 2);
    pass.draw(3, 1, 0, 0);
    pass.end();
    this.device.queue.submit([encoder.finish()]);
    return this;
  }

  setCaster(center, half = 0.22) {
    const data = cubeTriangles(center, half);
    const box = this.setCasterTriangles(data);
    return box;
  }

  setCasterTriangles(data, box = null) {
    if (!(data instanceof Float32Array) || data.length > 1048576*9 || data.length % 9 !== 0) throw Error("invalid caster triangles");
    if (data.byteLength > this.casterVertex.size) {
      const previous = this.casterVertex;
      this.casterVertex = this.device.createBuffer({size:data.byteLength, usage:GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST});
      previous.destroy();
    }
    this.device.queue.writeBuffer(this.casterVertex, 0, data);
    this.casterFloatCount = data.length;
    if (box) return box;
    let min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (let i = 0; i < data.length; i += 3) {
      for (let k = 0; k < 3; k++) {
        if (data[i + k] < min[k]) min[k] = data[i + k];
        if (data[i + k] > max[k]) max[k] = data[i + k];
      }
    }
    return {min, max};
  }

  // Requests active pages, invalidates caster-affected pages and redraws only
  // dirty physical slots into the depth atlas; no receiver pass.
  renderDepth(encoder, {keys, frame, casterBox}) {
    if (this.destroyed) throw Error("VSM3D destroyed");
    if (casterBox) this.cache.invalidateRegion(casterBox, this.basis, 1);
    const dirty = this.cache.request(keys, frame);
    if (dirty.length > 0) {
      const pass = encoder.beginRenderPass({
        colorAttachments: [],
        depthStencilAttachment: {view: this.atlasView, depthClearValue: 1.0, depthLoadOp: "load", depthStoreOp: "store"},
      });
      for (const p of dirty) {
        const x = (p.slot % 2) * PAGE_SIZE, y = Math.floor(p.slot / 2) * PAGE_SIZE;
        pass.setViewport(x, y, PAGE_SIZE, PAGE_SIZE, 0, 1);
        pass.setScissorRect(x, y, PAGE_SIZE, PAGE_SIZE);
        // Clear only this dirty tile to far depth before projecting casters.
        pass.setPipeline(this.clearPipeline);
        pass.draw(3, 1, 0, 0);
        if (this.casterFloatCount > 0) {
          this.device.queue.writeBuffer(this.pageUniforms[p.slot], 0, pageUniform(p, this.basis, this.near, this.far));
          pass.setPipeline(this.pagePipeline);
          pass.setBindGroup(0, this.pageBinds[p.slot]);
          pass.setVertexBuffer(0, this.casterVertex);
          pass.draw(this.casterFloatCount / 3, 1, 0, 0);
        }
      }
      pass.end();
      this.cache.commitRedraw();
    }
    this.device.queue.writeBuffer(this.pageTableBuffer, 0, this.cache.pageTable());
    return {dirty: dirty.length, resident: this.cache.resident(),
      allocations: this.cache.allocations, evictions: this.cache.evictions, redraws: this.cache.redraws};
  }

  // Requests active pages, invalidates caster-affected pages and renders only
  // dirty physical slots. Returns cache/redraw diagnostics.
  render(encoder, targetView, {keys, frame, casterBox}) {
    const stats = this.renderDepth(encoder, {keys, frame, casterBox});
    const pass = encoder.beginRenderPass({
      colorAttachments: [{view: targetView, clearValue: {r: 0.86, g: 0.86, b: 0.86, a: 1}, loadOp: "clear", storeOp: "store"}],
    });
    pass.setPipeline(this.samplePipeline);
    pass.setBindGroup(0, this.sampleBind);
    pass.draw(3, 1, 0, 0);
    pass.end();
    return stats;
  }

  async readAtlas() {
    const buffer = this.device.createBuffer({size: 64 * 256, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
    const encoder = this.device.createCommandEncoder();
    encoder.copyTextureToBuffer({texture: this.atlas}, {buffer, bytesPerRow: 256, rowsPerImage: 64}, {width: 64, height: 64});
    this.device.queue.submit([encoder.finish()]);
    await buffer.mapAsync(GPUMapMode.READ);
    const out = new Float32Array(buffer.getMappedRange()).slice();
    buffer.unmap(); buffer.destroy();
    return out;
  }

  destroy() {
    if (this.destroyed) return;
    this.destroyed = true;
    this.atlas.destroy();
    this.casterVertex.destroy();
    this.pageTableBuffer.destroy();
    this.sceneUniform.destroy();
    for (const b of this.pageUniforms) b.destroy();
  }
}

export async function createVirtualShadowMap3D(device, format = "rgba8unorm") {
  const vsm = new VirtualShadowMap3D(device, format);
  return vsm.init();
}
