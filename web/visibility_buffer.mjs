// Visibility-buffer cluster raster + deferred resolve + 8x8 tile mask.
// Uses the baked VirtualGeometry indirect draw list (firstInstance = slot) so
// each rasterized triangle writes its visible cluster id into r32uint + depth.
export async function defaultShader(url = "./visibility_buffer.wgsl") {
  const res = await fetch(url);
  if (!res.ok) throw Error("cannot load visibility buffer shader: " + url);
  return res.text();
}

export async function createVisibilityBuffer(device, format, shader, options) {
  const mod = device.createShaderModule({code: shader});
  if (mod.getCompilationInfo) {
    const info = await mod.getCompilationInfo();
    const errors = info.messages.filter(m => m.type === "error");
    if (errors.length) throw Error("visibility buffer shader: " + errors.map(e => `${e.lineNum}:${e.message}`).join(" | "));
  }
  const vbPipeline = await device.createRenderPipelineAsync({
    layout: "auto",
    vertex: {module: mod, entryPoint: "vb_vertex", buffers: [
      {arrayStride: 12, attributes: [{shaderLocation: 0, offset: 0, format: "float32x3"}]},
    ]},
    fragment: {module: mod, entryPoint: "vb_fragment", targets: [{format: "r32uint"}]},
    primitive: {topology: "triangle-list", cullMode: "none"},
    depthStencil: {format: "depth32float", depthWriteEnabled: true, depthCompare: "less"},
  });
  const resolvePipeline = await device.createRenderPipelineAsync({
    layout: "auto",
    vertex: {module: mod, entryPoint: "resolve_vertex"},
    fragment: {module: mod, entryPoint: "resolve_fragment", targets: [{format}]},
    primitive: {topology: "triangle-list", cullMode: "none"},
  });
  const maskPipeline = await device.createComputePipelineAsync({layout: "auto", compute: {module: mod, entryPoint: "mask"}});
  return new VisibilityBuffer(device, vbPipeline, resolvePipeline, maskPipeline, options);
}

export class VisibilityBuffer {
  constructor(device, vbPipeline, resolvePipeline, maskPipeline, options) {
    this.device = device;
    this.vbPipeline = vbPipeline;
    this.resolvePipeline = resolvePipeline;
    this.maskPipeline = maskPipeline;
    this.cameraBuffer = options.cameraBuffer;
    this.visibleIds = options.visibleIds;
    this.width = 0;
    this.height = 0;
    this.destroyed = false;
    this.vbBind = device.createBindGroup({layout: vbPipeline.getBindGroupLayout(0), entries: [
      {binding: 0, resource: {buffer: this.cameraBuffer}},
      {binding: 1, resource: {buffer: this.visibleIds}},
    ]});
    this.resize(options.width || 64, options.height || 64);
  }

  resize(width, height) {
    if (this.width === width && this.height === height) return;
    this.visTexture?.destroy();
    this.depthTexture?.destroy();
    // Keep maskParams/maskBuffer stable: the VG cull bind group references
    // them across resizes.
    this.width = Math.max(1, Math.round(width));
    this.height = Math.max(1, Math.round(height));
    this.tilesX = Math.ceil(this.width / 8);
    this.tilesY = Math.ceil(this.height / 8);
    this.visTexture = this.device.createTexture({size: [this.width, this.height], format: "r32uint",
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING});
    this.depthTexture = this.device.createTexture({size: [this.width, this.height], format: "depth32float",
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING});
    this.resolveBind = this.device.createBindGroup({layout: this.resolvePipeline.getBindGroupLayout(0), entries: [
      {binding: 0, resource: this.visTexture.createView()},
      {binding: 1, resource: this.depthTexture.createView()},
    ]});
    const maxTiles = Math.ceil(this.device.limits.maxTextureDimension2D / 8) ** 2;
    if (!this.maskParams) this.maskParams = this.device.createBuffer({size: 16, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
    this.device.queue.writeBuffer(this.maskParams, 0, new Uint32Array([this.tilesX, this.tilesY, this.width, this.height]));
    if (!this.maskBuffer) this.maskBuffer = this.device.createBuffer({size: Math.max(4, maxTiles * 4),
      usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST});
    // First frame sees every tile occupied (conservative); later frames read
    // the previous frame's occupancy written by the mask compute pass.
    this.device.queue.writeBuffer(this.maskBuffer, 0, new Uint32Array(this.tilesX * this.tilesY).fill(1));
    this.maskBind = this.device.createBindGroup({layout: this.maskPipeline.getBindGroupLayout(0), entries: [
      {binding: 0, resource: {buffer: this.maskParams}},
      {binding: 1, resource: this.visTexture.createView()},
      {binding: 2, resource: {buffer: this.maskBuffer}},
    ]});
  }

  rebind(cameraBuffer, visibleIds) {
    this.cameraBuffer = cameraBuffer;
    this.visibleIds = visibleIds;
    this.vbBind = this.device.createBindGroup({layout: this.vbPipeline.getBindGroupLayout(0), entries: [
      {binding: 0, resource: {buffer: cameraBuffer}},
      {binding: 1, resource: {buffer: visibleIds}},
    ]});
  }

  encode(encoder, {vg, cameraData, targetView, load = true}) {
    if (this.destroyed) throw Error("visibility buffer destroyed");
    this.device.queue.writeBuffer(this.cameraBuffer, 0, cameraData);
    const pass = encoder.beginRenderPass({
      colorAttachments: [{view: this.visTexture.createView(), clearValue: {r: 0, g: 0, b: 0, a: 0},
        loadOp: "clear", storeOp: "store"}],
      depthStencilAttachment: {view: this.depthTexture.createView(), depthClearValue: 1.0,
        depthLoadOp: "clear", depthStoreOp: "store"},
    });
    pass.setPipeline(this.vbPipeline);
    pass.setBindGroup(0, this.vbBind);
    pass.setVertexBuffer(0, vg.vertex);
    pass.setIndexBuffer(vg.index, "uint32");
    pass.drawIndexedIndirect(vg.buffers.draws, 0, vg.count);
    pass.end();

    const maskPass = encoder.beginComputePass();
    maskPass.setPipeline(this.maskPipeline);
    maskPass.setBindGroup(0, this.maskBind);
    maskPass.dispatchWorkgroups(Math.ceil(this.tilesX * this.tilesY / 64));
    maskPass.end();

    const resolvePass = encoder.beginRenderPass({colorAttachments: [{view: targetView,
      clearValue: {r: 0.082, g: 0.129, b: 0.220, a: 1}, loadOp: load ? "load" : "clear", storeOp: "store"}]});
    resolvePass.setPipeline(this.resolvePipeline);
    resolvePass.setBindGroup(0, this.resolveBind);
    resolvePass.draw(3);
    resolvePass.end();
  }

  async readMask() {
    const size = this.tilesX * this.tilesY * 4;
    const buffer = this.device.createBuffer({size, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
    const encoder = this.device.createCommandEncoder();
    encoder.copyBufferToBuffer(this.maskBuffer, 0, buffer, 0, size);
    this.device.queue.submit([encoder.finish()]);
    await buffer.mapAsync(GPUMapMode.READ);
    const out = new Uint32Array(buffer.getMappedRange()).slice();
    buffer.unmap(); buffer.destroy();
    return out;
  }

  destroy() {
    if (this.destroyed) return;
    this.destroyed = true;
    this.visTexture.destroy();
    this.depthTexture.destroy();
    this.maskParams.destroy();
    this.maskBuffer.destroy();
  }
}
