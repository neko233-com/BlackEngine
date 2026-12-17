// Hardware Edge probe. Only the rAF clock and 30 s poll trigger are controlled;
// actual game inputs, Wang module, worker, IDB and GPU calls run unchanged.
import assert from "node:assert/strict";
import {createRequire} from "node:module";
import {createServer} from "node:http";
import {join} from "node:path";
import {readFile,writeFile} from "node:fs/promises";
import {observe} from "./verify-clock.mjs";
import {installAudioProbe} from "./verify-audio.mjs";

const out=process.argv[2];
if (!out) throw Error("Pass the folder prepared with web/tuning-feeds.ps1");
const {chromium}=createRequire(import.meta.url)("playwright-core");
const spki=(await readFile(join(out,"public.der"))).toString("base64");
const types={png:"image/png",mjs:"text/javascript",html:"text/html",wasm:"application/wasm",json:"application/json",wgsl:"text/plain"};
let app,base,feed,blocked,pin;
const files=[];
const server=createServer(async(req,res)=>{
  res.setHeader("Cache-Control","no-store");
  const [,mount,file]=req.url.split("/");
  if (mount==="feed") {
    files.push(file);
    if (!feed) return res.destroy();
    if (/^[a-z0-9]+\.[a-z]+$/.test(file) && !(blocked && file.endsWith(".bechunk"))) {
      const foreign=app==="garden"?"islands":"garden";
      const path=feed==="wrong-id" ? join(out,foreign,"v3",file) : join(out,app,feed,file);
      try { return res.end(await readFile(path)); } catch { /* missing */ }
    }
    return res.writeHead(404).end();
  }
  const name=file||"index.html";
  if (mount==="play" && /^[a-z_-]+\.[a-z]+$/.test(name)) {
    if (name==="updates.json") return res.end(JSON.stringify({url:base+"feed/",spki,bundle:true,assetGroup:pin}));
    try {
      const data=await readFile(join("dist/projects/com.neko233.samples."+app,"web",name));
      return res.writeHead(200,{"Content-Type":types[name.split(".").pop()]??"application/octet-stream"}).end(data);
    } catch { /* missing */ }
  }
  res.writeHead(404).end();
});

async function verify(browser) {
  const sprites=app==="garden",label=app+(pin?"-pinned":"");
  const page=await browser.newPage({viewport:{width:1280,height:720}});
  const errors=[],proof=[];
  page.on("pageerror",error=>errors.push(error.message));
  page.on("console",msg=>{if (msg.type()==="warning") console.log(msg.text());});
  await page.addInitScript(installAudioProbe);
  await page.addInitScript(observe);
  page.setDefaultTimeout(15000);
  const state=()=>page.evaluate(async()=>{
    const {version,sceneVersion,textureVersion,audioVersion}=document.querySelector("canvas").dataset;
    return {...globalThis.probe,versions:[version,sceneVersion,textureVersion,audioVersion],tex:await globalThis.tex};
  });
  const tick=n=>page.evaluate(n=>globalThis.advance(n),n);
  const chunks=()=>files.filter(f=>f.endsWith(".bechunk")).length;
  async function wait(v) {
    await page.waitForFunction(v=>{
      const d=document.querySelector("canvas")?.dataset;
      return d?.state==="playing" && [d.version,d.sceneVersion,d.textureVersion,d.audioVersion].every(n=>n===String(v));
    },v,{polling:30});
    return state();
  }
  async function speed(title,expected) {
    const before=await state();
    await page.keyboard.down("ArrowLeft");
    await tick(1);
    await page.keyboard.up("ArrowLeft");
    const after=await state();
    const delta=sprites ? after.pose[0]-before.pose[0] : before.pose[4]-after.pose[4];
    proof.push({title,before,after,delta,chunks:chunks()});
    console.log(label,title,"versions",after.versions,"delta",delta,"chunks",chunks(),"draw",after.vertices);
    assert(Math.abs(delta-(sprites?1:0.08)*expected)<0.00001,"Wang simulation rate: "+title);
  }
  async function update(next,err) {
    const prior=await state();
    feed=next;files.length=0;
    const warned=err && page.waitForEvent("console",{predicate:m=>m.text().includes(err)});
    await page.evaluate(()=>globalThis.poll());
    if (err) await warned;
    const after=err ? await state() : await wait(Number(next.slice(1)));
    assert.deepEqual(after.pose,prior.pose,"live session must survive "+next);
    if (err) assert.deepEqual(after,prior,"reject entire generation");
    return after;
  }
  feed="v1";files.length=0;
  await page.goto(base+"play/");
  const gpu=await page.evaluate(async()=>{
    const {vendor,architecture,isFallbackAdapter}= (await navigator.gpu.requestAdapter()).info;
    return {vendor,architecture,isFallbackAdapter};
  });
  assert.equal(gpu.isFallbackAdapter,false);
  const day=await wait(1);
  assert.equal(day.vertices,sprites?6:21678*3);
  if (!pin) {
    await page.keyboard.down("ArrowRight");
    for (let i=0;i<(sprites?1:3);i++) await tick(8);
    await page.keyboard.up("ArrowRight");
    if (!sprites) {
      await page.keyboard.press("Space");
      await tick(1);
      const {pose}=await state();
      assert.equal(pose[1],1);
      assert.equal(pose[11],100);
    }
    await speed("day",1);
    await page.screenshot({path:join(out,label+"-day.png")});
    await update("wrong-id","invalid BE4 signature");
    assert.deepEqual(files,["bundle.txt"]);
    await speed("wrong ID",1);
    await update("bad","invalid BPK3 header");
    assert.equal(files.length,2);assert.equal(chunks(),0);
    await speed("bad v99",1);
    const same=await update("v2");
    assert.equal(chunks(),0);
    assert.equal(same.tex,day.tex);assert.equal(same.uploads,day.uploads);assert.equal(same.meshes,day.meshes);
    await speed("speed only",3);
    blocked=true;
    await update("v3","HTTP 404");
    assert(chunks()>0);
    await speed("partial",3);
    blocked=false;
  }
  const night=await update("v3");
  if (pin) {
    assert.equal(chunks(),0);
    assert.equal(night.tex,day.tex);assert.equal(night.uploads,day.uploads);assert.equal(night.vertices,day.vertices);
    await speed("explicit main",4);
  } else {
    assert(chunks()>0);
    if (sprites) assert.notEqual(night.tex,day.tex);
    else assert.equal(night.vertices,24750*3);
    await speed("night",4);
    await page.screenshot({path:join(out,label+"-night.png")});
    await update("v1","stale BE4 version");
    assert.equal(files.length,1);
    await speed("stale",4);
    feed=null;files.length=0;
    const failed=page.waitForEvent("console",{predicate:m=>m.text().includes("Failed to fetch")});
    await page.reload();
    const cold=await wait(3);
    await failed;
    assert.equal(cold.boot,"3");
    assert.equal(cold.pose[1],0);
    assert.equal(cold.tex,night.tex);assert.equal(cold.vertices,night.vertices);
    await speed("offline",4);
    await update("v4");await speed("BPK2 reset",1);
    await update("v5");assert.equal(chunks(),0);await speed("BPK3 graph",2);
    await update("v6");await speed("BPK1 reset",1);
  }
  assert.deepEqual(errors,[]);
  await writeFile(join(out,label+".json"),JSON.stringify({gpu,browser:browser.version(),proof},null,2));
  await page.close();
}

await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
base="http://127.0.0.1:"+server.address().port+"/";
let browser;
try {
  browser=await chromium.launch({channel:"msedge",headless:true});
  console.log("Edge",browser.version());
  for (app of ["garden","islands"]) for (pin of ["","main"]) await verify(browser);
  console.log("PASS: signed BPK3, session, rate, palette, explicit selector, rejection, offline and legacy resets");
} finally {
  await browser?.close();
  server.close();
}
