// Reference gameplay project gate only. No simulation reference in the host.
// Use the ABI, real keyboard/touch and the GPU buffer submitted on each frame.
import assert from "node:assert/strict";
import {cp,mkdtemp,readFile,writeFile} from "node:fs/promises";
import {join} from "node:path";
import {pathToFileURL} from "node:url";
import {createHash} from "node:crypto";
import {execFileSync} from "node:child_process";
import {bakedGeometry} from "./geometry.mjs";
const digest=bytes=>createHash("sha256").update(bytes).digest("hex");

async function probe(dir, target=2.2) {
  const bytes=await readFile(join(dir,"gameplay.wasm"));
  const {createGame}=await import(pathToFileURL(join(dir,"game.mjs")));
  const session=await createGame(bytes);
  const frame=(n,key)=>{
    const out=new Float32Array(68);
    session.frame(n,key,out);
    assert(out.every(Number.isFinite));
    return Array.from(out.slice(0,12));
  };
  try {
    const initial=frame(0,0);
    assert.equal(initial[1],0);
    assert.equal(initial[3],3);
    assert.equal(initial[4],0);
    assert.equal(initial[8],Math.fround(target));
    assert.throws(()=>frame(9,0),/Wang game frame failed/);
    assert.throws(()=>frame(1,256),/Wang game frame failed/);
    frame(8,2);frame(8,2);
    const moved=frame(8,2);
    assert.equal(moved[4],Math.fround(1.92));
    assert.deepEqual(frame(0,128),moved);
    const picked=frame(1,64);
    assert.equal(picked[4],moved[4]);
    assert.equal(picked[1],target<0 ? 0 : 1);
    assert.equal(picked[11],target<0 ? 0 : 100);
    assert.deepEqual(frame(1,128),initial);
    return {wasm:digest(bytes),initial,moved,picked};
  } finally {session.close();}
}

async function authorChange(project,evidence) {
  const temp=await mkdtemp(join(evidence,"author-"));
  const alt=join(temp,"夜景 project");
  for (const file of ["assets","src","blackengine.project.json","game.settings.json","player.settings.json","wang.toml"])
    await cp(join(project,file),join(alt,file),{recursive:true});
  const file=join(alt,"src/Demo3d.wang");
  const source=await readFile(file,"utf8");
  const changed=source.replace("x: 2.2, y: 0.55","x: -1.4, y: 0.55");
  assert.notEqual(changed,source);
  await writeFile(file,changed);
  const out=join(temp,"night");
  execFileSync(process.env.WANG_EXE || (process.platform==="win32"?"../wang/target/release/wang.exe":"../wang/target/release/wang"),
    ["run","tools/be.wang","--","web-fixture","night",alt,out],{windowsHide:true,stdio:"inherit"});
  return {out,modified:await probe(out,-1.4),night:await readFile(join(out,"base.bemesh"))};
}

async function snapshot(page,version,mesh) {
  const selector=["version","scene-version","texture-version","audio-version"].map(k=>'[data-'+k+'="'+version+'"]').join("");
  await page.locator("canvas"+selector).waitFor({timeout:10000});
  const frame=await page.evaluate(()=>globalThis.captureFrame());
  const info=await page.evaluate(async()=>{
    const hash=await crypto.subtle.digest("SHA-256",globalThis.boundBytes);
    return {vbo:Array.from(new Uint8Array(hash),n=>n.toString(16).padStart(2,"0")).join(""),
      pose:Array.from(globalThis.pose.slice(0,12)),writes:globalThis.vertexWrites,
      triangles:globalThis.lastTriangles,bad:globalThis.badDraws};
  });
  const {vertices}=bakedGeometry(mesh);
  assert.equal(info.vbo,digest(Buffer.from(vertices.buffer,vertices.byteOffset,vertices.byteLength)));
  assert.equal(info.triangles,vertices.length/33);
  assert.equal(info.bad,0);
  return {...info,hash:frame.hash,gold:frame.gold};
}

export async function verifyGame({page,browser,url,dir,bundle,evidence,project,enable}) {
  const load=name=>readFile(join(dir,name));
  const main=await load("base.bemesh");
  const abi=await probe(dir);
  const {out,modified,night}=await authorChange(project,evidence);
  execFileSync(process.execPath,["web/verify-display.mjs",dir,out,evidence],{windowsHide:true,stdio:"inherit"});
  assert.notEqual(modified.wasm,abi.wasm);
  assert.notEqual(digest(main),digest(night));
  const start=await snapshot(page,0,main);
  assert.equal(start.writes,1);
  assert.equal(start.pose[1],0);
  assert.equal(start.pose[8],Math.fround(2.2));
  const corrupted=await browser.newPage();
  await corrupted.route("**/gameplay.wasm",route=>route.fulfill({body:"truncated"}));
  await corrupted.goto(url);
  await corrupted.locator('canvas[data-state="failed"]').waitFor({timeout:10000});
  assert.match(await corrupted.locator("output").innerText(),/gameplay.wasm digest mismatch/);
  await corrupted.close();

  const mobile=await browser.newPage({hasTouch:true,viewport:{width:896,height:504}});
  await mobile.addInitScript(()=>{
    const write=GPUQueue.prototype.writeBuffer;
    GPUQueue.prototype.writeBuffer=function(buffer,offset,data,...rest) {
      if (buffer.usage & GPUBufferUsage.UNIFORM) globalThis.x=data[32];
      return write.call(this,buffer,offset,data,...rest);
    };
  });
  await mobile.goto(url);
  await mobile.locator('[data-key="KeyD"]').tap({timeout:10000});
  await mobile.waitForFunction(()=>globalThis.x>0);
  await mobile.screenshot({path:join(evidence,"game-touch.png")});
  await mobile.locator('[data-key="KeyR"]').tap();
  await mobile.waitForFunction(()=>globalThis.x===0);
  await mobile.close();

  const texture=await load("base.betex"), audio=await load("base.beaudio");
  const release=(version,scene)=>bundle.catalog(version,[Buffer.from([255,98,71]),scene,texture,audio]);
  bundle.current=release(1,main);
  enable();
  await page.clock.install();
  await page.reload();
  const initial=await snapshot(page,1,main);
  await page.keyboard.down("ArrowRight");
  await page.waitForFunction(()=>globalThis.pose[4]>=1.84);
  await page.keyboard.up("ArrowRight");
  const moved=await snapshot(page,1,main);
  assert(moved.pose[4]>=1.84);
  await page.keyboard.press("Space");
  await page.waitForFunction(()=>globalThis.pose[1]===1);
  const picked=await snapshot(page,1,main);
  assert.equal(picked.pose[11],100);
  assert.equal(picked.pose[4],moved.pose[4]);
  assert.equal(picked.writes,initial.writes);
  assert.equal(await page.locator("#game span").textContent(),"1 / 3");
  assert.notEqual(picked.hash,moved.hash);
  assert(initial.gold>2000 && picked.gold<initial.gold/3,"GPU did not hide the collected target");
  await page.screenshot({path:join(evidence,"game-pickup.png")});
  const tick=()=>page.clock.fastForward(31000);
  bundle.current=release(2,night);
  await tick();
  const hot=await snapshot(page,2,night);
  assert.equal(hot.pose[1],1);
  assert.equal(hot.pose[11],100);
  assert.equal(hot.pose[4],picked.pose[4]);
  assert.equal(hot.pose[8],picked.pose[8],"asset feed changed the game's code");
  assert.notEqual(hot.hash,picked.hash);
  assert.equal(hot.writes,picked.writes+1);
  await page.screenshot({path:join(evidence,"game-night.png")});
  const rejected=[];
  for (const [code,mixed] of [[17*1024+256,false],[1024+1,false],[3*1024+256,true]]) {
    const bad=Buffer.from(main);
    for (let i=0;i<(mixed?1:3);++i) bad.writeFloatLE(code,(31+i*11)*4);
    const reason=mixed?"inconsistent BE2 triangle":"invalid BE2 material";
    const warn=page.waitForEvent("console",{predicate:m=>m.text().includes(reason),timeout:10000});
    bundle.current=release(3,bad);
    await tick();
    await warn;
    const retained=await snapshot(page,2,night);
    assert.equal(retained.pose[1],1);
    assert.equal(retained.pose[11],100);
    assert.equal(retained.writes,hot.writes);
    rejected.push(code);
  }
  await page.keyboard.press("q");
  await page.waitForFunction(()=>globalThis.pose[0]<0);
  await page.keyboard.press("r");
  await page.waitForFunction(()=>globalThis.pose[4]===0 && globalThis.pose[1]===0);
  const reset=await snapshot(page,2,night);
  assert.equal(reset.pose[11],0);
  assert.equal(reset.pose[0],0);
  assert.equal(reset.writes,hot.writes);
  bundle.current=null;
  await page.reload();
  const restored=await snapshot(page,2,night);
  assert.equal(restored.pose[1],0);
  assert.equal(restored.pose[8],Math.fround(2.2));
  await writeFile(join(evidence,"game.json"),JSON.stringify({abi,modified,start,initial,moved,picked,hot,rejected,reset,restored},null,2));
  console.log("Project game PASS: Wang ABI, changed source, keyboard, touch, movement, pickup, persistent hot swap, invalid actor rejection, reset and cache");
}
