// Real browser acceptance for the pre-cooked model profile. Uses the same
// isolated, ephemeral signed publisher as the other BE4 fault-injection tests.
import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {createHash} from "node:crypto";
import {readFile,writeFile} from "node:fs/promises";
import {join} from "node:path";
import {bakedGeometry, sceneLimit} from "./geometry.mjs";

const sha = data => createHash("sha256").update(data).digest("hex");
const wait = (page,id,version) => page.locator('canvas[data-behavior="'+id+'"][data-scene-version="'+version+'"]')
  .waitFor({timeout:10000});
const warning = (page,text) => page.waitForEvent("console",{predicate:m=>m.text().includes(text),timeout:10000});
const chunks = data => {
  const hashes = new Set();
  for (let start=0;start<data.length;start+=262144) hashes.add(sha(data.subarray(start,start+262144))+".bechunk");
  return hashes;
};

export async function rejectBrokenEmbeddedScenes({browser,url,dir}) {
  const original = await readFile(join(dir,"base.bemesh"));
  const html = await readFile(join(dir,"index.html"),"utf8");
  const invalid = Buffer.from(original);
  invalid.writeFloatLE(NaN,invalid.length-44);
  const cases = [
    [null,/base.bemesh: HTTP 404/],
    [original.subarray(0,-1),/base.bemesh digest mismatch/],
    [Buffer.alloc(sceneLimit+1),/base.bemesh: oversized response/],
    [invalid,/invalid BE2 value/,true],
  ];
  for (const [bytes,reason,patchDigest] of cases) {
    const page = await browser.newPage();
    const forbidden=[];
    page.on("request",r=>{
      if (/\.(?:wasm|txt|bechunk)$|\/bundle\.json$/.test(r.url())) forbidden.push(r.url());
    });
    await page.route("**/base.bemesh",route => route.fulfill({
      status:bytes?200:404,body:bytes ?? "",contentType:"application/octet-stream",
    }));
    // Even if the packaged marker matches, malformed vertex data must fail.
    if (patchDigest) await page.route(url,route=>route.fulfill({
      contentType:"text/html",body:html.replace(sha(original),sha(bytes)),
    }));
    await page.goto(url);
    await page.locator('canvas[data-state="failed"]').waitFor({timeout:10000});
    assert.match(await page.locator("output").innerText(),reason);
    assert.deepEqual(forbidden,[]);
    await page.close();
  }
  console.log("Embedded BE2 PASS: missing, truncated, oversized and NaN fail before fallback or updates");
}

async function snapshot(page,id,version,bytes) {
  await wait(page,id,version);
  const frame=await page.evaluate(()=>globalThis.captureFrame());
  const bound=await page.evaluate(async()=>{
    const digest=await crypto.subtle.digest("SHA-256",globalThis.boundBytes);
    const vbo=Array.from(new Uint8Array(digest),n=>n.toString(16).padStart(2,"0")).join("");
    return {triangles:globalThis.lastTriangles,vbo,badDraws:globalThis.badDraws};
  });
  const {vertices}=bakedGeometry(bytes);
  assert.deepEqual(bound,{triangles:vertices.length/33,vbo:sha(Buffer.from(vertices.buffer,vertices.byteOffset,vertices.byteLength)),badDraws:0});
  return {...frame,...bound};
}

export async function verifyModels({page,bundle,dir,evidence,geometryRequests}) {
  const load = path => readFile(join(dir,path));
  const main = await load("base.bemesh"), texture = await load("base.betex"), audio = await load("base.beaudio");
  const alt=join(evidence,"night");
  execFileSync(process.env.WANG_EXE || (process.platform==="win32"?"../wang/target/release/wang.exe":"../wang/target/release/wang"),
    ["run","tools/be.wang","--","web-fixture","graph","assets/models.graph.json","night",alt],{stdio:"inherit",windowsHide:true});
  const night=await readFile(join(alt,"base.bemesh"));
  assert.notEqual(night.length,main.length,"model fixture must change geometry");
  assert.deepEqual(await readFile(join(alt,"base.betex")),texture);
  assert.deepEqual(await readFile(join(alt,"base.beaudio")),audio);
  const a=bakedGeometry(main), b=bakedGeometry(night);
  assert.deepEqual([a.behavior.key,b.behavior.key,a.behavior.initial,b.behavior.initial],[27,27,10,30]);
  const standalone=await snapshot(page,10,0,main);
  await page.waitForTimeout(180);
  const motion=await snapshot(page,10,0,main);
  assert.notEqual(motion.yaw,standalone.yaw);
  assert.notEqual(motion.hash,standalone.hash);
  assert.deepEqual(geometryRequests,["base.bemesh"]);
  const rgb=Buffer.from([255,98,71]); // models.graph.json: sunset
  const publish=(version,name,alternate=night)=>{
    const asset=(id,kind,bytes)=>"A:"+id+":"+bundle.asset(kind,bytes);
    return bundle.root(version,["BPK2:10000:"+name,asset("rgb","BE1",rgb),asset("tex","BE3",texture),
      asset("audio","BE5",audio),asset("a","BE2",main),asset("b","BE2",alternate),
      "P:common:rgb,tex,audio","P:main:common,a","P:night:common,b"].join("\n"));
  };
  bundle.enabled=true;
  bundle.current=publish(1,"main");
  await page.clock.install();
  await page.reload();
  await wait(page,10,1);
  await page.waitForFunction(()=>globalThis.yaw>0.15);
  await page.locator("canvas").click();
  const before=await snapshot(page,20,1,main);
  assert.equal(before.tint,0x34d399);
  assert.equal(before.lift,Math.fround(0.35));
  assert(before.yaw>0);
  await page.screenshot({path:join(evidence,"webgpu-model-main.png")});
  const tick=()=>page.clock.fastForward(31000);
  const previous=chunks(main);
  bundle.requests.length=0;
  bundle.current=publish(2,"night");
  await tick();
  const hot=await snapshot(page,20,2,night);
  assert.equal(hot.tint,0xa855f7);
  assert.equal(hot.lift,Math.fround(0.7));
  assert.equal(hot.yaw,before.yaw);
  assert.notEqual(hot.hash,before.hash);
  assert.notEqual(hot.vbo,before.vbo);
  const downloads=bundle.requests.filter(n=>n.endsWith(".bechunk"));
  assert.deepEqual(downloads,[...chunks(night)].filter(n=>!previous.has(n)));
  await page.screenshot({path:join(evidence,"webgpu-model-night.png")});
  const rejected=[];
  async function reject(bytes,reason) {
    const problem=warning(page,reason);
    bundle.current=publish(3,"night",bytes);
    await tick();
    await problem;
    assert.deepEqual(await snapshot(page,20,2,night),hot);
    rejected.push(reason);
  }
  const badVertex=Buffer.from(main);
  badVertex.writeFloatLE(Infinity,badVertex.length-44);
  await reject(badVertex,"invalid BE2 value");
  const badFlag=Buffer.from(night);
  badFlag.writeFloatLE(133,night.length-4);
  await reject(badFlag,"invalid BE2 material code");
  const invalidTarget=Buffer.from(night);
  invalidTarget.writeFloatLE(65536,25*4);
  await reject(invalidTarget,"invalid BE2 behavior target");
  await page.evaluate(()=>{globalThis.rejectUpload=true;});
  await reject(main,"failed to allocate BE4");
  // Neither runtime swap nor rejection may issue another initial-scene GET.
  assert.deepEqual(geometryRequests,["base.bemesh","base.bemesh"]);
  bundle.current=null;
  await page.emulateMedia({reducedMotion:"reduce"});
  const offline=warning(page,"BE4 generation 2: Failed to fetch");
  await page.reload();
  await offline;
  const cold=await snapshot(page,30,2,night);
  assert.equal(cold.yaw,0);
  await page.screenshot({path:join(evidence,"webgpu-model-cold.png")});
  await writeFile(join(evidence,"webgpu-models.json"),JSON.stringify({
    main:sha(main),night:sha(night),geometryRequests,standalone,motion,before,hot,cold,downloads,rejected,
  },null,2));
  console.log("Embedded model PASS:",before.triangles,"->",hot.triangles,
    "triangles, phase",hot.yaw,"frame",before.hash,"->",hot.hash,"bad swaps rejected; offline VBO restored");
}
