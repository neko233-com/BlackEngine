// Playwright-only observation of the stock player. No fake clock, rAF
// throttling override, readback, GPU fences or screenshot during sampling.
import assert from "node:assert/strict";
import {createServer} from "node:http";
import {lstat,readFile,readdir,writeFile} from "node:fs/promises";
import {createRequire} from "node:module";
import {basename,dirname,join,resolve} from "node:path";
import {fileURLToPath} from "node:url";
const {chromium}=createRequire(import.meta.url)("playwright-core");
const frames=Number(process.argv[3]??1800),warmup=Number(process.argv[4]??120);
assert(Number.isInteger(frames) && frames>=1000 && frames<=1e6,"Expected 1000..1000000 frames");
assert(Number.isInteger(warmup) && warmup>=1 && warmup<=1e5,"Expected 1..100000 warmup frames");
const out=resolve(process.argv[2]||"");
const parent=fileURLToPath(new URL("../build/web",import.meta.url));
assert(dirname(out)===parent && /^frames-[a-f0-9]{32}$/.test(basename(out)) && (await lstat(out)).isDirectory(),
  "Use output of web/frame-budget.ps1");
assert(!(await readdir(out)).some(file=>/^demo[23]d\.(json|png)$/i.test(file)),"Use a fresh frame evidence directory");
const build=JSON.parse(await readFile(join(out,"players/build.json"),"utf8"));
const games=["demo2d","demo3d"];
const budget={minSubmitsPerSec:55,maxP95Ms:20};
const round=n=>Math.round(n*1000)/1000;
function stats(samples) {
  const values=Float64Array.from(samples).sort();
  const percentile=p=>values[Math.ceil(p*values.length)-1];
  return {p50:percentile(.50),p95:percentile(.95),p99:percentile(.99),max:values.at(-1)};
}

// Injected before the page imports its stock player. No replacement for
// gameplay, rendering, input or frame time. Observe the actual device in use.
function instrument({frames,warmup,sprites}) {
  const samples=new Float64Array(frames),cpu=new Float64Array(frames),changed=new Uint8Array(frames);
  const memoryBytes=[],memoryFrames=[];
  const probe=globalThis.frameProbe={};
  const check=(condition,message)=>{if (!condition) throw Error(message);};
  const original=WebAssembly.instantiate;
  let memory,adapter,queue;
  WebAssembly.instantiate=async function(...args) {
    const result=await original.apply(this,args);
    const exports=(result.instance??result).exports;
    const heap=Object.values(exports).find(x=>x instanceof WebAssembly.Memory);
    if (heap) {
      check(!memory,"Unexpected second Wasm module");
      memory=heap;
    }
    return result;
  };
  const request=GPUAdapter.prototype.requestDevice;
  GPUAdapter.prototype.requestDevice=function(...args) {
    const {vendor,architecture,device,description,isFallbackAdapter}=this.info;
    check(isFallbackAdapter===false && vendor && !/software|llvmpipe|swiftshader|warp/i.test([vendor,architecture,description].join(" ")),
      "Hardware WebGPU required");
    adapter={vendor,architecture,device,description,isFallbackAdapter};
    return request.apply(this,args);
  };
  // No system audio changes. Keep the game's normal Web Audio path up to
  // the destination, adding just one zero-gain output per test context.
  const mute=new WeakMap(),connect=AudioBufferSourceNode.prototype.connect;
  AudioBufferSourceNode.prototype.connect=function(target,...args) {
    if (target===this.context.destination) {
      if (!mute.has(target)) {
        const node=new GainNode(this.context,{gain:0});
        node.connect(target);
        mute.set(target,node);
      }
      return connect.call(this,mute.get(target),...args);
    }
    return connect.call(this,target,...args);
  };
  let frame=-warmup,running=false,started=0,last=0,frameStart=0,draws=0,acquisitions=0;
  let width,height,uniforms,vertices,instances,anchorX,anchorY,animation,priorScore;
  let moved=0,animated=0,resets=0,peakScore=0,active=0,peakInstances=0;
  let earliest=Infinity,latest=-Infinity,pending;
  const raf=globalThis.requestAnimationFrame,callbacks=new WeakMap();
  globalThis.requestAnimationFrame=function(callback) {
    if (!callbacks.has(callback)) callbacks.set(callback,function(time) {
      frameStart=performance.now();
      draws=acquisitions=0;
      uniforms=null;
      return callback.call(this,time);
    });
    return raf.call(this,callbacks.get(callback));
  };
  const texture=GPUCanvasContext.prototype.getCurrentTexture;
  GPUCanvasContext.prototype.getCurrentTexture=function() {
    const image=texture.call(this);
    width=image.width;height=image.height;acquisitions++;
    return image;
  };
  const draw=GPURenderPassEncoder.prototype.draw;
  GPURenderPassEncoder.prototype.draw=function(v,n=1,first=0,offset=0) {
    vertices=v;instances=n;draws++;
    return draw.call(this,v,n,first,offset);
  };
  const q=GPUQueue.prototype,write=q.writeBuffer,submit=q.submit;
  q.writeBuffer=function(buffer,...args) {
    // The 2D UBO uploads only width and height. Its source Float32Array
    // also contains the authoritative Wang frame result after slot 28.
    if (buffer.usage & GPUBufferUsage.UNIFORM) uniforms=args[1];
    return write.call(this,buffer,...args);
  };
  q.submit=function(commands) {
    submit.call(this,commands);
    const now=performance.now();
    queue=this;
    if (!running) return;
    check(!document.hidden && draws===1 && acquisitions===1 && uniforms?.length>=96,"Incomplete game frame");
    check(width===1920 && height===1080,"Unexpected drawable resolution");
    check(sprites ? vertices===6 && instances>=1 && instances<=1024 : vertices===65034 && instances===1,
      "Unexpected WebGPU draw workload");
    const x=uniforms[32],y=uniforms[34],anim=uniforms[sprites?28:33],score=uniforms[29];
    check(Number.isFinite(x+y+anim+score),"Invalid Wang output");
    ++frame;
    if (frame===0) started=now;
    if (frame>=0 && (frame===0 || frame===Math.floor(frames/2) || frame===frames || frame%300===0)) {
      memoryFrames.push(frame);
      memoryBytes.push(memory.buffer.byteLength);
    }
    if (frame>0) {
      check(last<now && frameStart>=last,"Invalid frame timestamp");
      samples[frame-1]=now-last;
      cpu[frame-1]=now-frameStart;
      if (anchorX!==x || anchorY!==y) moved++;
      if (anim!==animation) {animated++;changed[frame-1]=1;}
      if (sprites ? anim<animation : score<priorScore) resets++;
      if (sprites ? uniforms[30]===0 : uniforms[39]===100) active++;
      if (score>peakScore) peakScore=score;
      if (instances>peakInstances) peakInstances=instances;
      earliest=Math.min(earliest,x);
      latest=Math.max(latest,x);
    }
    anchorX=x;anchorY=y;animation=anim;priorScore=score;
    last=now;
    if (frame===frames) running=false;
    if (pending && (frame===frames || (pending.poses ? animated : frame)>=pending.at)) {
      const resume=pending;
      pending=null;
      resume.done();
    }
  };
  probe.start=()=>{
    check(adapter && memory && queue,"Missing WebGPU or Wasm memory");
    running=true;
  };
  probe.until=({at,poses})=>{
    if (frame===frames || (poses ? animated : frame)>=at) return frame===frames;
    return new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>reject(Error("Game stalled at frame "+frame)),15000);
      pending={at,poses,done(){clearTimeout(timer);resolve(frame===frames);}};
    });
  };
  probe.finish=async()=>{
    check(frame===frames && !running,"Incomplete run");
    // Outside the reported interval. A fence per frame would alter pacing.
    await queue.onSubmittedWorkDone();
    const ms=n=>Math.round(n*1000)/1000;
    return {adapter,width,height,samplesMs:Array.from(samples,ms),cpu:Array.from(cpu,ms),changed:Array.from(changed),
      durationMs:ms(last-started),memoryBytes,memoryFrames,vertices,peakInstances,
      moved,animated,resets,peakScore,active,xRange:[earliest,latest]};
  };
}

const types={png:"image/png",mjs:"text/javascript",wasm:"application/wasm",html:"text/html",json:"application/json",wgsl:"text/plain"};
async function serve(dir) {
  const server=createServer(async(req,res)=>{
    const file=req.url==="/"?"index.html":req.url.slice(1);
    if (req.method!=="GET" || !/^[a-z_-]+\.[a-z]+$/.test(file)) return res.writeHead(404).end();
    try {
      const bytes=await readFile(join(dir,file));
      res.writeHead(200,{"Content-Type":types[file.split(".").pop()]??"application/octet-stream","Cache-Control":"no-store"}).end(bytes);
    } catch {res.writeHead(404).end();}
  });
  await new Promise((ok,fail)=>server.once("error",fail).listen(0,"127.0.0.1",ok));
  return {server,url:"http://127.0.0.1:"+server.address().port+"/"};
}

async function measure(browser,template) {
  const sprites=template==="demo2d";
  const dir=join(out,"players",template);
  assert.equal(JSON.parse(await readFile(join(dir,"updates.json"),"utf8")),null);
  const {server,url}=await serve(dir);
  const page=await browser.newPage({viewport:{width:1920,height:1080},deviceScaleFactor:1});
  const errors=[];
  page.on("pageerror",e=>{errors.push(e.message);console.error(e);});
  page.on("console",msg=>{if (msg.type()==="error") {errors.push(msg.text());console.error(msg.text());}});
  try {
    await page.addInitScript(instrument,{frames,warmup,sprites});
    await page.goto(url);
    const canvas=page.locator('canvas[data-state="playing"]');
    await canvas.waitFor({timeout:15000});
    const applicationId=await canvas.getAttribute("data-application-id");
    assert.equal(applicationId,build.games[template]);
    assert.equal(await canvas.evaluate(c=>c.hasAttribute("data-sprites")),sprites);
    const wait=(at,poses=false)=>page.evaluate(options=>globalThis.frameProbe.until(options),{at,poses});
    console.log(template,applicationId,"warmup",warmup,"frames",frames);
    await page.keyboard.down("ArrowRight");
    await page.evaluate(()=>globalThis.frameProbe.start());
    for (let i=0;i<warmup;i+=120) await wait(Math.min(warmup,i+120)-warmup);
    await page.keyboard.up("ArrowRight");
    // Use changed Wang poses, not GPU frames: natural rAF can be 240 Hz
    // while simulation remains at 60 Hz. Trusted input stays in this tab.
    const keys=["ArrowRight","ArrowDown","ArrowLeft","ArrowUp"];
    const reset=sprites?288:96;
    for (let i=0;;i+=24) {
      if (i%reset===0) await page.keyboard.press("r");
      const key=keys[(i/24)%4];
      await page.keyboard.down(key);
      const done=await wait(i+24,true);
      await page.keyboard.up(key);
      if (done) break;
      if (!sprites && i%reset===0) await page.keyboard.press("Space");
    }
    const result=await page.evaluate(()=>globalThis.frameProbe.finish());
    const evidence=template+".png";
    const screenshot=await page.screenshot({path:join(out,evidence)});
    // Decode the measured page's compositor PNG after timing. Check the
    // central game area only, excluding text and HUD around the edges.
    const colors=await page.evaluate(async b64=>{
      const png=new Blob([Uint8Array.fromBase64(b64)],{type:"image/png"});
      const image=await createImageBitmap(png);
      const ctx=new OffscreenCanvas(96,54).getContext("2d");
      ctx.drawImage(image,0,0,96,54);
      const data=ctx.getImageData(24,13,48,27).data;
      return new Set(new Uint32Array(data.buffer)).size;
    },screenshot.toString("base64"));
    assert(colors>16,"Blank or uniform GPU image");
    assert.deepEqual(errors,[]);
    const {adapter,samplesMs,cpu,changed,durationMs,memoryBytes,...measurements}=result;
    assert(samplesMs.length===frames && samplesMs.every(t=>Number.isFinite(t) && t>0));
    assert(memoryBytes.length>=3 && memoryBytes.every(n=>n>0));
    const expected=Math.min(frames,durationMs*60/1000);
    assert(result.moved>expected*.55 && result.animated>expected*.75 && result.resets>=1,
      "Stalled game state: "+JSON.stringify(measurements));
    assert(sprites ? result.active>frames/2 && result.peakInstances>60 : result.peakScore===1 && result.active>0,
      "No active gameplay or pickup");
    const submitsPerSec=round(1000*frames/durationMs),pacing=stats(samplesMs);
    const met=submitsPerSec>=budget.minSubmitsPerSec && pacing.p95<=budget.maxP95Ms;
    const report={
      format:"be.frame/1",platform:"web",template,applicationId,
      renderer:["WebGPU",adapter.vendor,adapter.architecture,adapter.description,"Edge",browser.version(),"headless"].filter(Boolean).join(" "),
      frames,warmup,durationMs,timing:"performance.now() between consecutive GPUQueue.submit returns, natural rAF, no per-frame fence",
      samplesMs,memoryKind:"Gameplay Wasm linear memory capacity in bytes; not JS heap, process RSS or GPU memory",memoryBytes,evidence,
      ...measurements,adapter,submitsPerSec,pacing,callbackMs:stats(cpu),changedPoseCallbackMs:stats(cpu.filter((_,i)=>changed[i])),
      callbackTiming:"rAF callback entry to submit return (wall time, not GPU time)",
      budget:{...budget,met},colors,wangSha256:build.wangSha256,
      workload:"keyboard square every 96 changed Wang poses, reset every "+reset+(sprites?"":" and pickup on first leg"),
    };
    await writeFile(join(out,template+".json"),JSON.stringify(report)+"\n",{flag:"wx"});
    console.log(template,met?"PASS":"BUDGET MISS",{submitsPerSec,pacing,callbackMs:report.callbackMs,memoryBytes,...measurements,colors});
    return met;
  } finally {
    await page.close();
    server.close();
  }
}
const browser=await chromium.launch({channel:"msedge",headless:true});
try {
  for (const game of games) if (!await measure(browser,game)) process.exitCode=2;
} finally {await browser.close();}
