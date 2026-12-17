// End-to-end: local candidate selection, real WASM and hardware WebGPU.
// No mock game or hidden upload API; production renderer and host controls.
import assert from "node:assert/strict";
import {createRequire} from "node:module";
import {createHash} from "node:crypto";
import {join,resolve} from "node:path";
import {readFile,writeFile} from "node:fs/promises";
import {installAudioProbe} from "./verify-audio.mjs";
import {observe} from "./verify-clock.mjs";
import {serve} from "./serve-reload.mjs";
const {chromium}=createRequire(import.meta.url)("playwright-core");
const id=process.argv[2];
assert.match(id,/^w[sf]-[a-z0-9]{10}$/);
const framework=id.startsWith("wf-");
const out=resolve("build/web",id);

function inspect() {
  const request=GPUAdapter.prototype.requestDevice;
  GPUAdapter.prototype.requestDevice=function(...args) {
    const {vendor,architecture,isFallbackAdapter}=this.info;
    globalThis.adapter={vendor,architecture,isFallbackAdapter};
    return request.apply(this,args);
  };
  const write=GPUQueue.prototype.writeBuffer;
  GPUQueue.prototype.writeBuffer=function(buffer,offset,data,start,size) {
    if ((buffer.usage & GPUBufferUsage.VERTEX) && data instanceof Float32Array && size) {
      // The garden adapter submits a tile 3/4 hero. Its X is normalized to
      // the 160-wide logical view, which stays unscrolled below X=80.
      globalThis.heroX=undefined;
      for (let i=start;i<start+size;i+=8) {
        if (data[i+4]===3 || data[i+4]===4) globalThis.heroX=data[i]*160;
      }
    }
    return write.apply(this,arguments);
  };
  const p=GPURenderPassEncoder.prototype,bind=p.setPipeline;
  let pipeline;
  p.setPipeline=function(value) {
    pipeline??=value;
    if (pipeline!==value) throw Error("WebGPU pipeline unexpectedly changed");
    return bind.call(this,value);
  };
  const slice=Uint8Array.prototype.slice;
  Uint8Array.prototype.slice=function(...args) {
    const copy=slice.apply(this,args);
    if (globalThis.damage && copy.length>74 && copy[0]===66 && copy[1]===69 && copy[2]===83 && copy[3]===49) {
      copy[copy.length-1]^=1;
      globalThis.damage=false;
    }
    return copy;
  };
}

async function verify(browser,name) {
  const profile=id+"-"+name, sprites=name==="garden-v2";
  const path=(app,n)=>resolve("build/web/dev-"+id+"-"+app,"game-"+n+".bewang");
  const initialSource=JSON.parse(await readFile(resolve("build/web/dev-"+profile,"source.json"),"utf8")).digest;
  const digests={0:initialSource};
  for (const n of [1,4,5]) {
    const bytes=await readFile(path(name,n));
    digests[n]=bytes.subarray(32,bytes.indexOf(10,32)).toString("ascii").split(":")[4];
    assert.match(digests[n],/^[0-9a-f]{64}$/);
  }
  assert.notEqual(digests[1],initialSource,"Changed code must change the candidate digest");
  if (framework) assert.equal(digests[5],initialSource,"Reverted fw source must restore its original digest");
  const {url,server}=await serve(profile);
  const page=await browser.newPage({viewport:{width:1280,height:720}});
  const errors=[],requests=[],steps=[];
  page.on("pageerror",e=>{console.error(e);errors.push(e.message);});
  page.on("console",m=>{if (["error","warning"].includes(m.type())) console.log(m.text());});
  page.on("request",req=>requests.push(req.url()));
  page.setDefaultTimeout(12000);
  const bar=page.locator("#wang-preview");
  const tick=n=>page.evaluate(n=>globalThis.advance(n),n);
  const pose=()=>page.evaluate(()=>globalThis.probe.pose);
  let generation=0,rate=framework?-1:1;
  async function measure(stage) {
    const before=await pose();
    await page.keyboard.down("ArrowLeft");
    await tick(1);
    await page.keyboard.up("ArrowLeft");
    const after=await pose();
    const delta=before[4]-after[4];
    const expected=rate*2*(sprites?46/60:0.08); // speed 2 in private fixtures
    console.log(profile,stage,"G"+generation,"delta",delta,"expected",expected);
    assert(Math.abs(delta-expected)<1e-5);
    let heroX;
    if (sprites) {
      assert.equal(after[0],before[0]+2);
      heroX=await page.evaluate(()=>globalThis.heroX);
      assert(Math.abs(heroX-after[4])<1e-5,"Hero vertex differs from migrated position");
    }
    else {assert.equal(after[1],1);assert.equal(after[11],100);}
    steps.push({stage,generation,delta,before,after,heroX});
  }
  async function load(next,file,reason) {
    const old=await pose();
    // Clear the previous result only in the observation DOM; the real event
    // must set a fresh terminal state. No gameplay values are written here.
    await bar.evaluate(el=>delete el.dataset.result);
    const t=performance.now();
    await bar.locator("input").setInputFiles(file);
    await page.waitForSelector("#wang-preview:is([data-result=accepted],[data-result=rejected])");
    const result=await bar.evaluate(el=>({...el.dataset,text:el.querySelector("span").textContent}));
    const ms=performance.now()-t;
    console.log(result.text,"wall ms",ms.toFixed(2));
    if (reason) {
      assert.equal(result.result,"rejected");
      assert.match(result.text,reason);
    } else {
      assert.equal(result.result,"accepted");
      assert(+result.bytes>74 && +result.bytes<=4194304);
      assert(result.text.includes(digests[next].slice(0,8)));
      generation=next;
    }
    assert.equal(+result.generation,generation);
    await tick(0);
    assert.deepEqual(await pose(),old,"zero-time state migration");
    steps.push({next,ms,result});
  }
  try {
    assert.equal((await fetch(url+"game-1.bewang")).status,404);
    assert.equal((await fetch(url+"source.json")).status,404);
    await page.addInitScript(installAudioProbe);
    await page.addInitScript(observe);
    await page.addInitScript(inspect);
    await page.goto(url);
    await page.waitForSelector('canvas[data-state="playing"]');
    assert.equal(await bar.getAttribute("data-result"),"ready");
    const gpu=await page.evaluate(()=>globalThis.adapter);
    assert.equal(gpu.isFallbackAdapter,false);
    const gpuState=()=>page.evaluate(()=>({vertices:probe.vertices,meshes:probe.meshes,uploads:probe.uploads,origin:performance.timeOrigin}));
    const initial=await gpuState();
    assert.equal(initial.vertices,sprites?6:21678*3);
    const forward=framework?"ArrowLeft":"ArrowRight";
    await page.keyboard.down(forward);
    await tick(8);
    if (!sprites) await tick(4);
    await page.keyboard.up(forward);
    if (!sprites) {await page.keyboard.press("Space");await tick(1);}
    await measure("base");
    const count=requests.length;
    await page.screenshot({path:join(out,name+"-before.png")});
    await load(1,path(name,1));
    rate=framework?1:2;
    await measure("changed");
    await load(1,path(name,1),/过旧/);
    await load(1,path(sprites?"islands":"garden-v2",1),/不匹配/);
    const damaged=await readFile(path(name,5));
    damaged[damaged.length-1]^=1;
    const badFile=join(out,name+"-broken.bewang");
    await writeFile(badFile,damaged);
    await load(5,badFile,/SHA-256/);
    // A correct envelope digest is not sufficient: corrupt the actual
    // WebAssembly magic and refresh only the outer checksum.
    damaged[damaged.indexOf(10,32)+1]^=1;
    createHash("sha256").update(damaged.subarray(32)).digest().copy(damaged);
    const invalid=join(out,name+"-invalid.bewang");
    await writeFile(invalid,damaged);
    await load(5,invalid,/WebAssembly|magic/);
    await measure("damaged");
    await load(4,path(name,4),sprites?/sprite batch/:/game frame/);
    await measure("trial refused");
    await page.evaluate(()=>{globalThis.damage=true;});
    await load(5,path(name,5),/BES1 恢复失败/);
    assert.equal(await page.evaluate(()=>globalThis.damage),false);
    await measure("snapshot refused");
    await load(5,path(name,5));
    rate=framework?-1:.5;
    await measure("recovered");
    await page.screenshot({path:join(out,name+"-after.png")});
    assert.deepEqual(await gpuState(),initial);
    assert.deepEqual(requests.slice(count),[],"local loads cannot cause network requests");
    assert.deepEqual(errors,[]);
    await writeFile(join(out,name+".json"),JSON.stringify({gpu,framework,digests,initial,version:browser.version(),steps,requests},null,2));
  } finally {
    await page.close();
    server.close();
  }
}
const browser=await chromium.launch({channel:"msedge",headless:true});
try {
  for (const name of ["islands","garden-v2"]) await verify(browser,name);
  console.log("PASS: local Wang migration, hardware WebGPU, deterministic state, rejection and recovery");
} finally {await browser.close();}
