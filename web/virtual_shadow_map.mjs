// Minimal real WebGPU Virtual Shadow Map atlas path:
//   1. page render passes write caster depth into physical atlas slots;
//   2. a sampling pass resolves virtual pages through a page table and
//      compares receiver depth with atlas depth.
// The light projection is a 2D page/world mapping used as an engine GPU
// reference; 3D directional-light clipmaps and cache invalidation are separate.
const ATLAS_VERTEX = `@vertex
fn vertex(@location(0) position: vec3f) -> @builtin(position) vec4f {
    return vec4f(position, 1.0);
}`;

const SAMPLE_SHADER = `@group(0) @binding(0) var atlasDepth: texture_depth_2d;
@group(0) @binding(1) var<storage, read> pageTable: array<u32>;

struct Out {
    @builtin(position) position: vec4f,
    @location(0) uv: vec2f,
}

@vertex
fn vertex(@builtin(vertex_index) index: u32) -> Out {
    var positions = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
    let p = positions[index];
    var out: Out;
    out.position = vec4f(p, 0.0, 1.0);
    out.uv = vec2f(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
    return out;
}

@fragment
fn fragment(input: Out) -> @location(0) vec4f {
    let uv = clamp(input.uv, vec2f(0.0), vec2f(0.999999));
    let page = vec2u(u32(floor(uv.x * 2.0)), u32(floor(uv.y * 2.0)));
    let pageIndex = page.x + page.y * 2u;
    let slot = pageTable[pageIndex];
    if (slot == 4294967295u) {
        return vec4f(0.8, 0.8, 0.8, 1.0);
    }
    let local = fract(uv * 2.0);
    let pixel = vec2<i32>(i32(f32(slot) * 32.0 + local.x * 32.0), i32(local.y * 32.0));
    let occluder = textureLoad(atlasDepth, pixel, 0);
    let receiver = 0.8;
    if (receiver > occluder + 0.01) {
        return vec4f(0.1, 0.1, 0.1, 1.0);
    }
    return vec4f(0.8, 0.8, 0.8, 1.0);
}`;

export class VirtualShadowMapAtlas {
  constructor(device, format = "rgba8unorm") {
    this.device = device;
    this.format = format;
    this.pageSize = 32;
    this.virtualPages = 2; // 2x2 virtual pages, two mapped to two physical slots
    this.destroyed = false;
    // Virtual page 0 -> slot 0; page 1/2 unmapped; page 3 -> slot 1.
    this.pageTable = device.createBuffer({size: 16, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
    device.queue.writeBuffer(this.pageTable, 0, new Uint32Array([0, 0xffffffff, 0xffffffff, 1]));
    // Caster quad in page-local NDC [-0.5, 0.5]^2 at depth 0.4.
    this.vertices = device.createBuffer({size: 6 * 12, usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST});
    const v = new Float32Array([
      -0.5, -0.5, 0.4, 0.5, -0.5, 0.4, -0.5, 0.5, 0.4,
      -0.5, 0.5, 0.4, 0.5, -0.5, 0.4, 0.5, 0.5, 0.4,
    ]);
    device.queue.writeBuffer(this.vertices, 0, v);
    this.atlas = device.createTexture({size: [64, 32], format: "depth32float",
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING});
    this.atlasView = this.atlas.createView();
  }

  async init() {
    const vertexModule = this.device.createShaderModule({code: ATLAS_VERTEX});
    const sampleModule = this.device.createShaderModule({code: SAMPLE_SHADER});
    if (sampleModule.getCompilationInfo) {
      const info = await sampleModule.getCompilationInfo();
      const errors = info.messages.filter(m => m.type === "error");
      if (errors.length) throw Error("VSM sample shader: " + errors.map(e => `${e.lineNum}:${e.message}`).join(" | "));
    }
    // Depth-only page pass: no color attachment, depth compare LESS.
    this.pagePipeline = await this.device.createRenderPipelineAsync({
      layout: "auto",
      vertex: {module: vertexModule, entryPoint: "vertex", buffers: [{arrayStride: 12, attributes: [{shaderLocation: 0, offset: 0, format: "float32x3"}]}]},
      primitive: {topology: "triangle-list", cullMode: "none"},
      depthStencil: {format: "depth32float", depthWriteEnabled: true, depthCompare: "less"},
    });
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
        {binding: 1, resource: {buffer: this.pageTable}},
      ],
    });
    return this;
  }

  encode(encoder, targetView, clear = [0, 0, 0, 1]) {
    if (this.destroyed) throw Error("VSM atlas destroyed");
    // Page render 0: clear the whole atlas and fill slot 0.
    let pass = encoder.beginRenderPass({
      colorAttachments: [],
      depthStencilAttachment: {view: this.atlasView, depthClearValue: 1.0, depthLoadOp: "clear", depthStoreOp: "store"},
    });
    pass.setPipeline(this.pagePipeline);
    pass.setVertexBuffer(0, this.vertices);
    pass.setViewport(0, 0, 32, 32, 0, 1);
    pass.setScissorRect(0, 0, 32, 32);
    pass.draw(6, 1, 0, 0);
    pass.end();
    // Page render 1: load atlas, fill slot 1.
    pass = encoder.beginRenderPass({
      colorAttachments: [],
      depthStencilAttachment: {view: this.atlasView, depthClearValue: 1.0, depthLoadOp: "load", depthStoreOp: "store"},
    });
    pass.setPipeline(this.pagePipeline);
    pass.setVertexBuffer(0, this.vertices);
    pass.setViewport(32, 0, 32, 32, 0, 1);
    pass.setScissorRect(32, 0, 32, 32);
    pass.draw(6, 1, 0, 0);
    pass.end();
    // Sampling pass writes final lit/shadowed picture.
    pass = encoder.beginRenderPass({
      colorAttachments: [{view: targetView, clearValue: {r: clear[0], g: clear[1], b: clear[2], a: clear[3]}, loadOp: "clear", storeOp: "store"}],
    });
    pass.setPipeline(this.samplePipeline);
    pass.setBindGroup(0, this.sampleBind);
    pass.draw(3, 1, 0, 0);
    pass.end();
    return encoder;
  }

  render(targetView) {
    const encoder = this.device.createCommandEncoder();
    this.encode(encoder, targetView);
    this.device.queue.submit([encoder.finish()]);
  }

  destroy() {
    if (this.destroyed) return;
    this.destroyed = true;
    this.atlas.destroy();
    this.pageTable.destroy();
    this.vertices.destroy();
  }
}

export async function createVirtualShadowMapAtlas(device, format = "rgba8unorm") {
  const atlas = new VirtualShadowMapAtlas(device, format);
  return atlas.init();
}
