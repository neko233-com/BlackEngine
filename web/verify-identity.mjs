// Same browser context, origin, deployment path, update URL and signing key.
// Swap only which build the server mounts. The page URL stays constant.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {createRequire} from "node:module";
import {createServer} from "node:http";
import {execFileSync} from "node:child_process";
import {join} from "node:path";
import {mkdtemp,readFile,writeFile} from "node:fs/promises";

const out=process.argv[2];
if (!out) throw Error("Pass the evidence directory prepared by verify-identity.ps1");
const {chromium}=createRequire(import.meta.url)("playwright-core");
const id=name=>"com.neko233.samples."+name;
const root=name=>join("dist/projects",id(name),"web");
const mounts={first:join(out,"first"),garden:root("garden"),islands:root("islands")};
const sha=bytes=>createHash("sha256").update(bytes).digest("hex");
const releases=await mkdtemp(join(out,"signed-"));
execFileSync(process.env.WANG_EXE || (process.platform==="win32"?"../wang/target/release/wang.exe":"../wang/target/release/wang"),
    ["run","tools/be.wang","--","web-fixture","identity",releases],{windowsHide:true,stdio:"inherit"});
const spki=(await readFile(join(releases,"public.der"))).toString("base64");
const requests=[];
let feed;
const types={png:"image/png",mjs:"text/javascript",html:"text/html",wasm:"application/wasm",json:"application/json",wgsl:"text/plain"};
let app,base;
const server=createServer(async(req,res)=>{
  res.setHeader("Cache-Control","no-store");
  if (req.url==="/favicon.ico") return res.writeHead(204).end();
  const [,mount,file]=req.url.split("/");
  if (mount==="feed") {
    requests.push(file);
    if (feed && /^[a-z0-9]+\.[a-z]+$/.test(file)) {
      try { return res.end(await readFile(join(releases,feed,file))); }
      catch { return res.writeHead(404).end(); }
    }
    return res.writeHead(204).end();
  }
  const name=file||"index.html";
  const folder=mount==="play" ? mounts[app] : mounts[mount];
  if (folder && /^[a-z_-]+\.[a-z]+$/.test(name)) {
    // Test-only feed configuration: do not modify the real build.
    if (name==="updates.json") return res.end(JSON.stringify({url:base+"feed/",spki,bundle:true}));
    try {
      const data=await readFile(join(folder,name));
      return res.writeHead(200,{"Content-Type":types[name.split(".").pop()]??"application/octet-stream"}).end(data);
    } catch { /* missing build file */ }
  }
  res.writeHead(404).end();
});
const nightFile=join(releases,"night.betex");
const night=await readFile(nightFile);
const assets=async name=>Promise.all(["base.bemesh","base.betex","base.beaudio"].map(f=>readFile(join(mounts[name],f))));
const [garden,islands]=await Promise.all([assets("garden"),assets("islands")]);
assert.deepEqual(await assets("first"),garden);
assert.notEqual(sha(night),sha(garden[1]));
const manifests=["manifest.txt","scene.txt","texture.txt","bundle.txt","audio.txt"];
const readHead=(name,file)=>readFile(join(releases,name,file),"ascii");
const hashes=name=>Promise.all(manifests.map(async file=>(await readHead(name,file)).split(":")[2]));

// Simulate an upgrade from the pre-BEP1 app. The old independent record is
// valid unscoped data; the old bundle index is an authenticated high-water mark.
async function oldStore(page,seed) {
  const url=base+"feed/";
  const scope=sha(JSON.stringify(["app",id("garden"),url,spki]));
  const manifest=await readHead("legacy","manifest.txt");
  const index=await readHead("legacy","bundle.txt");
  const rgb=await readFile(join(releases,"legacy",manifest.split(":")[2]+".rgb"));
  const records=await page.evaluate(async ({player,bundle,key,manifest,index,rgb,seed})=>{
    const get=req=>new Promise((resolve,reject)=>{req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error);});
    async function entry(name,table,k,value) {
      const open=indexedDB.open(name,1);
      open.onupgradeneeded=()=>{
        open.result.createObjectStore(table);
        if (table==="state") open.result.createObjectStore("chunks");
      };
      const db=await get(open);
      const store=db.transaction(table,seed?"readwrite":"readonly").objectStore(table);
      if (seed) store.put(value,k);
      const record=await get(store.get(k));
      db.close();
      return record;
    }
    const item=await entry(player,"assets",key,{manifest,bytes:new Uint8Array(rgb)});
    return [item.manifest,[...item.bytes],await entry(bundle,"state","index",index)];
  },{player:"blackengine-player-v1:"+id("garden"),bundle:"blackengine-bundle-"+scope,key:url+"#"+spki,manifest,index,rgb:[...rgb],seed});
  assert.deepEqual(records,[manifest,[...rgb],index]);
}

// Hash persisted content (including all chunks), not just a DOM version label.
async function persisted(page) {
  return page.evaluate(async()=>{
    async function digest(bytes) {
      return Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",bytes)),v=>v.toString(16).padStart(2,"0")).join("");
    }
    const get=req=>new Promise((resolve,reject)=>{req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error);});
    const result={};
    for (const {name} of await indexedDB.databases()) {
      if (!name.includes("-BEP1")) continue;
      const db=await get(indexedDB.open(name));
      const tx=db.transaction([...db.objectStoreNames]);
      if (db.objectStoreNames.contains("assets")) {
        const values=await get(tx.objectStore("assets").getAll());
        result[name]=await Promise.all(values.map(async item=>[item.manifest.split(":").slice(0,2).join(":"),await digest(item.bytes)]));
      } else {
        const state=tx.objectStore("state");
        const [index,bucket,active,chunks]=await Promise.all([
          get(state.get("index")),get(state.get("bucket")),get(state.get("active")),get(tx.objectStore("chunks").getAll()),
        ]);
        if (index!==active.index) throw Error("mismatched signed index");
        result[name]={version:Number(index.split(":")[1]),bucket,index:await digest(new TextEncoder().encode(index)),
          assets:await Promise.all(active.assets.map(digest)),chunks:await Promise.all(chunks.map(digest))};
      }
      db.close();
    }
    return result;
  });
}

const browser=await chromium.launch({channel:"msedge",headless:true});
await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
base="http://127.0.0.1:"+server.address().port+"/";
const ctx=await browser.newContext({viewport:{width:1280,height:720}});
const errors=[];
ctx.on("page",page=>{
  page.on("pageerror",e=>errors.push(e.message));
  page.on("console",m=>{if (m.type()==="error") errors.push(m.text());});
});
await ctx.addInitScript(()=>{
  if (location.protocol==="about:") return;
  const draw=GPURenderPassEncoder.prototype.draw;
  const write=GPUQueue.prototype.writeTexture;
  globalThis.draws=0;
  globalThis.workers=[];
  globalThis.Worker=class {
    constructor(url) { workers.push(String(url)); throw Error("Unexpected Web Worker"); }
  };
  GPURenderPassEncoder.prototype.draw=function(vertices,instances,...args){
    globalThis.lastDraw=[vertices,instances??1];
    draws++;
    return draw.call(this,vertices,instances,...args);
  };
  GPUQueue.prototype.writeTexture=function(target,bytes,...args){
    globalThis.uploaded=bytes;
    return write.call(this,target,bytes,...args);
  };
});
const log=[];
async function check(page,mount,name,n,label) {
  const game=name==="first"?"garden":name;
  app=name;
  await page.goto(base+mount+"/");
  const canvas=page.locator('canvas[data-state="playing"]');
  await canvas.waitFor({timeout:15000});
  assert.equal(await page.title(),name==="first"?'花园 & "🌱" </title><b id="test">假标题</b>':name);
  assert.equal(await page.locator("#test").count(),0,"unsafe HTML interpolation");
  const dataset=await canvas.evaluate(el=>({...el.dataset}));
  assert.equal(dataset.applicationId,id(game));
  assert.equal(dataset.updateProtocol,"BEP1");
  assert.equal(dataset.appVersion,name==="garden"?"1.0.1":"1.0.0");
  assert.equal(dataset.appBuild,name==="garden"?"2":"1");
  await page.waitForFunction(n=>{
    const d=document.querySelector("canvas").dataset;
    return [d.version,d.sceneVersion,d.textureVersion,d.audioVersion].every(v=>v===String(n));
  },n,{timeout:15000});
  // Also run the shipping independent updater on the same event loop
  // without applying these standalone assets to the multi-layer 3D renderer.
  await page.evaluate(async ({url,spki})=>{
    const {watchUpdates,updateConfig}=await import("./updates.mjs");
    const config=updateConfig(document.querySelector("canvas").dataset,{url,spki,bundle:false});
    globalThis.streams={};
    const prepare=kind=>version=>accepted=>{if (accepted) streams[kind]=version;};
    await watchUpdates(config,v=>streams.BE1=v,prepare("BE2"),prepare("BE3"),prepare("BE5"));
  },{url:base+"feed/",spki});
  await page.waitForFunction(n=>Object.keys(streams).length===4 && Object.values(streams).every(v=>v===n),n,{timeout:15000});
  const snapshot=await page.evaluate(async()=>{
    const {info}=await navigator.gpu.requestAdapter();
    const hash=await crypto.subtle.digest("SHA-256",uploaded);
    return {vendor:info.vendor,architecture:info.architecture,fallback:info.isFallbackAdapter,
      draws,lastDraw,workers,streams,texture:Array.from(new Uint8Array(hash),b=>b.toString(16).padStart(2,"0")).join("")};
  });
  assert.equal(snapshot.fallback,false);
  assert.deepEqual(snapshot.workers,[]);
  assert(snapshot.draws>0);
  if (game==="garden") assert(snapshot.lastDraw[0]===6 && snapshot.lastDraw[1]>50);
  else assert.deepEqual(snapshot.lastDraw,[21678*3,1]);
  const expected=game==="islands"?islands[1]:n===18?night:garden[1];
  assert.equal(snapshot.texture,sha(expected.subarray(12)));
  const png=await page.screenshot({path:join(out,label+".png")});
  assert(png.length>6000);
  log.push({label,n,applicationId:dataset.applicationId,version:dataset.appVersion,build:dataset.appBuild,...snapshot});
  console.log(label,dataset.applicationId,dataset.appVersion,dataset.appBuild,"feed",n,snapshot.vendor,snapshot.lastDraw);
  return persisted(page);
}

try {
  const page=await ctx.newPage();
  await page.goto(base+"garden/app-icon.png");
  await oldStore(page,true);
  await page.clock.install();
  feed="garden";
  const first=await check(page,"play","first",17,"garden-first");
  assert.equal(Object.keys(first).length,2);
  feed="islands";
  const both=await check(page,"play","islands",4,"islands");
  assert.equal(Object.keys(both).length,4);
  const other=Object.keys(both).filter(k=>!(k in first));
  assert.equal(other.length,2);
  for (const key of Object.keys(first)) assert.deepEqual(both[key],first[key]);
  feed=null;
  assert.deepEqual(await check(page,"play","garden",17,"garden-upgrade-offline"),both);
  feed="rollback";
  const rollback=page.waitForEvent("console",{predicate:m=>m.text().includes("stale BE4 version"),timeout:15000});
  const retained=await check(page,"play","garden",17,"garden-rollback");
  await rollback;
  assert.deepEqual(retained,both);
  const rejected=[];
  // First replay the exact active hashes as a higher version. Then use the
  // *next* release's hashes and version, so only the signed domain differs.
  for (const [candidate,reference] of [["foreign","garden"],["legacy","garden"],["wrongNext","next"],["unscopedNext","next"]]) {
    assert.deepEqual(await hashes(candidate),await hashes(reference));
    const rejectedAll=Promise.all(manifests.map((file,i)=>page.waitForEvent("console",{
      predicate:m=>m.text().includes("invalid BE"+(i+1)+" signature"),timeout:10000,
    })));
    requests.length=0;
    feed=candidate;
    await page.clock.fastForward(31000);
    await rejectedAll;
    assert.deepEqual([...requests].sort(),[...manifests].sort(),"downloaded content before verifying the app-bound head");
    assert.deepEqual(await persisted(page),both);
    assert.equal(await page.locator("canvas").getAttribute("data-texture-version"),"17");
    assert.deepEqual(await page.evaluate(()=>streams),{BE1:17,BE2:17,BE3:17,BE5:17});
    rejected.push({candidate,reference,requests:[...requests],hashes:await hashes(candidate)});
    console.log("BEP1 rejected all five:",candidate,"payloads equal",reference);
  }
  feed="next";
  await page.clock.fastForward(31000);
  await page.waitForFunction(()=>document.querySelector("canvas").dataset.textureVersion==="18" &&
    Object.values(streams).every(v=>v===18),undefined,{timeout:15000});
  await page.screenshot({path:join(out,"garden-live-followup.png")});
  const next=await check(page,"play","garden",18,"garden-update");
  assert.equal(Object.keys(next).length,4);
  for (const key of other) assert.deepEqual(next[key],both[key]);
  const key=Object.keys(first).find(k=>k.startsWith("blackengine-bundle-"));
  assert.equal(next[key].version,18);
  assert.equal(next[key].bucket,first[key].bucket);
  feed=null;
  assert.deepEqual(await check(page,"garden","garden",18,"garden-relocated"),next);
  const second=await ctx.newPage();
  assert.deepEqual(await check(second,"islands","islands",4,"islands-retained"),next);
  await page.bringToFront();
  await page.keyboard.down("ArrowRight");
  await page.waitForTimeout(200);
  await page.keyboard.up("ArrowRight");
  assert.equal(await page.locator("canvas").getAttribute("data-texture-version"),"18");
  assert.equal(await second.locator("canvas").getAttribute("data-texture-version"),"4");
  await oldStore(page,false);
  assert.deepEqual(errors,[]);
  await writeFile(join(out,"identity.json"),JSON.stringify({edge:browser.version(),log,first,both,next,rejected},null,2));
  console.log("PASS: two IDs, one origin/path/key/feed, BEP1 BE1–5, unscoped v100 stores untouched, app upgrade, rollback rejection, concurrent relocated offline tabs");
} finally {
  await browser.close();
  server.close();
}
