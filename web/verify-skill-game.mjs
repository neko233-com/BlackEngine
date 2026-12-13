// node web/verify-skill-game.mjs <build/web/skill-...> [--abi-only]
// No gameplay edits or input shims. Replay the packaged ABI against GPU writes.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {lstat,mkdtemp,readFile,writeFile} from "node:fs/promises";
import {createServer} from "node:http";
import {createRequire} from "node:module";
import {basename,dirname,join,resolve} from "node:path";
import {fileURLToPath,pathToFileURL} from "node:url";
import {observe} from "./verify-clock.mjs";

const [build,mode]=process.argv.slice(2);
assert(build && (!mode || mode==="--abi-only"),"Expected skill build directory and optional --abi-only");
const root=resolve(build),dir=join(root,"player");
assert.equal(dirname(root),fileURLToPath(new URL("../build/web",import.meta.url)));
assert.match(basename(root),/^skill-[a-f0-9]{32}$/);
assert((await lstat(root)).isDirectory() && (await lstat(dir)).isDirectory());
const proof=await mkdtemp(join(root,"proof-"));
console.log("Web skill evidence:",proof);
const load=name=>readFile(join(dir,name));
const digest=data=>createHash("sha256").update(data).digest("hex");
const wasmBinary=await load("gameplay.wasm"), wasm=digest(wasmBinary);
assert.equal((await load("index.html")).toString().match(/<canvas [^>]* data-game="([^"]+)"/)?.[1],wasm);
assert.equal(JSON.parse(await load("updates.json")),null);
await assert.rejects(lstat(join(dir,"dev-game.mjs")),{code:"ENOENT"});
const {default:instantiate}=await import(pathToFileURL(join(dir,"gameplay.mjs")));
const {bindSession}=await import(pathToFileURL(join(dir,"game.mjs")));
const mod=await instantiate({wasmBinary});
mod._BEGameInit();
const session=()=>bindSession(mod,mod._BEGameCreate(),false);
const game=session(),peer=session(),frames=[];
const pose=new Float32Array(68),other=new Float32Array(68);
function step(label,buttons,ticks=1) {
  // Host catch-up is capped at eight 60 Hz steps per render.
  do {
    const n=Math.min(8,ticks);
    game.frame(n,buttons,pose);
    assert(pose.every(Number.isFinite),label);
    ticks-=n;
    frames.push({label:ticks?label+"-"+ticks:label,buttons,ticks:n,pose:Array.from(pose.slice(0,12))});
  } while (ticks);
}
function expect(x,score=0) {
  const label=frames.at(-1).label;
  assert(Math.abs(pose[4]-x)<0.0001,label+": unexpected X="+pose[4]);
  assert.equal(pose[1],score,label+": score");
  assert.equal(pose[11],score?100:0,label+": collectible visibility");
}

try {
  step("spawn",0,0);
  const start=pose.slice();
  function reset(label) {
    step(label,128);
    assert.deepEqual(pose,start,label);
  }
  step("neutral",0,25);
  reset("reset-before-charge");
  peer.frame(8,64,other);
  step("hold",64,24);
  expect(0);
  assert(pose[5]>0.62,"Missing charge cue");
  const charged=pose.slice();
  step("zero-tick-release",0,0);
  assert.deepEqual(pose,charged,"Zero-tick redraw consumed release");
  step("dash",0);
  expect(1.92);
  step("no-repeat",0,8);
  expect(1.92);
  step("pickup",64);
  expect(1.92,1);
  reset("reset-after-pickup");
  // A second handle in the same WASM heap must retain its own partial charge.
  peer.frame(8,64,other);
  peer.frame(8,64,other);
  peer.frame(1,0,other);
  assert(Math.abs(other[4]-1.92)<0.0001 && other[1]===0,"Session isolation");

  step("tap",64,8);
  step("jump",0,8);
  expect(0);
  assert(pose[5]>0.62,"Tap did not lift the avatar above its normal idle bob");
  const tapHeight=pose[5];
  step("land",0,16);
  assert(pose[5]<=0.621);
  reset("reset-before-short-charge");
  step("hold-under-threshold",64,23);
  assert(pose[5]<=0.621,"Charge cue activated one tick too early");
  step("no-dash",0,8);
  expect(0);
  assert(pose[5]>tapHeight,"Longer uncharged press did not produce the higher hop");
  reset("reset-before-command");
  step("down",8);
  step("right",2);
  step("command",64);
  expect(2.48);
  step("still-down",64,24);
  expect(2.48);
  step("command-release",0);
  expect(2.48);
  reset("reset-before-boundary");
  step("window-down",8);
  step("wait",0,28);
  step("window-right",2);
  step("command-at-30",64);
  expect(2.48);
  reset("reset-before-expiry");
  step("early-down",8);
  step("late",0,29);
  step("late-right",2);
  step("expired-at-31",64);
  expect(0.08);
  reset("reset-before-interruption");
  step("interrupted-down",8);
  step("interrupted-right",2);
  reset("interrupt");
  step("cancelled",64);
  expect(0);
  reset("reset-before-touch");
  // The browser touch button will be tapped between frames and latched once.
  step("touch",64);
  step("touch-jump",0,8);
  expect(0);
  assert(pose[5]>0.62);
  reset("finish");
} finally {
  game.close();
  peer.close();
}
await writeFile(join(proof,"abi.json"),JSON.stringify({wasm,frames},null,2));
console.log("Packaged skill game WASM: tap, charge, pickup, ordered input, timeout, reset and two sessions passed");

async function check(browser,url) {
  const page=await browser.newPage({viewport:{width:1280,height:720},hasTouch:true,reducedMotion:"no-preference"});
  const errors=[],samples=[];
  page.on("pageerror",err=>errors.push(err.message));
  await page.route("**/*",r=>r.request().url().startsWith(url)?r.continue():r.abort());
  await page.addInitScript(observe);
  await page.addInitScript(()=>{
    const request=GPUAdapter.prototype.requestDevice;
    GPUAdapter.prototype.requestDevice=async function(...args) {
      const {vendor,architecture,isFallbackAdapter}=this.info;
      globalThis.adapter={vendor,architecture,isFallbackAdapter};
      const device=await request.apply(this,args);
      globalThis.testQueue=device.queue;
      return device;
    };
  });
  await page.goto(url);
  await page.locator('canvas[data-state="playing"]').waitFor({timeout:15000});
  const gpu=await page.evaluate(()=>globalThis.adapter);
  assert.equal(gpu.isFallbackAdapter,false,"Hardware WebGPU required");
  assert(gpu.vendor && !/swiftshader|software|llvmpipe|warp/i.test(JSON.stringify(gpu)));
  const keys=[[2,"KeyD"],[8,"KeyS"],[64,"Space"],[128,"KeyR"]];
  let held=0;
  const images={};
  for (const {label,buttons,ticks,pose} of frames) {
    const next=label==="touch"?0:buttons;
    for (const [bit,key] of keys) {
      if ((held^next)&bit) await page.keyboard[next&bit?"down":"up"](key);
    }
    held=next;
    if (label==="touch") await page.locator('[data-key="Space"]').tap();
    const sample=await page.evaluate(async n=>{
      await advance(n);
      await testQueue.onSubmittedWorkDone();
      return {vertices:probe.vertices,pose:probe.pose,score:document.querySelector("#game span").textContent};
    },ticks);
    assert.equal(sample.vertices,65034,label);
    assert.deepEqual(sample.pose,pose,label+": WebGPU uniform != WASM pose");
    assert.equal(sample.score,pose[1]+" / 3",label);
    samples.push({label,...sample});
    if (["neutral","dash","pickup","jump","command","touch-jump"].includes(label)) {
      // Crop away HUD and buttons. Neutral and dash have exactly the same simulation age.
      images[label]=digest(await page.screenshot({path:join(proof,label+".png"),
        clip:{x:360,y:140,width:560,height:440}}));
    }
  }
  await page.keyboard.up("KeyR");
  assert.notEqual(images.neutral,images.dash,"Dash did not affect visible pixels");
  assert.deepEqual(errors,[]);
  await writeFile(join(proof,"gpu.json"),JSON.stringify({wasm,browser:browser.version(),gpu,samples,images},null,2));
  console.log("Edge WebGPU skill game: keyboard, touch, HUD, draw calls and GPU poses passed",gpu);
}

if (mode!=="--abi-only") {
  const {chromium}=createRequire(import.meta.url)("playwright-core");
  const browser=await chromium.launch({channel:"msedge",headless:true});
  const types={html:"text/html",mjs:"text/javascript",wasm:"application/wasm",json:"application/json",
    png:"image/png",wgsl:"text/plain"};
  const server=createServer(async(req,res)=>{
    const name=req.url==="/"?"index.html":req.url.slice(1);
    if (req.method==="GET" && /^[a-z0-9_-]+\.[a-z]+$/.test(name)) {
      try {
        if ((await lstat(join(dir,name))).isFile()) {
          const body=await load(name);
          return res.writeHead(200,{"Content-Type":types[name.split(".")[1]]??"application/octet-stream"}).end(body);
        }
      } catch { /* missing asset */ }
    }
    res.writeHead(404).end();
  });
  try {
    await new Promise((ok,fail)=>server.once("error",fail).listen(0,"127.0.0.1",ok));
    await check(browser,"http://127.0.0.1:"+server.address().port+"/");
  } finally {
    server.close();
    await browser.close();
  }
}
