// Reference demo2d only. The host never synthesizes gameplay, draws or HUD.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {execFileSync} from "node:child_process";
import {readFile,writeFile} from "node:fs/promises";
import {join} from "node:path";
import {pathToFileURL} from "node:url";
const sha = data => createHash("sha256").update(data).digest("hex");

async function abi(dir) {
  const bytes = await readFile(join(dir,"gameplay.wasm"));
  const {createGame} = await import(pathToFileURL(join(dir,"game.mjs")));
  const game = await createGame(bytes,true);
  const frame = (n,key)=>{
    const pose = new Float32Array(68);
    game.frame(n,key,pose);
    return Array.from(pose.slice(0,19));
  };
  const batch = new Float32Array(8192);
  try {
    const initial = frame(0,0);
    assert.equal(initial[4],64);
    assert.throws(()=>frame(9,0));
    assert.throws(()=>game.batch(0,720,batch));
    assert(batch.every(n=>n===0),"partial batch escaped");
    const landscape=game.batch(1280,720,batch);
    assert.deepEqual([...batch.slice(0,4)],[.5,.5,1,1]);
    const hash=sha(batch.subarray(0,landscape*8));
    const portrait=game.batch(720,1280,batch);
    assert.notEqual(hash,sha(batch.subarray(0,portrait*8)));
    frame(8,2);frame(8,2);
    const moved=frame(8,2);
    assert.equal(moved[4],Math.fround(82.4));
    assert.deepEqual(frame(0,128),moved);
    assert.deepEqual(frame(1,128),initial);
    return {wasm:sha(bytes),landscape,portrait,initial,moved};
  } finally {game.close();}
}

async function snapshot(page,version,expected) {
  const selector=["version","scene-version","texture-version","audio-version"].map(k=>'[data-'+k+'="'+version+'"]').join("");
  await page.locator("canvas"+selector).waitFor({timeout:10000});
  const frame=await page.evaluate(()=>globalThis.captureFrame());
  const data=await page.evaluate(async()=>{
    const digest=async b=>Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",b)),n=>n.toString(16).padStart(2,"0")).join("");
    return {count:spriteCount,pose:Array.from(pose.slice(0,19)),errors:badDraws,
      batch:await digest(boundBytes.subarray(0,spriteWords)),atlas:await digest(atlas)};
  });
  assert.equal(data.errors,0);
  assert(data.count>50 && data.count<=1024);
  assert.equal(data.atlas,sha(expected.subarray(12)));
  assert.equal(frame.depth,1);
  return {...data,gpu:frame.hash,uploads:frame.uploads};
}

export async function verifySprites({page,browser,url,dir,bundle,evidence,project,enable}) {
  const probe=await abi(dir);
  const load=file=>readFile(join(dir,file));
  const day=await load("base.betex"), scene=await load("base.bemesh"), cues=await load("base.beaudio");
  const path=join(evidence,"night.betex");
  execFileSync(process.env.WANG_EXE || (process.platform==="win32"?"../wang/target/release/wang.exe":"../wang/target/release/wang"),
    ["run","tools/be.wang","--","cook","texture",join(project,"assets/sprites-night.png"),path],{windowsHide:true,stdio:"inherit"});
  const night=await readFile(path);
  assert.notEqual(sha(day),sha(night));
  assert.equal(await page.locator("#game").count(),0,"3D HUD in sprite mode");
  const start=await snapshot(page,0,day);
  const wrong=Buffer.from(day);
  wrong.writeUInt32LE(1024,4);
  wrong.writeUInt32LE(256,8);
  const array=Buffer.concat([day,night.subarray(12)]);
  array.write("BTX2");
  array.writeUInt16LE(512,4);array.writeUInt16LE(512,6);array.writeUInt32LE(2,8);
  for (const bytes of [wrong,array]) {
    const broken=await browser.newPage();
    await broken.route("**/base.betex",r=>r.fulfill({body:bytes}));
    await broken.goto(url);
    await broken.locator('canvas[data-state="failed"]').waitFor({timeout:10000});
    assert.match(await broken.locator("output").innerText(),/512x512 BTX1/);
    await broken.close();
  }
  const graph=(version,texture)=>bundle.root(version,[
    "BPK2:10000:main","A:jade:"+bundle.asset("BE1",Buffer.from([66,222,173])),
    "A:arena:"+bundle.asset("BE2",scene),"A:art:"+bundle.asset("BE3",texture),
    "A:cues:"+bundle.asset("BE5",cues),"P:common:jade,arena,cues","P:main:common,art",
  ].join("\n"));
  bundle.current=graph(1,day);
  enable();
  await page.clock.install();
  await page.reload();
  const wait=pred=>page.waitForFunction(pred,undefined,{timeout:22000});
  await snapshot(page,1,day);
  await page.keyboard.down("ArrowRight");
  await wait(()=>pose[4]>80);
  await page.keyboard.up("ArrowRight");
  const moved=await snapshot(page,1,day);
  assert(moved.pose[4]>80);
  const cdp=await page.context().newCDPSession(page);
  const touch=(type,...touchPoints)=>cdp.send("Input.dispatchTouchEvent",{type,touchPoints});
  await touch("touchStart",{x:600,y:360});
  await touch("touchMove",{x:480,y:360});
  await wait(()=>pose[4]<67);
  await touch("touchEnd");
  const dragged=await snapshot(page,1,day);
  await page.touchscreen.tap(1232,50);
  await wait(()=>pose[4]===64 && pose[0]<60);
  await page.keyboard.down("w");
  await wait(()=>pose[2]===1);
  await page.keyboard.up("w");
  const upgrade=await snapshot(page,1,day);
  assert.equal(upgrade.pose[15],3);
  assert(upgrade.pose[1]>0 && upgrade.pose[8]>0);
  await page.screenshot({path:join(evidence,"upgrade.png")});
  const tick=()=>page.clock.fastForward(31000);
  bundle.current=graph(2,night);
  await tick();
  const hot=await snapshot(page,2,night);
  assert.deepEqual(hot.pose,upgrade.pose);
  assert.equal(hot.batch,upgrade.batch);
  assert.notEqual(hot.gpu,upgrade.gpu);
  assert.equal(hot.uploads,upgrade.uploads+1);
  await page.screenshot({path:join(evidence,"night.png")});
  const rejected=[];
  for (const bad of [wrong,array]) {
    const warned=page.waitForEvent("console",{predicate:m=>m.text().includes("512x512 BTX1"),timeout:10000});
    bundle.current=graph(3,bad);
    await tick();
    await warned;
    const kept=await snapshot(page,2,night);
    assert.deepEqual(kept,hot);
    rejected.push(sha(bad));
  }
  await page.touchscreen.tap(640,360);
  await wait(()=>pose[2]===0 && pose[15]===0);
  const picked=await snapshot(page,2,night);
  assert.equal(picked.pose[3],upgrade.pose[3]);
  assert.notEqual(hot.gpu,picked.gpu);
  await page.screenshot({path:join(evidence,"picked.png")});
  await page.keyboard.press("r");
  await wait(()=>pose[0]<60 && pose[3]===1);
  const reset=await snapshot(page,2,night);
  bundle.current=null;
  await page.reload();
  const restored=await snapshot(page,2,night);
  assert.equal(restored.pose[4],64);
  await writeFile(join(evidence,"sprites.json"),JSON.stringify({probe,start,moved,dragged,upgrade,hot,rejected,picked,reset,restored},null,2));
  console.log("Sprites PASS: Wang, instanced draw, keyboard, touch, upgrade, signed BPK2 atlas, bad shapes rejected, reset, offline",upgrade.count,hot.pose.slice(0,10));
}
