import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {createHash} from "node:crypto";
import {readFile,writeFile} from "node:fs/promises";
import {join} from "node:path";
import {geometry} from "./geometry.mjs";
import {bank,inspectAudio} from "./verify-audio.mjs";

const event = (page,reason) => page.waitForEvent("console",{predicate:m=>m.text().includes(reason),timeout:10000});
const wait = (page,id,version) => page.locator('canvas[data-behavior="'+id+'"][data-scene-version="'+version+'"]')
  .waitFor({timeout:10000});
function edited(src,fields) {
  const copy = Buffer.from(src);
  for (const [index,val] of fields) copy.writeFloatLE(val,index*4);
  return copy;
}
async function cooked(evidence,name) {
  const path = join(evidence,name+".bemesh");
  execFileSync(process.env.WANG_EXE || (process.platform==="win32"?"../wang/target/release/wang.exe":"../wang/target/release/wang"),
    ["run","tools/be.wang","--","cook","scene","assets/"+name+".scene.json",path],{stdio:"inherit",windowsHide:true});
  return readFile(path);
}
async function frame(page,id,version) {
  await wait(page,id,version);
  const shot = await page.evaluate(()=>globalThis.captureFrame());
  assert.equal(await page.locator("canvas").getAttribute("data-triangles"),"32");
  assert.equal(await page.evaluate(()=>globalThis.badDraws),0);
  return shot;
}
export async function verifyBehavior({page,bundle,dir,evidence,baseline}) {
  const canvas = page.locator("canvas");
  const main = await cooked(evidence,"behavior");
  const night = await cooked(evidence,"behavior-night");
  const load = file => readFile(join(dir,file));
  const {vertices,behavior} = await geometry(await load("wang_wasm.wasm"),await load("bundle.json"));
  assert.equal(behavior.initial,10);
  assert.equal(behavior.key,27);
  assert.deepEqual(Buffer.from(vertices.buffer),main,"Wang Web geometry differs from cooked BE2");
  assert.deepEqual(night.subarray(120*4),main.subarray(120*4),"geometry unexpectedly changed");
  const texture = await load("base.betex"), audio = await load("base.beaudio"), rgb = Buffer.from([244,91,64]);
  const publish = (version,group="main",alternate=night) => {
    const asset = (id,kind,bytes) => "A:"+id+":"+bundle.asset(kind,bytes);
    return bundle.root(version,["BPK2:10000:"+group,asset("tint","BE1",rgb),asset("warm","BE3",texture),
      asset("audio","BE5",audio),asset("mainmesh","BE2",main),asset("alternate","BE2",alternate),
      "P:common:tint,warm,audio","P:main:common,mainmesh","P:night:common,alternate"].join("\n"));
  };
  // Real elapsed time and trusted gestures, no changes to system volume.
  await canvas.click();
  await wait(page,20,0);
  assert.equal(await canvas.getAttribute("data-state"),"playing");
  await canvas.click({button:"right"});
  await wait(page,30,0);
  const voices = (await inspectAudio(page)).voices;
  assert.deepEqual(voices.map(v=>v.frames),baseline.map(c=>c.left.length));
  assert(voices.every(v=>v.gain===0));
  await wait(page,10,0); // state 30 expires after 120 ticks
  await page.clock.install();
  bundle.enabled = true;
  bundle.current = publish(1);
  await page.reload();
  await wait(page,10,1);
  await page.waitForFunction(()=>globalThis.yaw>0.1);
  await page.keyboard.press("Space");
  const before = await frame(page,20,1);
  assert.equal(before.tint,0x34d399);
  assert.equal(before.lift,Math.fround(0.35));
  assert(before.yaw>0);
  await page.screenshot({path:join(evidence,"webgpu-behavior-main.png")});
  const tick = () => page.clock.fastForward(31000);
  bundle.requests.length = 0;
  bundle.current = publish(2,"night");
  await tick();
  const hot = await frame(page,20,2);
  assert.equal(hot.tint,0xa855f7);
  assert.equal(hot.lift,Math.fround(0.7));
  assert.equal(hot.yaw,before.yaw);
  assert.notEqual(before.hash,hot.hash);
  for (const point of ["peak","small","floor"]) assert.deepEqual(before[point],hot[point]);
  const downloads = bundle.requests.filter(n=>n.endsWith(".bechunk"));
  assert.deepEqual(downloads,[createHash("sha256").update(night).digest("hex")+".bechunk"]);
  await page.screenshot({path:join(evidence,"webgpu-behavior-night.png")});
  const rejected = [];
  async function reject(candidate,reason) {
    const warning = event(page,reason);
    bundle.current = candidate;
    await tick();
    await warning;
    assert.deepEqual(await frame(page,20,2),hot,reason);
    rejected.push(reason);
  }
  for (const [slot,bad,reason] of [[22,0,"header"],[23,99,"initial"],[25,99,"target"],[27,1,"timeout"],
    [29,NaN,"integer"],[32,10,"order"],[36,20,"timeout"],[38,0.5,"integer"],[39,10001,"output"],[49,1,"padding"]]) {
    await reject(publish(3,"night",edited(night,[[slot,bad]])),"invalid BE2 behavior "+reason);
  }
  await reject(bundle.catalog(3,[rgb,night.subarray(0,480),texture,audio]),"invalid BE2 length");
  // A valid replacement with a different key must not reset the cursor
  // before GPU preparation AND the cache transaction both succeed.
  await page.evaluate(()=>{globalThis.rejectUpload=true;});
  await reject(publish(3,"night",edited(night,[[22,99]])),"failed to allocate BE4");
  bundle.current = null;
  await page.emulateMedia({reducedMotion:"reduce"});
  const offline = event(page,"BE4 generation 2: Failed to fetch");
  await page.reload();
  await offline;
  const cold = await frame(page,30,2);
  assert.equal(cold.yaw,0);
  assert.equal(cold.tint,0xfbbf24);
  assert.equal(cold.lift,1);
  await page.screenshot({path:join(evidence,"webgpu-behavior-cold.png")});
  await page.keyboard.press("2");
  const afterInput = await frame(page,20,2);
  assert.equal(afterInput.tint,hot.tint);
  // Even with no animation loop, an action must immediately redraw.
  assert.notEqual(cold.hash,afterInput.hash);
  assert.equal(await canvas.getAttribute("data-state"),"paused");
  // Remap state 20 to 21 (including its two inbound edges), invalidating the cursor.
  bundle.current = publish(3,"night",edited(night,[[25,21],[32,21],[42,21]]));
  await tick();
  const removed = await frame(page,30,3);
  assert.equal(removed.hash,cold.hash);
  bundle.current = publish(4,"night",edited(main,[[22,99]]));
  await tick();
  const rekeyed = await frame(page,10,4);
  assert.equal(rekeyed.tint,0xf45b40);
  assert.equal(rekeyed.lift,0);
  assert.equal(rekeyed.yaw,0);
  await writeFile(join(evidence,"webgpu-behavior.json"),JSON.stringify({
    before,hot,downloads,rejected,cold,afterInput,removed,rekeyed,voices,
  },null,2));
  console.log("BE2 behavior PASS: primary + secondary, timeout, phase migration, rejected swaps, cold boot, missing ID + new key");
}

// Add a single-layer table after the legacy regressions, before switching to
// the separate BE4 scope. Independent BE1/3/5 updates must not reset state 20.
export async function verifyIndependentBehavior({page,mesh,tile,release,evidence,setScene,updateOthers}) {
  const behavior = (await cooked(evidence,"behavior")).subarray(84,480);
  const model = Buffer.concat([mesh.subarray(0,84),behavior,mesh.subarray(84)]);
  const tick = () => page.clock.fastForward(31000);
  setScene(release(3,model,"BE2"));
  await tick();
  await wait(page,10,3);
  await page.keyboard.press("Space");
  await wait(page,20,3);
  const held = await page.evaluate(()=>globalThis.captureFrame());
  updateOthers(release(5,[1,2,3]),release(8,tile,"BE3"),release(3,bank(2048),"BE5"));
  await tick();
  await page.locator('canvas[data-version="5"][data-texture-version="8"][data-audio-version="3"]').waitFor({timeout:10000});
  await wait(page,20,3);
  const kept = await page.evaluate(()=>globalThis.captureFrame());
  assert.equal(kept.tint,0x34d399);
  assert.equal(held.yaw,kept.yaw);
  const warning = event(page,"invalid BE2 behavior target");
  setScene(release(4,edited(model,[[25,88]]),"BE2"));
  await tick();
  await warning;
  await wait(page,20,3);
  await page.keyboard.press("Space");
  await wait(page,10,3);
  const restored = await page.evaluate(()=>globalThis.captureFrame());
  assert.equal(restored.tint,0x010203);
  setScene("offline");
  const offline = event(page,"BE2 Failed to fetch");
  await page.reload();
  await offline;
  await wait(page,10,3);
  await writeFile(join(evidence,"webgpu-behavior-independent.json"),JSON.stringify({held,kept,restored},null,2));
  console.log("Independent behavior PASS: BE2 validation, BE1 tint fallback, BE3 + BE5 isolation, offline");
}
