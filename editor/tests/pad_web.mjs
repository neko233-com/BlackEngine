// Only the standard gamepad reports and rAF timing are simulated. All game
// modules, resources and shaders are fetched directly from the QA export.
import assert from "node:assert/strict";
import {createServer} from "node:http";
import {readFile,writeFile} from "node:fs/promises";
import {join} from "node:path";
import {pathToFileURL} from "node:url";
import {createRequire} from "node:module";

const {chromium}=createRequire(import.meta.url)("playwright-core");
const [engine,out,kind]=process.argv.slice(2);
const {observe}=await import(pathToFileURL(join(engine,"web/verify-clock.mjs")));
const sprites=kind==="2d",dir=join(out,"players/web");
const mime={html:"text/html; charset=utf-8",mjs:"text/javascript",json:"application/json",
  wasm:"application/wasm",wgsl:"text/plain",png:"image/png",bemesh:"application/octet-stream",
  betex:"application/octet-stream",beaudio:"application/octet-stream"};
const server=createServer(async(req,res)=>{
  const file=req.url==="/"?"index.html":req.url.slice(1);
  const ext=/^[a-z0-9-]+\.([a-z]+)$/.exec(file)?.[1];
  if(!Object.hasOwn(mime,ext)) return res.writeHead(404).end();
  try {
    const data=await readFile(join(dir,file));
    res.writeHead(200,{"Content-Type":mime[ext],"Cache-Control":"no-store"}).end(data);
  } catch {res.writeHead(404).end();}
});

const browser=await chromium.launch({channel:"msedge",headless:true});
try {
  await new Promise((ok,fail)=>server.once("error",fail).listen(0,"127.0.0.1",ok));
  const url="http://127.0.0.1:"+server.address().port+"/";
  const page=await browser.newPage({viewport:{width:1280,height:720},serviceWorkers:"block"});
  const errors=[],frames=[];
  page.on("pageerror",error=>errors.push(error.message));
  await page.route("**/*",route=>route.request().url().startsWith(url)?route.continue():route.abort());
  await page.addInitScript(observe);
  await page.addInitScript(()=>{
    globalThis.pad={index:1,id:"synthetic",mapping:"standard",connected:true};
    globalThis.sample=(keys=[],axes=[0,0,0,0],rt=0)=>{
      pad.axes=axes;
      pad.buttons=Array.from({length:17},(_,i)=>({pressed:keys.includes(i),
        value:i===7?rt:Number(keys.includes(i))}));
    };
    sample();
    Object.defineProperty(navigator,"getGamepads",{value:()=>[null,pad]});
    const configure=GPUCanvasContext.prototype.configure;
    GPUCanvasContext.prototype.configure=function(config){
      const {vendor,architecture,isFallbackAdapter}=config.device.adapterInfo;
      globalThis.adapter={vendor,architecture,isFallbackAdapter};
      configure.call(this,config);
    };
  });
  await page.goto(url);
  await page.waitForFunction(()=>["playing","failed"].includes(document.querySelector("canvas")?.dataset.state),
    undefined,{polling:50,timeout:15000});
  const canvas=page.locator("canvas");
  assert.equal(await canvas.getAttribute("data-state"),"playing",await page.locator("output").innerText());
  const gpu=await page.evaluate(()=>adapter);
  assert.equal(gpu.isFallbackAdapter,false,"Expected hardware WebGPU");
  // Exercise all 18 slots through the exact game.mjs served to the player.
  const masks=await page.evaluate(async sprites=>{
    const {gamepadInput}=await import("./game.mjs");
    const input=gamepadInput(sprites,{play(){}});
    const values=[];
    for (const button of [14,15,12,13,0,1,2,3,4,5,6,7,10,11]) {
      sample([button],undefined,button===7?1:0);
      input.clear();input.poll();values.push(input.pending);
    }
    for(const aim of [[-1,0],[1,0],[0,-1],[0,1]]) {
      sample([],[0,0,...aim]); input.clear();input.poll();values.push(input.pending);
    }
    sample();
    return values;
  },sprites);
  assert.deepEqual(masks,[1,2,4,8,0,64,16,32,16,32,0,18,0,0,0,0,0,0]);

  async function tick(label,ticks,keys=[],rt=0) {
    const data=await page.evaluate(async({ticks,keys,rt})=>{
      sample(keys,undefined,rt);
      await advance(ticks);
      return {pose:probe.pose,vertices:probe.vertices};
    },{ticks,keys,rt});
    assert.equal(data.vertices,sprites?6:21678*3);
    frames.push({label,ticks,keys,rt,...data});
    return data.pose;
  }
  const start=await tick("idle",0);
  assert.match(await canvas.getAttribute("aria-label"),/自定义按键/);
  const right=await tick("right",1,[15]);
  const dx=right[4]-start[4];
  assert(dx>0);
  const near=(a,b)=>assert(Math.abs(a-b)<0.0001,a+" != "+b);
  const below=await tick("rt below",1,[],.34);
  near(below[4],right[4]);
  const combined=await tick("rt entered",1,[],.35);
  near(combined[4],right[4]+dx);
  const latched=await tick("rt held",1,[],.3);
  near(latched[4],combined[4]+dx);
  const released=await tick("rt released",1,[],.25);
  near(released[4],latched[4]);
  if (!sprites) {
    assert.notEqual(combined[0],start[0],"RT did not orbit");
    assert.notEqual(latched[0],combined[0]);
    near(released[0],latched[0]);
  }
  const reset=await tick("reserved reset",1,[8,9]);
  near(reset[4],start[4]);
  if (sprites) {
    // Stop on the first upgrade. No project code or game time is rewritten.
    const cards=await page.evaluate(async()=>{
      for(let i=0;i<300 && probe.pose[2]===0;i++) await advance(8);
      return probe.pose[2];
    });
    assert.equal(cards,1,"Expected upgrade choices");
    assert.equal((await tick("unbound south",1,[0]))[2],1);
    assert.equal((await tick("east choice",1,[1]))[2],0);
  } else {
    for(let i=0;i<3;i++) await tick("approach",8,[15]);
    assert.equal((await tick("unbound south",1,[0]))[1],0);
    const score=await tick("east pickup",1,[1]);
    assert.equal(score[1],1);
    assert.equal(score[11],100);
  }
  await page.screenshot({path:join(out,"pad-web.png")});
  assert.deepEqual(errors,[]);
  await writeFile(join(out,"pad-web.json"),JSON.stringify({
    edge:browser.version(),gpu,kind,simulated:true,masks,frames
  },null,2)+"\n");
} finally {
  await browser.close();
  server.close();
}
