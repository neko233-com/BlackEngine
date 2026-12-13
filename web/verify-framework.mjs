// node web/verify-framework.mjs <packaged-web-directory> <evidence-directory> [--abi-only]
// Exercise the shipped files as-is, with no gameplay module or input replacements.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {mkdir,readFile,writeFile} from "node:fs/promises";
import {createServer} from "node:http";
import {createRequire} from "node:module";
import {join} from "node:path";
import {pathToFileURL} from "node:url";
import {observe} from "./verify-clock.mjs";

const [dir,evidence,mode]=process.argv.slice(2);
assert(dir && evidence && (!mode || mode==="--abi-only"),"Expected web dir, evidence dir, optional --abi-only");
await mkdir(evidence,{recursive:true});
const markup=await readFile(join(dir,"index.html"),"utf8");
const sprites=/<canvas [^>]* data-sprites\b/.test(markup);
const profile=sprites?"demo2d":"demo3d";
const bytes=await readFile(join(dir,"gameplay.wasm"));
const wasm=createHash("sha256").update(bytes).digest("hex");
assert.equal(markup.match(/<canvas [^>]* data-game="([^"]+)"/)?.[1],wasm);
const {createGame}=await import(pathToFileURL(join(dir,"game.mjs")));
const game=await createGame(bytes,sprites);
const home=sprites?64:0;
const distance=sprites?46*8/60:4.8*8/60;
const steps=[
  ["idle",0,0],["right",2,-1],["opposed",3,-1],["released",0,-1],
  ["return",1,0],["left",1,1],["reset",128,0,1], // 2D reset is a single-tick press.
];
const frames=[];
try {
  const pose=new Float32Array(68);
  for (const [label,buttons,direction,ticks=8] of steps) {
    game.frame(ticks,buttons,pose);
    assert(pose.every(Number.isFinite));
    assert(Math.abs(pose[4]-(home+distance*direction))<0.0001,label+": unexpected X="+pose[4]);
    const row={label,buttons,ticks,x:pose[4]};
    if (sprites) {
      const batch=new Float32Array(8192);
      row.instances=game.batch(1920,1080,batch);
      row.batch=createHash("sha256").update(batch.subarray(0,row.instances*8)).digest("hex");
    } else row.pose=Array.from(pose.slice(0,12));
    frames.push(row);
  }
} finally {game.close();}
const result={profile,wasm,frames};
await writeFile(join(evidence,profile+"-abi.json"),JSON.stringify(result,null,2));
console.log(profile,"packaged Wang WebAssembly ABI passed",frames.map(f=>f.x));

// Only serve flat build assets on loopback; no staging or rewriting of the package.
const types={html:"text/html",mjs:"text/javascript",wasm:"application/wasm",json:"application/json",
  png:"image/png",wgsl:"text/plain"};
const server=createServer(async(req,res)=>{
  const path=/^\/([a-z0-9_-]+\.[a-z]+)?$/.exec(req.url);
  if (path) {
    const name=path[1]??"index.html";
    try {
      const body=await readFile(join(dir,name));
      return res.writeHead(200,{"Content-Type":types[name.split(".")[1]]??"application/octet-stream"}).end(body);
    } catch { /* absent optional asset */ }
  }
  res.writeHead(404).end();
});

async function check(browser) {
  const page=await browser.newPage({viewport:{width:1280,height:720}});
  const errors=[];
  page.on("pageerror",error=>errors.push(error.message));
  await page.addInitScript(observe);
  await page.addInitScript(()=>{
    const request=GPUAdapter.prototype.requestDevice;
    GPUAdapter.prototype.requestDevice=function(...args) {
      const {vendor,architecture,isFallbackAdapter}=this.info;
      globalThis.adapter={vendor,architecture,isFallbackAdapter};
      return request.apply(this,args);
    };
    const write=GPUQueue.prototype.writeBuffer;
    GPUQueue.prototype.writeBuffer=function(buffer,offset,data,start,size) {
      globalThis.testQueue=this;
      if ((buffer.usage & GPUBufferUsage.VERTEX) && data instanceof Float32Array && size) {
        globalThis.batchHash=crypto.subtle.digest("SHA-256",data.subarray(start,start+size))
          .then(hash=>Array.from(new Uint8Array(hash),b=>b.toString(16).padStart(2,"0")).join(""));
      }
      return write.apply(this,arguments);
    };
  });
  await page.goto("http://127.0.0.1:"+server.address().port+"/");
  await page.locator('canvas[data-state="playing"]').waitFor({timeout:15000});
  const gpu=await page.evaluate(()=>globalThis.adapter);
  assert.equal(gpu.isFallbackAdapter,false,"Hardware WebGPU required");
  const inputs=[[1,"ArrowLeft"],[2,"ArrowRight"],[128,"KeyR"]];
  let held=0;
  const samples=[];
  for (const {label,buttons,pose,batch,ticks} of frames) {
    for (const [bit,key] of inputs) {
      if ((held^buttons)&bit) await page.keyboard[buttons&bit?"down":"up"](key);
    }
    held=buttons;
    const sample=await page.evaluate(async n=>{
      await advance(n);
      await testQueue.onSubmittedWorkDone();
      return {vertices:probe.vertices,pose:probe.pose,batch:await globalThis.batchHash};
    },ticks);
    assert.equal(sample.vertices,sprites?6:21678*3);
    if (sprites) assert.equal(sample.batch,batch,label+": sprite GPU batch differs from packaged ABI");
    else assert.deepEqual(sample.pose,pose,label+": GPU uniforms differ from packaged ABI");
    samples.push({label,...sample});
    if (["idle","right","left","reset"].includes(label))
      await page.screenshot({path:join(evidence,profile+"-"+label+".png")});
  }
  await page.keyboard.up("KeyR");
  assert.deepEqual(errors,[]);
  await writeFile(join(evidence,profile+"-gpu.json"),JSON.stringify({profile,wasm,gpu,samples},null,2));
  console.log(profile,"Edge WebGPU keyboard + GPU submissions passed",gpu);
}

if (mode!=="--abi-only") {
  const {chromium}=createRequire(import.meta.url)("playwright-core");
  const browser=await chromium.launch({channel:"msedge",headless:true});
  try {
    await new Promise((resolve,reject)=>server.once("error",reject).listen(0,"127.0.0.1",resolve));
    await check(browser);
  } finally {
    server.close();
    await browser.close();
  }
}
