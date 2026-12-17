// Test only: observe the submitted pass and read the actual WebGPU target.
export function observe() {
  const configure=GPUCanvasContext.prototype.configure;
  GPUCanvasContext.prototype.configure=function(options) {
    return configure.call(this,{...options,usage:GPUTextureUsage.RENDER_ATTACHMENT|GPUTextureUsage.COPY_SRC});
  };
  const pipelines=new Map();
  let render,clock=0,active,depth=null,draws=[];
  const schedule=globalThis.requestAnimationFrame;
  globalThis.requestAnimationFrame=function(fn) {
    if (fn.name!=="render") return schedule.call(this,fn);
    render=fn;
    globalThis.scheduled=true;
    return 1;
  };
  const create=GPUDevice.prototype.createRenderPipelineAsync;
  GPUDevice.prototype.createRenderPipelineAsync=async function(desc) {
    const p=await create.call(this,desc);
    if (desc.vertex.entryPoint==="particleVertex") {
      pipelines.set(p,desc.depthStencil?.depthCompare??"none");
      if (desc.depthStencil?.depthWriteEnabled || desc.vertex.buffers[0].stepMode!=="instance" ||
          desc.vertex.buffers[0].arrayStride!==32) throw Error("Unexpected particle pipeline");
    }
    return p;
  };
  const pass=GPURenderPassEncoder.prototype,set=pass.setPipeline,draw=pass.draw;
  pass.setPipeline=function(p){active=p;return set.call(this,p);};
  pass.draw=function(vertices,count=1,...rest){
    if (pipelines.has(active)) depth=pipelines.get(active);
    draws.push({vertices,count,particle:pipelines.has(active)});
    return draw.call(this,vertices,count,...rest);
  };
  function run(ms) {
    if (!render || document.hidden) throw Error("Player did not request a frame");
    const next=render;
    render=undefined;
    draws=[];depth=null;
    next(clock+=ms);
    if (!render) throw Error(document.querySelector("output").textContent||"Player stopped");
  }
  globalThis.upgrade=async()=>{
    // Advance the real game without readback fences until its first level-up.
    const {uniforms,device}=observed;
    for (let i=0;i<265 && uniforms[30]===0;i++) {
      run(134);
      if (i%16===15) await device.queue.onSubmittedWorkDone();
    }
    if (uniforms[30]!==1) throw Error("No upgrade prompt");
    return uniforms[28];
  };
  globalThis.capture=async({ms,collect,png})=>{
    run(ms);
    const {project,uniforms,context,device,format}=observed;
    const fx=project.particles;
    const texture=context.getCurrentTexture();
    const {width,height}=texture;
    if (width!==960 || height!==540 || !["rgba8unorm","bgra8unorm"].includes(format))
      throw Error("Unexpected surface "+[width,height,format]);
    // 960 * 4 already meets WebGPU's 256-byte row alignment.
    const dst=device.createBuffer({size:width*height*4,usage:GPUBufferUsage.COPY_DST|GPUBufferUsage.MAP_READ});
    try {
      const encoder=device.createCommandEncoder();
      encoder.copyTextureToBuffer({texture},{buffer:dst,bytesPerRow:width*4},[width,height]);
      device.queue.submit([encoder.finish()]);
      await dst.mapAsync(GPUMapMode.READ);
      const pixels=new Uint8Array(dst.getMappedRange());
      if (format==="bgra8unorm") for (let i=0;i<pixels.length;i+=4) {
        const b=pixels[i];pixels[i]=pixels[i+2];pixels[i+2]=b;
      }
      const hash=await crypto.subtle.digest("SHA-256",pixels);
      const sample={draws,depth,pose:Array.from(uniforms.slice(28,44)),mode:fx?.mode??0,
        tick:fx?.tick(),hash:fx?.hash(),instances:fx?.count,
        sha256:Array.from(new Uint8Array(hash),b=>b.toString(16).padStart(2,"0")).join("")};
      if (collect) sample.raw=pixels.toBase64();
      if (png) {
        // Encode the GPU readback itself, without DOM buttons or overlays.
        const image=new OffscreenCanvas(width,height);
        image.getContext("2d").putImageData(new ImageData(new Uint8ClampedArray(pixels),width,height),0,0);
        sample.png=new Uint8Array(await (await image.convertToBlob()).arrayBuffer()).toBase64();
      }
      return sample;
    } finally {dst.destroy();}
  };
}
