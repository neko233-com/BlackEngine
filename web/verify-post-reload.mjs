// Run after test-post-reload.ps1; select only its local 2D BEW1 candidate.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {lstat,mkdtemp,readFile,writeFile} from "node:fs/promises";
import {createRequire} from "node:module";
import {join} from "node:path";
import {fileURLToPath} from "node:url";
import {observe} from "./verify-clock.mjs";
import {serve} from "./serve-reload.mjs";
import {comparePost} from "./post-reference.mjs";

const {chromium}=createRequire(import.meta.url)("playwright-core");
const id=process.argv[2];
assert.match(id,/^post-test-[a-f0-9]{12}$/);
const root=fileURLToPath(new URL("../build/web",import.meta.url));
const profile=join(root,"dev-"+id),project=join(root,id);
const file=join(profile,"game-1.bewang");
for (const dir of [project,profile]) assert((await lstat(dir)).isDirectory());
assert((await lstat(file)).isFile());
const source=JSON.parse(await readFile(join(profile,"source.json"),"utf8"));
assert(source.sprites && source.speed===1 && !source.particles && source.post);
const candidate=await readFile(file);
const header=candidate.subarray(32,candidate.indexOf(10,32)).toString("ascii").split(":");
assert.deepEqual(header.slice(0,4),["BEW1","1",source.applicationId,source.schema]);
assert.notEqual(header[4],source.digest);
const sha=data=>createHash("sha256").update(data).digest("hex");
const proof=await mkdtemp(join(project,"proof-"));
const viewport={width:960,height:540};

function inspect() {
  let device,context,scene,frame,resolveFrame;
  const pipelines=[],draws=[];
  const configure=GPUCanvasContext.prototype.configure;
  GPUCanvasContext.prototype.configure=function(options) {
    context=this;
    device=options.device;
    const {vendor,architecture,isFallbackAdapter}=device.adapterInfo;
    window.adapter={vendor,architecture,isFallbackAdapter};
    configure.call(this,{...options,usage:GPUTextureUsage.RENDER_ATTACHMENT|GPUTextureUsage.COPY_SRC});
  };
  const create=GPUDevice.prototype.createTexture;
  GPUDevice.prototype.createTexture=function(options) {
    if (!(options.usage&GPUTextureUsage.RENDER_ATTACHMENT)) return create.call(this,options);
    if (scene) throw Error("Reload replaced the post target");
    return scene=create.call(this,{...options,usage:options.usage|GPUTextureUsage.COPY_SRC});
  };
  const q=GPUQueue.prototype,pass=GPURenderPassEncoder.prototype;
  const {writeBuffer,submit}=q,{setPipeline,draw}=pass;
  q.writeBuffer=function(buffer,offset,data,start,size) {
    if ((buffer.usage&GPUBufferUsage.VERTEX) && data instanceof Float32Array && size) {
      // Demo2D hero uses tile 3 or 4; below x=80 the camera is stationary.
      window.heroX=undefined;
      for (let i=start;i<start+size;i+=8)
        if (data[i+4]===3 || data[i+4]===4) window.heroX=data[i]*160;
    }
    return writeBuffer.apply(this,arguments);
  };
  pass.setPipeline=function(value) {
    if (!pipelines.includes(value)) pipelines.push(value);
    frame=pipelines.indexOf(value);
    return setPipeline.call(this,value);
  };
  pass.draw=function(n,count=1,...args) {
    draws.push([frame,n,count]);
    return draw.call(this,n,count,...args);
  };
  window.sample=()=>new Promise(resolve=>{resolveFrame=resolve;});
  q.submit=function(commands) {
    const calls=draws.splice(0);
    if (!resolveFrame) return submit.call(this,commands);
    const done=resolveFrame;
    resolveFrame=undefined;
    const surface=context.getCurrentTexture(),{width,height,format}=surface;
    // 960 pixels: no WebGPU row padding required. Read both sides of
    // the volume in the same submission, before the next animation frame.
    const size=width*height*4,encoder=device.createCommandEncoder();
    const buffer=device.createBuffer({size:size*2,usage:GPUBufferUsage.COPY_DST|GPUBufferUsage.MAP_READ});
    for (const [texture,offset] of [[scene,0],[surface,size]])
      encoder.copyTextureToBuffer({texture},{buffer,offset,bytesPerRow:width*4},[width,height]);
    submit.call(this,[...commands,encoder.finish()]);
    const row={width,height,format,calls,pose:probe.pose,heroX,origin:performance.timeOrigin,
      pipelines:pipelines.length,post:JSON.parse(document.querySelector("canvas").dataset.post)};
    done(buffer.mapAsync(GPUMapMode.READ).then(()=>{
      const data=new Uint8Array(buffer.getMappedRange());
      if (format==="bgra8unorm") for (let i=0;i<data.length;i+=4) {
        const b=data[i]; data[i]=data[i+2]; data[i+2]=b;
      }
      return {...row,raw:data.toBase64()};
    }).finally(()=>buffer.destroy()));
  };
}

const {url,server}=await serve(id);
let browser;
try {
  browser=await chromium.launch({channel:"msedge",headless:true,args:["--mute-audio"]});
  const page=await browser.newPage({viewport,deviceScaleFactor:1,serviceWorkers:"block"});
  const errors=[],requests=[],frames=[];
  page.setDefaultTimeout(15000);
  page.on("pageerror",error=>errors.push(error.message));
  page.on("console",m=>{if (m.type()==="error") errors.push(m.text());});
  await page.route("**/*",route=>{
    const req=route.request();
    requests.push(req.url());
    return req.method()==="GET" && req.url().startsWith(url) ? route.continue() : route.abort();
  });
  await page.addInitScript(observe);
  await page.addInitScript(inspect);
  await page.goto(url);
  await page.waitForSelector('canvas[data-state="playing"]');
  const bar=page.locator("#wang-preview");
  assert.equal(await bar.getAttribute("data-result"),"ready");
  const adapter=await page.evaluate(()=>window.adapter);
  assert.equal(adapter.isFallbackAdapter,false);
  assert(adapter.vendor && !/software|swiftshader|llvmpipe|warp/i.test(JSON.stringify(adapter)));
  const tick=n=>page.evaluate(t=>window.advance(t),n);
  async function capture(tag) {
    const {raw,...row}=await page.evaluate(()=>window.sample());
    assert.equal(row.width,viewport.width);
    assert.equal(row.height,viewport.height);
    assert.match(row.format,/^(rgba|bgra)8unorm$/);
    assert.equal(row.pipelines,2);
    assert.deepEqual(row.calls,[[0,6,row.calls[0][2]],[1,3,1]]);
    assert(row.calls[0][2]>0);
    assert.equal(sha(JSON.stringify(row.post)).toUpperCase(),source.post);
    assert(Math.abs(row.heroX-row.pose[4])<1e-5);
    const data=Buffer.from(raw,"base64"),half=data.length/2;
    const src=data.subarray(0,half),dst=data.subarray(half);
    const rgb=comparePost(src,dst,row.width,row.height,row.post);
    assert(rgb.brightPixels>0 && rgb.changedOver4>rgb.pixels/4);
    const sample={tag,...row,rgb,before:sha(src),after:sha(dst)};
    frames.push(sample);
    return sample;
  }
  async function move(tag,rate) {
    const before=frames.at(-1);
    await page.keyboard.down("ArrowRight");
    await tick(1);
    await page.keyboard.up("ArrowRight");
    const after=await capture(tag);
    assert.equal(after.pose[0],before.pose[0]+1);
    const delta=after.pose[4]-before.pose[4];
    assert(Math.abs(delta-rate*46/60)<1e-5,"Wrong movement rate: "+delta);
    assert.notEqual(after.after,before.after);
    await page.screenshot({path:join(proof,tag+".png")});
    return delta;
  }
  await tick(5);
  await capture("initial");
  const base=await move("G0",1);
  const old=frames.at(-1),count=requests.length;
  await bar.locator("input").setInputFiles(file);
  await page.waitForSelector("#wang-preview:is([data-result=accepted],[data-result=rejected])");
  const result=await bar.evaluate(el=>({...el.dataset,text:el.querySelector("span").textContent}));
  assert.equal(result.result,"accepted",result.text);
  assert.equal(result.generation,"1");
  assert(result.text.includes(header[4].slice(0,8)) && +result.bytes>74 && +result.bytes<=4194304);
  await tick(0);
  const restored=await capture("migrated");
  assert.deepEqual(restored.pose,old.pose);
  assert.equal(restored.before,old.before);
  assert.equal(restored.after,old.after);
  const changed=await move("G1",2);
  assert(frames.every(row=>row.origin===old.origin));
  assert.deepEqual(requests.slice(count),[],"Local migration must not request anything");
  assert.deepEqual(errors,[]);
  const report={id,edge:browser.version(),adapter,result,base,changed,frames,requests,
    initialDigest:source.digest,candidateDigest:header[4],post:source.post};
  await writeFile(join(proof,"report.json"),JSON.stringify(report,null,2)+"\n");
  console.log("PASS G1 with post",adapter,base,changed,result,proof);
} finally {
  await browser?.close();
  server.close();
}
