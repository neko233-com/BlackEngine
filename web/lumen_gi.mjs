// WebGPU compute ray-traced/Lumen-class diffuse GI probe cache.
// Traces deterministic Fibonacci rays against the baked scene triangle soup in
// a compute shader; probes stay GPU-resident for shading and are read back only
// by tests. No wall clock or random source.

export const GI_MAX_TRIANGLES = 4096;
export const GI_RAY_COUNT = 16;

export function sceneTriangles(vertices, maxTriangles = GI_MAX_TRIANGLES) {
  if (!(vertices instanceof Float32Array) || vertices.length < 33 || vertices.length % 33 !== 0) {
    throw Error("invalid BE2/BEM3 VBO for GI triangles");
  }
  const count = Math.min(vertices.length / 33, maxTriangles);
  const out = new Float32Array(count * 16);
  for (let i = 0; i < count; i++) {
    const o = i * 33, d = i * 16;
    for (const [src, dst] of [[0, 0], [11, 4], [22, 8]]) {
      for (let k = 0; k < 3; k++) out[d + dst + k] = vertices[o + src + k];
      out[d + dst + 3] = 1;
    }
    const rgb = vertices[o + 6];
    const r = (Math.floor(rgb / 65536) % 256) / 255;
    const g = (Math.floor(rgb / 256) % 256) / 255;
    const b = (rgb % 256) / 255;
    out[d + 12] = r; out[d + 13] = g; out[d + 14] = b; out[d + 15] = 1;
  }
  return {data: out, count};
}

export function packParams({grid, boundsMin, boundsMax, sun, rays = GI_RAY_COUNT, bounceGain = 0.9}) {
  const buf = new ArrayBuffer(80);
  const u = new Uint32Array(buf), f = new Float32Array(buf);
  u.set([grid[0], grid[1], grid[2], grid[3]], 0);
  f.set([...boundsMin, 0], 4);
  f.set([...boundsMax, 0], 8);
  f.set([...sun, 0.6], 12);
  f.set([rays, bounceGain, 0.12, 0.28], 16);
  return buf;
}

export async function createComputeGi(device, shader, options = {}) {
  if (!device || typeof shader !== "string") throw Error("missing WebGPU compute GI inputs");
  const module = device.createShaderModule({code: shader});
  if (module.getCompilationInfo) {
    const info = await module.getCompilationInfo();
    const errors = info.messages.filter(m => m.type === "error");
    if (errors.length) throw Error("compute GI shader: " + errors.map(e => `${e.lineNum}:${e.message}`).join(" | "));
  }
  const pipeline = await device.createComputePipelineAsync({layout: "auto", compute: {module, entryPoint: "main"}});
  return new ComputeGi(device, pipeline, options);
}

export class ComputeGi {
  constructor(device, pipeline, options = {}) {
    this.device = device;
    this.pipeline = pipeline;
    this.grid = options.grid || [8, 4, 8];
    this.boundsMin = options.boundsMin || [-2.5, -1.0, -2.5];
    this.boundsMax = options.boundsMax || [2.5, 2.5, 2.5];
    this.sun = options.sun || [0.35, 0.9, 0.25];
    this.rays = options.rays || GI_RAY_COUNT;
    this.bounceGain = options.bounceGain ?? 0.9;
    this.probeCount = this.grid[0] * this.grid[1] * this.grid[2];
    this.triBuffer = null;
    this.probeBuffer = device.createBuffer({size: this.probeCount * 32,
      usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST});
    this.paramsBuffer = device.createBuffer({size: 80, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
    this.uploadTriangles(options.vertices || null);
    this.destroyed = false;
  }

  uploadTriangles(vertices) {
    if (!vertices) return 0;
    const {data, count} = sceneTriangles(vertices);
    this.triBuffer?.destroy();
    this.triBuffer = this.device.createBuffer({size: Math.max(64, data.byteLength),
      usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
    this.device.queue.writeBuffer(this.triBuffer, 0, data);
    this.triangleCount = count;
    return count;
  }

  updateSun(sun) {
    if (sun && sun.length === 3 && sun.every(Number.isFinite)) this.sun = sun;
  }

  dispatch(encoder) {
    if (this.destroyed) throw Error("compute GI destroyed");
    if (!this.triBuffer) throw Error("compute GI has no triangles");
    const params = packParams({
      grid: [this.grid[0], this.grid[1], this.grid[2], this.triangleCount],
      boundsMin: this.boundsMin, boundsMax: this.boundsMax, sun: this.sun,
      rays: this.rays, bounceGain: this.bounceGain,
    });
    this.device.queue.writeBuffer(this.paramsBuffer, 0, params);
    const pass = encoder.beginComputePass();
    pass.setPipeline(this.pipeline);
    pass.setBindGroup(0, this.bindGroup());
    pass.dispatchWorkgroups(Math.ceil(this.probeCount / 64));
    pass.end();
    return {probes: this.probeCount, triangles: this.triangleCount, rays: this.rays};
  }

  bindGroup() {
    if (!this.cachedBind || this.cachedTri !== this.triBuffer) {
      this.cachedTri = this.triBuffer;
      this.cachedBind = this.device.createBindGroup({layout: this.pipeline.getBindGroupLayout(0), entries: [
        {binding: 0, resource: {buffer: this.paramsBuffer}},
        {binding: 1, resource: {buffer: this.triBuffer}},
        {binding: 2, resource: {buffer: this.probeBuffer}},
      ]});
    }
    return this.cachedBind;
  }

  async readProbes() {
    const buffer = this.device.createBuffer({size: this.probeCount * 32,
      usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
    const encoder = this.device.createCommandEncoder();
    encoder.copyBufferToBuffer(this.probeBuffer, 0, buffer, 0, buffer.size);
    this.device.queue.submit([encoder.finish()]);
    await buffer.mapAsync(GPUMapMode.READ);
    const out = new Float32Array(buffer.getMappedRange()).slice();
    buffer.unmap(); buffer.destroy();
    return out;
  }

  destroy() {
    if (this.destroyed) return;
    this.destroyed = true;
    this.triBuffer?.destroy();
    this.probeBuffer.destroy();
    this.paramsBuffer.destroy();
  }
}

export async function fetchShader(url = "./lumen_gi.wgsl") {
  const res = await fetch(url);
  if (!res.ok) throw Error("cannot load compute GI shader: " + url);
  return res.text();
}
