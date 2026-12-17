// Playwright keyboard events and a test clock, without replacing packaged assets.
// Compare the browser's pose with the same Wang binary driven by explicit masks.
import assert from "node:assert/strict";
import {mkdir,readFile,writeFile} from "node:fs/promises";
import {createServer} from "node:http";
import {createRequire} from "node:module";
import {join} from "node:path";
import {pathToFileURL} from "node:url";
import {observe} from "./verify-clock.mjs";
import {installAudioProbe} from "./verify-audio.mjs";

const [out,garden,islands,mode]=process.argv.slice(2);
assert(out && garden && islands && ["--default","--custom"].includes(mode));
const custom=mode==="--custom";
const apps={demo2d:garden,demo3d:islands};
await mkdir(out,{recursive:true});
const types={html:"text/html",mjs:"text/javascript",wasm:"application/wasm",json:"application/json",
  png:"image/png",wgsl:"text/plain"};
const server=createServer(async(req,res)=>{
  const match=/^\/(demo2d|demo3d)\/([a-z0-9_-]+\.[a-z]+)?$/.exec(req.url);
  if (match) {
    const [,app,name="index.html"]=match;
    try {
      const body=await readFile(join(apps[app],name));
      return res.writeHead(200,{"Cache-Control":"no-store",
        "Content-Type":types[name.split(".")[1]]??"application/octet-stream"}).end(body);
    } catch { /* no optional asset */ }
  }
  res.writeHead(404).end();
});

async function check(browser,app) {
  const sprites=app==="demo2d";
  const errors=[],frames=[];
  const page=await browser.newPage({viewport:{width:1280,height:720}});
  page.on("pageerror",error=>errors.push(error.message));
  await page.addInitScript(installAudioProbe);
  await page.addInitScript(observe);
  await page.addInitScript(()=>{
    const request=GPUAdapter.prototype.requestDevice;
    GPUAdapter.prototype.requestDevice=function(...args) {
      const {vendor,architecture,isFallbackAdapter}=this.info;
      globalThis.gpu={vendor,architecture,isFallbackAdapter};
      return request.apply(this,args);
    };
    globalThis.pads=[];
    Object.defineProperty(navigator,"getGamepads",{value:()=>pads});
  });
  await page.goto("http://127.0.0.1:"+server.address().port+"/"+app+"/");
  await page.locator('canvas[data-state="playing"]').waitFor({timeout:15000});
  const gpu=await page.evaluate(()=>globalThis.gpu);
  assert.equal(gpu.isFallbackAdapter,false);
  const guide=await page.locator("canvas").getAttribute("aria-label");
  if (custom) {
    assert.doesNotMatch(guide,/WASD/);
    const hud=page.locator("#game small");
    await hud.waitFor({state:"visible"});
    for (const text of [guide,await hud.textContent()]) {
      assert.match(text,/J\/← 左移/);
      assert.match(text,sprites ? /K 右移\+选项1/ : /K 右移\+左转/);
    }
  } else assert.match(guide,/WASD/);
  const {createGame}=await import(pathToFileURL(join(apps[app],"game.mjs")));
  const game=await createGame(await readFile(join(apps[app],"gameplay.wasm")),sprites);
  const pose=new Float32Array(68);
  const keys=page.keyboard;
  async function tick(label,n,mask=0,held=mask) {
    if (n>1 && mask!==held) {
      game.frame(1,mask,pose);
      game.frame(n-1,held,pose);
    } else game.frame(n,mask,pose);
    const sample=await page.evaluate(async n=>{
      await advance(n);
      return {pose:probe.pose,vertices:probe.vertices};
    },n);
    assert.equal(sample.vertices,sprites?6:21678*3,label);
    assert.deepEqual(sample.pose,Array.from(pose.slice(0,12)),label);
    frames.push({label,n,mask,held,...sample});
  }
  try {
    const left=custom?"KeyJ":"KeyA";
    await tick("initial",0);
    await keys.press(custom?"KeyA":"KeyJ");
    await tick("unbound",1);
    await keys.down(left);
    await tick("left",2,1);
    await keys.down("ArrowLeft");
    await tick("aliases",1,1);
    await keys.up(left);
    await tick("remaining alias",3,1);
    await page.evaluate(()=>pads.push({id:"sim",index:0,connected:true,mapping:"standard",axes:[1,0],buttons:[]}));
    await tick("keyboard + pad",1,3);
    await page.evaluate(()=>{ pads.length=0; });
    await tick("disconnect",1,1);
    await keys.up("ArrowLeft");
    await keys.press("KeyD");
    await tick("queued tap",0,2);
    await tick("catch up",6,2,0);
    await keys.down("KeyD");
    await keys.press("KeyR");
    await page.evaluate(()=>dispatchEvent(new Event("blur")));
    await tick("blur clears pending and held",1);
    await page.evaluate(()=>dispatchEvent(new Event("focus")));
    await keys.up("KeyD");
    await tick("focus",1);
    await keys.down("KeyR");
    await tick("reserved restart",1,128);
    await keys.down("KeyD");
    await tick("held restart",3,2);
    await keys.up("KeyD");
    await keys.up("KeyR");
    await keys.press("KeyR");
    await tick("restart again",1,128);
    if (sprites) {
      await keys.down("KeyW");
      for (let i=0;i<150 && pose[2]!==1;i++) await tick("reach upgrade",8,4);
      await keys.up("KeyW");
      assert.equal(pose[2],1);
      await keys.down(custom?"KeyK":"Digit1");
      await tick("upgrade edge",3,custom?18:16,custom?2:0);
      assert.equal(pose[2],0);
      await tick("movement remains",2,custom?2:0);
      await keys.up(custom?"KeyK":"Digit1");
    } else {
      await keys.down(custom?"KeyK":"KeyQ");
      await tick("orbit",3,custom?18:16);
      await tick("orbit held",2,custom?18:16);
      await keys.up(custom?"KeyK":"KeyQ");
    }
    await page.screenshot({path:join(out,app+".png")});
    const cdp=await page.context().newCDPSession(page);
    await cdp.send("Emulation.setTouchEmulationEnabled",{enabled:true});
    const touch=(type,...touchPoints)=>cdp.send("Input.dispatchTouchEvent",{type,touchPoints});
    if (sprites) {
      await touch("touchStart",{x:600,y:360});
      await touch("touchMove",{x:480,y:360});
    } else {
      const button=page.locator('[data-key="KeyA"]');
      await button.waitFor({state:"visible",timeout:5000});
      const {x,y,width,height}=await button.boundingBox();
      await touch("touchStart",{x:x+width/2,y:y+height/2});
    }
    await touch("touchEnd");
    await tick("touch left despite keyboard map",3,1,0);
    assert.deepEqual(errors,[]);
    await writeFile(join(out,app+".json"),JSON.stringify({app,mode,gpu,guide,frames},null,2));
    console.log("PASS",app,mode,gpu.vendor,gpu.architecture,"frames",frames.length);
  } finally { game.close(); await page.close(); }
}

const {chromium}=createRequire(import.meta.url)("playwright-core");
const browser=await chromium.launch({channel:"msedge",headless:true});
try {
  await new Promise((ok,fail)=>server.once("error",fail).listen(0,"127.0.0.1",ok));
  for (const app of Object.keys(apps)) await check(browser,app);
} finally { await browser.close(); server.close(); }
