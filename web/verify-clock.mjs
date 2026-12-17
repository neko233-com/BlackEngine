// Test-only rAF clock and observation of real WebGPU submissions.
export function observe() {
  const raf=requestAnimationFrame.bind(globalThis), interval=setInterval.bind(globalThis);
  let now=0;
  globalThis.requestAnimationFrame=cb=>raf(()=>cb(now));
  globalThis.setInterval=(cb,delay,...args)=>{
    if (delay!==30000) return interval(cb,delay,...args);
    globalThis.poll=cb;
  };
  globalThis.advance=ticks=>new Promise(resolve=>{
    now+=ticks*1000/60+0.01;
    raf(()=>raf(()=>resolve()));
  });
  const q=GPUQueue.prototype, p=GPURenderPassEncoder.prototype;
  const {writeBuffer,writeTexture,submit}=q,{draw}=p;
  const info=globalThis.probe={uploads:0,meshes:0};
  q.writeBuffer=function(buffer,offset,data,...args) {
    if (buffer.usage & GPUBufferUsage.UNIFORM) info.pose=[...data.slice(28,40)];
    if ((buffer.usage & GPUBufferUsage.VERTEX) && data.byteLength>100000) info.meshes++;
    return writeBuffer.call(this,buffer,offset,data,...args);
  };
  q.writeTexture=function(dst,pixels,...args) {
    info.uploads++;
    const digest=crypto.subtle.digest("SHA-256",pixels);
    globalThis.tex=digest.then(b=>[...new Uint8Array(b)].map(x=>x.toString(16).padStart(2,"0")).join(""));
    return writeTexture.call(this,dst,pixels,...args);
  };
  p.draw=function(n,...args) { info.vertices=n; return draw.call(this,n,...args); };
  q.submit=function(...args) {
    submit.call(this,...args);
    if (!info.boot) queueMicrotask(()=>{info.boot=document.querySelector("canvas").dataset.version;});
  };
}
