// One native Wang instance per session. The host never simulates particles:
// the same ABI as the mobile players returns sorted clip-space billboards.
const maximum=4096, stride=8, matrixSize=16;
const code=`
struct Billboard {
  @builtin(position) position: vec4f,
  @location(0) corner: vec2f,
  @location(1) @interpolate(flat) tint: vec4f,
}

@vertex fn particleVertex(@builtin(vertex_index) id: u32,
                          @location(0) center: vec4f, @location(1) style: vec4f) -> Billboard {
  let corners = array<vec2f,6>(vec2f(-1,-1), vec2f(1,-1), vec2f(1,1),
                               vec2f(-1,-1), vec2f(1,1), vec2f(-1,1));
  let corner = corners[id];
  let rgb = u32(style.z);
  let color = vec3f(vec3u(rgb >> 16u, (rgb >> 8u) & 255u, rgb & 255u)) / 255.0;
  let xy = center.xy + corner * style.xy;
  let z = 0.5 * (center.z + center.w);
  return Billboard(vec4f(xy, z, center.w), corner, vec4f(color, style.w));
}

@fragment fn particleFragment(b: Billboard) -> @location(0) vec4f {
  let falloff = max(0.0, 1.0 - dot(b.corner,b.corner));
  return vec4f(b.tint.rgb,b.tint.a * falloff);
}
`;

export function createParticles(module,sprites) {
  let mode=module._BEParticlesMode();
  if (mode!==2 && (mode!==1 || sprites)) throw Error("invalid particle mode");
  let handle=module._BEParticlesCreate();
  if (!handle) throw Error("Wang particle creation failed");
  // Reserve one matrix and the complete output span. No per-frame malloc or
  // stale HEAPF32 view across a call that can grow WebAssembly memory.
  const vp=module._malloc((matrixSize+maximum*stride)*4);
  if (!vp) {
    module._BEParticlesDestroy(handle);
    throw Error("Wang particle allocation failed");
  }
  const dst=vp+matrixSize*4;
  let count=0, buffer, pending=0;
  function prepare(settings) {
    if (!handle || pending) throw Error("invalid particle staging lifetime");
    if (settings!==null) {
      if (!Array.isArray(settings) || settings.length!==10 ||
          settings.some(value=>!Number.isInteger(value) || (value|0)!==value) ||
          (sprites && !settings[1])) throw Error("invalid particle candidate");
      // Synchronous scratch reuse. draw() overwrites all 16 matrix words.
      new Int32Array(module.HEAPF32.buffer,vp,10).set(settings);
    }
    const next=module._BEParticlesCandidate(handle,settings===null ? 0 : vp);
    if (!next) throw Error("Wang particle preparation failed");
    const space=module._BEParticlesSpace(next);
    const expected=settings===null ? module._BEParticlesMode() : settings[0] ? 1+settings[1] : 0;
    if (space!==expected || ![0,1,2].includes(space) || (sprites && space===1)) {
      if (next!==handle) module._BEParticlesDestroy(next);
      throw Error("invalid Wang particle space");
    }
    pending=next;
    let done=false;
    return accepted=>{
      if (done || !handle) return;
      done=true;
      pending=0;
      if (next===handle) return;
      if (!accepted) { module._BEParticlesDestroy(next); return; }
      const old=handle;
      handle=next;
      mode=space;
      count=0;
      module._BEParticlesDestroy(old);
    };
  }
  function advance(ticks,buttons,speed,frame) {
    if (!handle || module._BEParticlesAdvance(handle,ticks,buttons,speed,frame)!==1)
      throw Error("Wang particle advance failed");
    // A 2D game can advance or reset while the worker commits IndexedDB.
    // Rebase the staged frame counter without consuming any particle ticks.
    if (sprites && pending && pending!==handle && module._BEParticlesAdvance(pending,0,0,0,frame)!==1)
      throw Error("Wang particle rebase failed");
  }
  // Borrowed view: use immediately, before the next call into Wang.
  function draw(width,height,uniforms) {
    if (!handle || uniforms.length<29) throw Error("missing particle camera");
    module.HEAPF32.set(uniforms.subarray(0,matrixSize),vp/4);
    const n=module._BEParticlesDraw(handle,vp,width,height,uniforms[28],dst);
    if (!Number.isInteger(n) || n<0 || n>maximum) throw Error("invalid Wang particle batch");
    count=n;
    return module.HEAPF32.subarray(dst/4,dst/4+n*stride);
  }
  async function createPass(device,format,samples=1) {
    const shader=device.createShaderModule({code});
    const createPipeline=depthCompare=>device.createRenderPipelineAsync({
      layout:"auto",
      multisample:{count:samples},
      vertex:{module:shader,entryPoint:"particleVertex",buffers:[{
        arrayStride:stride*4,stepMode:"instance",attributes:[
          {shaderLocation:0,offset:0,format:"float32x4"},
          {shaderLocation:1,offset:16,format:"float32x4"},
        ],
      }]},
      fragment:{module:shader,entryPoint:"particleFragment",targets:[{format,blend:{
        color:{srcFactor:"src-alpha",dstFactor:"one-minus-src-alpha"},
        alpha:{srcFactor:"one",dstFactor:"one-minus-src-alpha"},
      }}]},
      primitive:{topology:"triangle-list",cullMode:"none"},
      // A 3D Canvas uses the scene pass's existing depth attachment but
      // ignores it. A sprite pass does not have a depth attachment at all.
      depthStencil:sprites ? undefined : {
        format:"depth24plus",depthWriteEnabled:false,depthCompare,
      },
    });
    // Compile both depth policies before starting gameplay. A live space
    // switch then requires no new GPU work in the commit callback.
    const [world,canvas]=await Promise.all([sprites ? null : createPipeline("less-equal"),createPipeline("always")]);
    if (!handle || buffer) throw Error("invalid particle pass lifetime");
    buffer=device.createBuffer({size:maximum*stride*4,usage:GPUBufferUsage.VERTEX|GPUBufferUsage.COPY_DST});
    return (pass,width,height,uniforms)=>{
      if (!mode) return;
      const data=draw(width,height,uniforms);
      if (!count) return;
      // writeBuffer copies the data now and is ordered after the preceding
      // frame's queue submission. The active draw consumes only the live prefix.
      device.queue.writeBuffer(buffer,0,data);
      pass.setPipeline(mode===1 ? world : canvas);
      pass.setVertexBuffer(0,buffer);
      pass.draw(6,count);
    };
  }
  function close() {
    if (!handle) return;
    buffer?.destroy();
    if (pending && pending!==handle) module._BEParticlesDestroy(pending);
    pending=0;
    module._BEParticlesDestroy(handle);
    module._free(vp);
    handle=0;
    count=0;
  }
  return {
    prepare,advance,draw,createPass,close,
    get mode() { return mode; },
    get count() { return count; },
    // Both are bounded by VFX1 to signed 31-bit values. Do not query the
    // WASM i64 diagnostics on the normal animation path.
    tick:()=>Number(module._BEParticlesTick(handle)),
    hash:()=>Number(module._BEParticlesHash(handle)),
  };
}

// The Wang session owns the emitter and all simulation. This adapter only
// projects the seven values per particle into the existing billboard ABI.
export function wangBatch(canvas) {
  let tick=0, hash=0, length=0;
  const packed=new Float32Array(7*maximum);
  const projected=new Float32Array(stride*maximum);
  const order=new Uint32Array(maximum);
  const byDepth=(a,b)=>projected[b+2]/projected[b+3]-projected[a+2]/projected[a+3] || a-b;
  function read(line) {
    if (!line) throw Error("missing Wang particle frame");
    const parts=line.split(" ");
    hash=Number(parts[1]); tick=Number(parts[2]);
    length=parts.length-3;
    if (!Number.isSafeInteger(hash) || !Number.isSafeInteger(tick) || tick<0 ||
        length<0 || length%7 || length>packed.length) throw Error("invalid particle frame");
    for (let i=0;i<length;++i) {
      packed[i]=Number(parts[i+3]);
      if (!Number.isFinite(packed[i]) || (i%7===0 && packed[i]!==Number(canvas))) throw Error("bad Wang billboard");
    }
  }
  function attach(module) {
    const mode=canvas ? 2 : 1;
    Object.assign(module,{
      _BEParticlesMode:()=>mode, _BEParticlesCreate:()=>1,
      _BEParticlesDestroy(){length=0;},
      _BEParticlesSpace:()=>mode,
      _BEParticlesCandidate:(handle,settings)=>settings ? 0 : handle,
      _BEParticlesAdvance:()=>1,
      _BEParticlesTick:()=>tick, _BEParticlesHash:()=>hash,
      _BEParticlesDraw(handle,view,width,height,yaw,dest) {
        if (handle!==1 || width<=0 || height<=0) return -1;
        const heap=module.HEAPF32, m=view/4, aspect=height/width;
        const fy=Math.hypot(heap[m+1],heap[m+5],heap[m+9]);
        const c=Math.cos(yaw), s=Math.sin(yaw);
        let n=0;
        for (let i=0;i<length;i+=7) {
          const k=n*stride;
          if (canvas) {
            projected[k]=2*packed[i+1]/width; projected[k+1]=-2*packed[i+2]/height;
            projected[k+2]=0; projected[k+3]=1;
            projected[k+4]=Math.max(1,packed[i+4])/width;
            projected[k+5]=Math.max(1,packed[i+4])/height;
          } else {
            const x=c*packed[i+1]+s*packed[i+3], z=c*packed[i+3]-s*packed[i+1];
            for (let j=0;j<4;j++) projected[k+j]=heap[m+j]*x+heap[m+4+j]*packed[i+2]+heap[m+8+j]*z+heap[m+12+j];
            if (projected[k+3]<=0 || Math.abs(projected[k+2])>projected[k+3]) continue;
            projected[k]*=aspect;
            projected[k+5]=Math.max(projected[k+3]/height,packed[i+4]*0.5*fy);
            projected[k+4]=projected[k+5]*aspect;
          }
          projected[k+6]=packed[i+5]; projected[k+7]=packed[i+6];
          order[n++]=k;
        }
        if (!canvas) order.subarray(0,n).sort(byDepth);
        for(let i=0;i<n;i++) for(let j=0;j<stride;j++) heap[dest/4+i*stride+j]=projected[order[i]+j];
        return n;
      }
    });
  }
  return {read,attach};
}
