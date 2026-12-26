'use strict';
const {createPost}=require('./post.js');

// Same sprite stream and pipeline as web/player.mjs. The host has no fetch or
// shader asset loader: embed web/sprites.wgsl directly in the CommonJS module.
const shader=`// Ordered, straight-alpha quads. All atlas IDs, placements, animation,
// tint and HUD primitives are emitted by the project, not the host.
// tile >= 4096 selects a full-resolution HD layer from hdMap.
@group(0) @binding(0) var<uniform> viewport: vec2f;
@group(0) @binding(1) var atlas: texture_2d<f32>;
@group(0) @binding(2) var hdMap: texture_2d_array<f32>;
@group(0) @binding(3) var hdSampler: sampler;

struct Sprite {
  @builtin(position) position: vec4f,
  @location(0) uv: vec2f,
  @location(1) @interpolate(flat) origin: vec2i,
  @location(2) @interpolate(flat) tint: vec4f,
  @location(3) @interpolate(flat) hdLayer: i32,
}

@vertex fn vertex(@builtin(vertex_index) index: u32,
                  @location(0) rect: vec4f,
                  @location(1) style: vec4f) -> Sprite {
  let uv = array(vec2f(0,0),vec2f(1,0),vec2f(0,1),
                 vec2f(0,1),vec2f(1,0),vec2f(1,1))[index];
  let delta = (uv-0.5) * abs(rect.zw) * viewport;
  let c = cos(style.w);
  let s = sin(style.w);
  let center = rect.xy + mat2x2f(c,s,-s,c)*delta / viewport;
  let tile = i32(style.x);
  let rgb = u32(style.y);
  var out: Sprite;
  out.position = vec4f(center*vec2f(2,-2)+vec2f(-1,1),0,1);
  out.uv = vec2f(select(uv.x,1.0-uv.x,rect.z<0.0),uv.y);
  out.origin = vec2i(tile%16,tile/16)*32;
  out.hdLayer = select(-1,tile-4096,tile>=4096);
  out.tint = vec4f(vec3f(f32(rgb>>16u),f32((rgb>>8u)&255u),f32(rgb&255u))/255.0, style.z);
  return out;
}

@fragment fn fragment(in: Sprite) -> @location(0) vec4f {
  if (in.hdLayer>=0) {
    return textureSampleLevel(hdMap,hdSampler,in.uv,in.hdLayer,0.0)*in.tint;
  }
  let p = clamp(vec2i(floor(in.uv*32.0+vec2f(1.0/8192.0))),vec2i(0),vec2i(31));
  return textureLoad(atlas,in.origin+p,0) * in.tint;
}
`;

// GPUBufferUsage / GPUTextureUsage aren't always published as global objects.
const bufferUsage={COPY_DST:8,VERTEX:32,UNIFORM:64};
const textureUsage={COPY_SRC:1,COPY_DST:2,TEXTURE_BINDING:4,RENDER_ATTACHMENT:16};

async function findGPU(api, override=null) {
  const usable=gpu=>gpu && typeof gpu.requestAdapter==='function';
  if (usable(override)) return {gpu:override,source:api.__beGpuSource || 'capability.probe()'};
  if (typeof api.getGPU==='function') {
    const gpu=await api.getGPU();
    if (usable(gpu)) return {gpu,source:'api.getGPU()'};
  }
  const direct=api.gpu;
  if (usable(direct)) return {gpu:direct,source:'api.gpu'};
  if (typeof GameGlobal!=='undefined' && GameGlobal.navigator && usable(GameGlobal.navigator.gpu))
    return {gpu:GameGlobal.navigator.gpu,source:'GameGlobal.navigator.gpu'};
  if (typeof globalThis!=='undefined' && globalThis.navigator && usable(globalThis.navigator.gpu))
    return {gpu:globalThis.navigator.gpu,source:'globalThis.navigator.gpu'};
  throw Error('Mini-game WebGPU unavailable: no GPU.requestAdapter');
}

function fit(info,width,height,limit) {
  const w=info.windowWidth || info.screenWidth, h=info.windowHeight || info.screenHeight;
  const dpr=info.pixelRatio===undefined ? 1 : info.pixelRatio;
  if (![w,h,dpr,width,height].every(n=>Number.isFinite(n) && n>0))
    throw Error('Invalid mini-game dimensions');
  const scale=Math.min(dpr,limit/w,limit/h);
  const bw=Math.max(1,Math.round(w*scale)), bh=Math.max(1,Math.round(h*scale));
  const zoom=Math.min(bw/width,bh/height);
  const vw=Math.max(1,Math.round(width*zoom)), vh=Math.max(1,Math.round(height*zoom));
  const left=Math.floor((bw-vw)/2), top=Math.floor((bh-vh)/2);
  return {bw,bh,left,top,vw,vh,x:left*w/bw,y:top*h/bh,width:vw*w/bw,height:vh*h/bh};
}

function spritePipeline(device,format) {
  const module=device.createShaderModule({code:shader});
  const descriptor={
    layout:'auto',
    vertex:{module,entryPoint:'vertex',buffers:[
      {arrayStride:32,stepMode:'instance',attributes:[
        {shaderLocation:0,offset:0,format:'float32x4'},
        {shaderLocation:1,offset:16,format:'float32x4'}
      ]}
    ]},
    fragment:{module,entryPoint:'fragment',targets:[{format,blend:{
      color:{srcFactor:'src-alpha',dstFactor:'one-minus-src-alpha'},
      alpha:{srcFactor:'one',dstFactor:'one-minus-src-alpha'}
    }}]},
    primitive:{topology:'triangle-list',cullMode:'none'}
  };
  return typeof device.createRenderPipelineAsync==='function'
    ? device.createRenderPipelineAsync(descriptor) : device.createRenderPipeline(descriptor);
}

async function createRenderer(api,canvas,image,width,height,onError,volume,hd=null,probeGpu=null,probeAdapter=null) {
  const bytes=ArrayBuffer.isView(image) && image.BYTES_PER_ELEMENT===1;
  if (bytes ? image.byteLength!==512*512*4 : !image || image.width!==512 || image.height!==512)
    throw Error('Expected a 512x512 sprite atlas');
  if (![width,height].every(n=>Number.isInteger(n) && n>0 && n<=65536))
    throw Error('Invalid game design resolution');
  const {gpu,source}=await findGPU(api,probeGpu);
  const adapter=probeAdapter || await gpu.requestAdapter();
  if (!adapter || typeof adapter.requestDevice!=='function') throw Error('Mini-game WebGPU adapter unavailable');
  if (typeof gpu.getPreferredCanvasFormat!=='function')
    throw Error('Mini-game WebGPU preferred format unavailable');
  const format=gpu.getPreferredCanvasFormat();
  const device=await adapter.requestDevice();
  if (!device) throw Error('Mini-game WebGPU device unavailable');

  let closed=false,ready=false,lost=false,configured=false,failure;
  let view,instances,viewport,atlas,hdTexture,hdSampler,bindGroup,pipeline,post,sceneView;
  let draws=0,uploads=0,hdLoaded=0,batchSize=0;
  let interrupt;
  const interrupted=new Promise(resolve=>{interrupt=resolve;});
  const cleanup=[()=>device.destroy()];
  function close() {
    if (closed) return;
    closed=true;
    while (cleanup.length) {
      try {cleanup.pop()();}
      catch (error) {console.warn('Mini-game WebGPU cleanup:',error);}
    }
  }
  function fail(error) {
    if (closed) return;
    failure=error;
    close();
    if (!ready) interrupt();
    else if (onError) onError(error);
  }
  function checkOpen() {
    if (closed) throw failure || Error('Mini-game WebGPU renderer closed');
  }
  function keep(resource) {
    cleanup.push(()=>resource.destroy());
    return resource;
  }
  function stats() {
    return {backend:'webgpu',source,draws,uploads,lost,postDraws:post ? draws : 0,
      hdLayers:hd ? hd.layers : 0,hdLoaded};
  }
  try {
    // A lost device invalidates every resource, including the cached batch.
    // Terminate the session once; a new start() obtains a fresh adapter.
    if (!device.lost || typeof device.lost.then!=='function')
      throw Error('Mini-game WebGPU device missing loss notification');
    device.lost.then((info={})=>{
      if (closed) return;
      lost=true;
      fail(Error('Mini-game WebGPU device lost: '+(info.message || info.reason || 'unknown')));
    });
    if (device.addEventListener && device.removeEventListener) {
      const report=event=>fail(Error('Mini-game WebGPU error: '+event.error.message));
      device.addEventListener('uncapturederror',report);
      cleanup.push(()=>device.removeEventListener('uncapturederror',report));
    }
    const limit=Math.min(device.limits && device.limits.maxTextureDimension2D,4096);
    if (!(limit>=512)) throw Error('Mini-game WebGPU texture limit below 512');
    const scoped=device.pushErrorScope && device.popErrorScope;
    if (scoped) device.pushErrorScope('validation');
    // A native driver can stop resolving pipeline/scope promises after loss.
    pipeline=await Promise.race([spritePipeline(device,format),interrupted]);
    checkOpen();
    viewport=keep(device.createBuffer({size:8,usage:bufferUsage.UNIFORM|bufferUsage.COPY_DST}));
    instances=keep(device.createBuffer({size:1024*32,usage:bufferUsage.VERTEX|bufferUsage.COPY_DST}));
    device.queue.writeBuffer(viewport,0,new Float32Array([width,height]));
    const size=[512,512,1];
    atlas=keep(device.createTexture({size,format:'rgba8unorm',
      usage:textureUsage.TEXTURE_BINDING|textureUsage.COPY_DST|textureUsage.RENDER_ATTACHMENT}));
    if (bytes) {
      device.queue.writeTexture({texture:atlas},image,{bytesPerRow:2048},size);
    } else {
      if (typeof device.queue.copyExternalImageToTexture!=='function')
        throw Error('Mini-game WebGPU image upload unavailable');
      device.queue.copyExternalImageToTexture({source:image,flipY:false},
        {texture:atlas,premultipliedAlpha:false},size);
    }
    if (typeof device.createSampler!=='function')
      throw Error('Mini-game WebGPU sampler unavailable');
    hdSampler=device.createSampler({label:'BlackEngine HD layers',
      magFilter:'linear',minFilter:'linear',addressModeU:'clamp-to-edge',addressModeV:'clamp-to-edge'});
    if (hd) {
      if (![hd.width,hd.height,hd.layers].every(n=>Number.isInteger(n) && n>0) ||
          hd.width>limit || hd.height>limit || hd.layers<1 || hd.layers>64)
        throw Error('Invalid mini-game HD layer table');
      hdTexture=keep(device.createTexture({label:'BlackEngine HD layers',size:[hd.width,hd.height,hd.layers],
        format:'rgba8unorm',usage:textureUsage.TEXTURE_BINDING|textureUsage.COPY_DST|textureUsage.RENDER_ATTACHMENT}));
      if (typeof device.queue.copyExternalImageToTexture!=='function')
        throw Error('Mini-game WebGPU image upload unavailable');
    } else {
      hdTexture=keep(device.createTexture({label:'BlackEngine HD fallback',size:[1,1,1],
        format:'rgba8unorm',usage:textureUsage.TEXTURE_BINDING|textureUsage.COPY_DST}));
      device.queue.writeTexture({texture:hdTexture},new Uint8Array([255,255,255,255]),{bytesPerRow:4,rowsPerImage:1},[1,1,1]);
    }
    bindGroup=device.createBindGroup({layout:pipeline.getBindGroupLayout(0),entries:[
      {binding:0,resource:{buffer:viewport}},
      {binding:1,resource:atlas.createView()},
      {binding:2,resource:hdTexture.createView({dimension:'2d-array'})},
      {binding:3,resource:hdSampler}
    ]});
    if (volume && volume.enabled) {
      // Loss can win the race before async pipeline creation completes.
      // Never retain a late result after close() drained the cleanup stack.
      const pending=createPost(device,format,volume).then(resource=>{
        if (closed) resource.destroy();
        else return keep(resource);
      });
      post=await Promise.race([pending,interrupted]);
      checkOpen();
    }
    if (scoped) {
      const error=await Promise.race([device.popErrorScope(),interrupted]);
      checkOpen();
      if (error) throw Error('Mini-game WebGPU renderer setup failed: '+error.message);
    }

    // Binding a context may lock the only on-screen canvas to that API.
    // Prepare the device, shaders and atlas before claiming the canvas.
    const context=canvas.getContext('webgpu');
    if (!context || typeof context.configure!=='function') throw Error('Mini-game WebGPU canvas context unavailable');
    function resize(info) {
      checkOpen();
      const v=fit(info,width,height,limit);
      if (!configured || canvas.width!==v.bw || canvas.height!==v.bh) {
        if (canvas.width!==v.bw) canvas.width=v.bw;
        if (canvas.height!==v.bh) canvas.height=v.bh;
        if (!configured) cleanup.push(()=>context.unconfigure());
        context.configure({device,format,alphaMode:'opaque',
          usage:textureUsage.RENDER_ATTACHMENT|textureUsage.COPY_SRC});
        configured=true;
      }
      // Some hosts resize the backing canvas before notifying the session.
      if (post) sceneView=post.target(v.bw,v.bh);
      view=v;
      return v;
    }
    function draw(src,start,count,refresh) {
      checkOpen();
      if (!view) throw Error('Mini-game WebGPU viewport not configured');
      if (!Number.isInteger(count) || count<1 || count>1024 || (!refresh && count!==batchSize))
        throw Error('Invalid Wang sprite batch');
      if (refresh) {
        if (!Number.isInteger(start) || start<0 || !ArrayBuffer.isView(src) ||
            src.BYTES_PER_ELEMENT!==4 || start+count*8>src.length)
          throw Error('Invalid Wang sprite buffer');
        // Offsets here are Float32 elements, not bytes. Never retain a Wang
        // heap view across calls: the module can grow memory each tick.
        device.queue.writeBuffer(instances,0,src,start,count*8);
        batchSize=count;
        uploads++;
      }
      const encoder=device.createCommandEncoder();
      const canvasView=context.getCurrentTexture().createView();
      const pass=encoder.beginRenderPass({colorAttachments:[{
        view:post ? sceneView : canvasView,clearValue:[0,0,0,1],loadOp:'clear',storeOp:'store'
      }]});
      pass.setViewport(view.left,view.top,view.vw,view.vh,0,1);
      pass.setScissorRect(view.left,view.top,view.vw,view.vh);
      pass.setPipeline(pipeline);
      pass.setBindGroup(0,bindGroup);
      pass.setVertexBuffer(0,instances);
      pass.draw(6,count);
      pass.end();
      if (post) post.draw(encoder,canvasView,view);
      device.queue.submit([encoder.finish()]);
      draws++;
    }
    async function setHdLayer(layer,source) {
      checkOpen();
      if (!hd || !hdTexture) throw Error('No HD layer table');
      if (!Number.isInteger(layer) || layer<0 || layer>=hd.layers) throw Error('Invalid HD layer index');
      if (!source || typeof source!=='object') throw Error('Invalid HD layer source');
      if (source.image) {
        if (source.image.width!==hd.width || source.image.height!==hd.height)
          throw Error('Invalid mini-game HD layer image');
      } else if (!ArrayBuffer.isView(source.pixels) || source.pixels.BYTES_PER_ELEMENT!==1 ||
                 source.pixels.length!==hd.width*hd.height*4) {
        throw Error('Invalid mini-game HD layer pixels');
      }
      const scoped=device.pushErrorScope && device.popErrorScope;
      if (scoped) device.pushErrorScope('validation');
      if (source.image) {
        device.queue.copyExternalImageToTexture({source:source.image,flipY:false},
          {texture:hdTexture,origin:[0,0,layer],premultipliedAlpha:false},[hd.width,hd.height,1]);
      } else {
        let bytes=source.pixels,bytesPerRow=hd.width*4;
        if (bytesPerRow%256) {
          const stride=Math.ceil(bytesPerRow/256)*256;
          const padded=new Uint8Array(stride*hd.height);
          for (let y=0;y<hd.height;y++) padded.set(bytes.subarray(y*bytesPerRow,(y+1)*bytesPerRow),y*stride);
          bytes=padded;bytesPerRow=stride;
        }
        device.queue.writeTexture({texture:hdTexture,origin:[0,0,layer]},bytes,
          {bytesPerRow,rowsPerImage:hd.height},[hd.width,hd.height,1]);
      }
      if (scoped) {
        const error=await Promise.race([device.popErrorScope(),interrupted]);
        checkOpen();
        if (error) throw Error('HD layer upload failed: '+(error.message||error));
      }
      hdLoaded++;
    }
    ready=true;
    return {resize,draw,setHdLayer,close,stats};
  } catch (error) {
    close();
    throw failure || error;
  }
}

module.exports={createRenderer,fit};
