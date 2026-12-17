// node web/verify-gamepads.mjs [evidence-directory] [garden-web] [islands-web] [--packed|--custom]
// --custom expects both projects built with web/test-gamepads.ps1's fixture.
// Edge and hardware WebGPU, actual Wang gameplay and keyboard events. Only the
// Gamepad API samples, visibility/focus notifications and rAF clock are synthetic.
import assert from "node:assert/strict";
import {createServer} from "node:http";
import {mkdir,readFile,writeFile} from "node:fs/promises";
import {join} from "node:path";
import {createRequire} from "node:module";
import {observe} from "./verify-clock.mjs";
import {installAudioProbe} from "./verify-audio.mjs";

const {chromium}=createRequire(import.meta.url)("playwright-core");
const [out="build/web-gamepads",garden="dist/projects/com.neko233.samples.garden/web",
  islands="dist/projects/com.neko233.samples.islands/web",mode="--source"]=process.argv.slice(2);
assert(["--source","--packed","--custom"].includes(mode));
const custom=mode==="--custom";
await mkdir(out,{recursive:true});
const apps=new Map([["garden",garden],["islands",islands]]);
const types={html:"text/html",mjs:"text/javascript",wasm:"application/wasm",json:"application/json",
  png:"image/png",wgsl:"text/plain"};
const server=createServer(async(req,res)=>{
  const parts=/^\/(garden|islands)\/([a-z_-]+\.[a-z]+)?$/.exec(req.url);
  if (parts) {
    const [,app,name="index.html"]=parts;
    const path=mode==="--source" && name==="game.mjs" ?
      new URL("./game.mjs",import.meta.url) : join(apps.get(app),name);
    try {
      const body=await readFile(path);
      return res.writeHead(200,{"Cache-Control":"no-store",
        "Content-Type":types[name.split(".")[1]]??"application/octet-stream"}).end(body);
    } catch { /* not found */ }
  }
  res.writeHead(404).end();
});

async function check(browser,app) {
  const sprites=app==="garden";
  const page=await browser.newPage({viewport:{width:1280,height:720},reducedMotion:"no-preference"});
  const errors=[],frames=[];
  page.on("pageerror",error=>errors.push(error.message));
  await page.addInitScript(installAudioProbe);
  await page.addInitScript(observe);
  await page.addInitScript(()=>{
    globalThis.pad={index:1,id:"simulated",mapping:"standard",connected:true,axes:[0,0],buttons:[]};
    Object.defineProperty(navigator,"getGamepads",{value:()=>[null,pad.connected?pad:null]});
  });
  await page.goto("http://127.0.0.1:"+server.address().port+"/"+app+"/");
  await page.waitForFunction(()=>document.querySelector("canvas")?.dataset.state==="playing",
    undefined,{polling:50,timeout:15000});
  const gpu=await page.evaluate(async()=>{
    const {vendor,architecture,isFallbackAdapter}=(await navigator.gpu.requestAdapter()).info;
    return {vendor,architecture,isFallbackAdapter};
  });
  assert.equal(gpu.isFallbackAdapter,false);
  async function tick(label,n,keys=[],x=0,event="",aim=0,lt=0,rt=0) {
    const result=await page.evaluate(async({n,keys,x,event,aim,lt,rt})=>{
      pad.connected=event!=="disconnect";
      pad.axes=[x,0,aim,0];
      pad.buttons=Array.from({length:17},(_,i)=>({pressed:keys.includes(i)}));
      pad.buttons[6].value=lt;
      pad.buttons[7].value=rt;
      if (event==="disconnect") window.dispatchEvent(Object.assign(new Event("gamepaddisconnected"),{gamepad:pad}));
      if (event==="blur" || event==="focus") window.dispatchEvent(new Event(event));
      await advance(n);
      return {pose:probe.pose,vertices:probe.vertices};
    },{n,keys,x,event,aim,lt,rt});
    assert.equal(result.vertices,sprites?6:21678*3);
    frames.push({label,n,keys,x,event,aim,lt,rt,...result});
    return result.pose;
  }
  const near=(a,b,msg)=>assert(Math.abs(a-b)<0.0001,msg+": "+a+" != "+b);
  const start=await tick("initial",0),home=start[4];
  const guide=await page.locator("canvas").getAttribute("aria-label");
  assert.match(guide,custom ? /自定义按键/ : /左摇杆/);
  if (!sprites) assert.match(await page.locator("#game small").textContent(),custom ? /自定义按键/ : /LB/);
  const sign=custom?-1:1, right=custom?14:15, left=custom?15:14;
  const step=(await tick("stick enters",1,[],sign*0.35))[4]-home;
  assert(step>0);
  near((await tick("latched",1,[],sign*0.3))[4],home+step*2,"latched");
  near((await tick("released",1,[],sign*0.25))[4],home+step*2,"released");
  near((await tick("D-pad",1,[right],sign*0.3))[4],home+step*3,"D-pad");
  near((await tick("independent",1,[],sign*0.3))[4],home+step*3,"independent");
  await tick("short press sampled",0,[left]);
  near((await tick("release then catch up",5))[4],home+step*2,"single tick");
  await page.keyboard.down("ArrowLeft");
  near((await tick("keyboard + pad",1,[right]))[4],home+step*2,"opposites cancel");
  await tick("queued chord",0,[8,9,right]);
  near((await tick("keyboard survives disconnect",1,[],0,"disconnect"))[4],home+step,"disconnect");
  await page.keyboard.up("ArrowLeft");
  await tick("reconnected",0,[8,9]);
  near((await tick("blur",1,[8,9],1,"blur"))[4],home+step,"blur");
  near((await tick("focus",1,[],0,"focus"))[4],home+step,"focus");
  near((await tick("back alone",1,[8]))[4],home+step,"back");
  near((await tick("start alone",1,[9]))[4],home+step,"start");
  near((await tick("reset chord",1,[8,9]))[4],home,"reset");
  near((await tick("held chord",1,[8,9,right]))[4],home+step,"no auto-reset");
  if (custom) {
    near((await tick("RS + aim",1,[11],0,"",.35))[4],home+2*step,"one movement");
    near((await tick("aim alone",1,[],0,"",.3))[4],home+3*step,"aim held");
    near((await tick("aim released",1,[],0,"",.25))[4],home+3*step,"aim release");
    await tick("LS tap",0,[10]);
    near((await tick("LS released",5))[4],home+4*step,"LS tap during catch-up");
  }
  if (!sprites) {
    await tick("release",1);
    await tick("reset position",1,[8,9]);
    for (let i=0;i<3;i++) await tick("approach target",8,[right]);
    if (custom) assert.equal((await tick("unbound south",1,[0]))[1],0);
    const score=custom ? await tick("east pickup",1,[1]) : await tick("south pickup",1,[0]);
    assert.equal(score[1],1);
    assert.equal(score[11],100);
    if (custom) {
      near((await tick("unbound bumper",1,[4]))[0],score[0],"no orbit");
      assert.notEqual((await tick("LT",1,[],0,"",0,.35))[0],score[0]);
      near((await tick("RT",1,[],0,"",0,.25,.35))[0],score[0],"orbit back");
    } else {
      assert.notEqual((await tick("left bumper",1,[4]))[0],score[0]);
      near((await tick("north",1,[3]))[0],score[0],"orbit back");
    }
  }
  await page.screenshot({path:join(out,app+".png")});
  assert.deepEqual(errors,[]);
  await page.close();
  await writeFile(join(out,app+".json"),JSON.stringify({app,gpu,mode,guide,source:"simulated standard gamepad",frames},null,2));
  console.log("PASS",app,mode,gpu.vendor,gpu.architecture,"frames",frames.length,"step",step);
}

const browser=await chromium.launch({channel:"msedge",headless:true});
try {
  await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
  for (const app of apps.keys()) await check(browser,app);
} finally {
  await browser.close();
  server.close();
}
