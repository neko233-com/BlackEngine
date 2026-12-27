import {download, sha256} from "./updates.mjs";
import {openPresentationFeed, presentationConfig} from "./presentation.mjs";
import {openPresentationRuntime} from "./presentation-wasm.mjs";

async function packaged(path, limit, digest) {
  if (typeof digest !== "string" || !/^[0-9a-f]{64}$/.test(digest)) throw Error(`invalid ${path} digest`);
  const bytes = await download(path,limit);
  if (await sha256(bytes)!==digest) throw Error(`${path} digest mismatch`);
  return bytes;
}

async function makeFade(device,format) {
  const label = "BlackEngine presentation fade";
  const module = device.createShaderModule({label,code:`
@group(0) @binding(0) var<uniform> shade: vec4f;
@vertex fn vertex(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
  return vec4f(select(-1.0,3.0,i==1u),select(-1.0,3.0,i==2u),0.0,1.0);
}
@fragment fn fragment() -> @location(0) vec4f { return shade; }`});
  const pipeline = await device.createRenderPipelineAsync({label,layout:"auto",vertex:{module},
    fragment:{module,targets:[{format,blend:{color:{srcFactor:"src-alpha",dstFactor:"one-minus-src-alpha"},
      alpha:{srcFactor:"one",dstFactor:"one-minus-src-alpha"}}}]}});
  const buffer = device.createBuffer({label,size:16,usage:GPUBufferUsage.UNIFORM|GPUBufferUsage.COPY_DST});
  const group = device.createBindGroup({layout:pipeline.getBindGroupLayout(0),entries:[{binding:0,resource:{buffer}}]});
  const rgba = new Float32Array(4);
  return {
    draw(encoder,target,{fade,opacity}) {
      if (!opacity) return;
      rgba[0]=(fade>>>16)/255; rgba[1]=(fade>>>8&255)/255; rgba[2]=(fade&255)/255; rgba[3]=opacity/256;
      device.queue.writeBuffer(buffer,0,rgba);
      const pass = encoder.beginRenderPass({label,colorAttachments:[{view:target,loadOp:"load",storeOp:"store"}]});
      pass.setPipeline(pipeline);pass.setBindGroup(0,group);pass.draw(3);pass.end();
    },
    close() { buffer.destroy(); },
  };
}

export async function createPresentation({canvas,device,format,postModule,replacePost,wake,uniformSize}) {
  const config = JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(await packaged(
    "presentation.json",4096,canvas.dataset.presentation,
  )));
  const channel = presentationConfig(canvas.dataset,config.feed);
  const [runtimeBytes,archiveBytes] = await Promise.all([
    packaged("presentation-embed.wasm",12*1024*1024,config.runtimeSha256),
    packaged("presentation.wanglib",2*1024*1024,config.archiveSha256),
  ]);
  const runtime = await openPresentationRuntime(runtimeBytes,archiveBytes);
  const uniforms = new Float32Array(uniformSize);
  let fade;
  try { fade = await makeFade(device,format); }
  catch (error) { runtime.close(); throw error; }
  const caption = document.createElement("div");
  caption.className="be-presentation-caption";
  caption.hidden=true;
  canvas.insertAdjacentElement("afterend",caption);
  const language = /^zh-(?:hant|tw|hk|mo)(?:-|$)/i.test(navigator.language) ? "zh-TW" :
    /^zh(?:-|$)/i.test(navigator.language) ? "zh-CN" : "en";
  function resize() {
    const rect = canvas.getBoundingClientRect();
    caption.style.left = `${rect.left+rect.width/2}px`;
    const hint = document.querySelector("#game small")?.getBoundingClientRect();
    const bottom = rect.bottom-Math.min(45,rect.height/8);
    caption.style.top = `${hint?.height ? Math.min(bottom,hint.top-12) : bottom}px`;
    caption.style.maxWidth = `${rect.width*0.88}px`;
  }
  resize();

  let activeSample, pendingSignals=0, holding=false, stopped=false;
  let feed;
  try {
    feed = await openPresentationFeed(channel,async payload=>{
      let prepared,next;
      try {
        // Compile the GPU candidate before taking the Wang checkpoint.
        const volume=postModule.validatePost(JSON.parse(payload.post));
        if (volume.enabled) next=await postModule.createPost(device,format,volume);
        // While the IDB transaction commits, reuse the old sample and keep
        // collecting presentation-only input edges. Gameplay keeps running.
        holding=true;
        prepared=runtime.prepare(payload,language);
      } catch (error) {
        next?.destroy();
        if (prepared) runtime.discard(prepared.candidate);
        holding=false;
        throw error;
      }
      return {
        activate() {
          runtime.activate(prepared.candidate);
          replacePost(next ?? null);
          activeSample=undefined;
          holding=false;
          canvas.dataset.presentationVersion=String(payload.version);
          wake();
        },
        cancel() { next?.destroy(); runtime.discard(prepared.candidate); holding=false; },
      };
    });
  } catch(error) { caption.remove(); fade.close(); runtime.close(); throw error; }
  const problem = error => {
    if (!stopped) { canvas.dataset.presentationError=error.message; console.warn("Presentation:",error.message); }
  };
  await feed.restore().catch(problem); // Honor the offline floor before the first frame.
  const poll = () => {
    if (!document.hidden) feed.refresh().then(()=>delete canvas.dataset.presentationError,problem);
  };
  poll();
  const timer = setInterval(poll,30000);

  return {
    resize,
    frame(base,ticks,signals,score,sprites) {
      pendingSignals |= signals;
      if (!holding && !activeSample?.finished && (!activeSample || ticks || pendingSignals)) {
        activeSample=runtime.frame(ticks,pendingSignals,score,language);
        pendingSignals=0;
      }
      const show = activeSample && !activeSample.finished;
      const text = show ? activeSample.caption : "";
      if (caption.textContent!==text) caption.textContent=text;
      caption.hidden=!text;
      if (!show || sprites) return base;
      uniforms.set(base);
      uniforms.set(activeSample.camera,0);
      uniforms[25]=1; // Authored 3D cameras replace the portrait gameplay fit.
      uniforms[28]=0; // Replace gameplay camera yaw, preserve actor pose rows.
      return uniforms;
    },
    draw(encoder, target) {
      if (activeSample && !activeSample.finished) fade.draw(encoder,target,activeSample);
    },
    close() {
      if (stopped) return;
      stopped=true;
      clearInterval(timer);
      caption.remove();
      fade.close();
      feed.close().then(()=>runtime.close());
    },
  };
}
