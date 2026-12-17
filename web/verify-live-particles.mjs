// Same-page BEP1 feed, real asset worker, IndexedDB and WebGPU. Test hooks
// control time and force IDB abort/device loss at specific commit boundaries.
import assert from "node:assert/strict";
import {readFile,writeFile,lstat,mkdtemp} from "node:fs/promises";
import {createServer} from "node:http";
import {createRequire} from "node:module";
import {join,dirname,basename,resolve} from "node:path";
import {fileURLToPath} from "node:url";
import {observe} from "./particle-observer.mjs";

const {chromium}=createRequire(import.meta.url)("playwright-core");
const root=resolve(process.argv[2]??"");
assert.equal(dirname(root),fileURLToPath(new URL("../build/web",import.meta.url)));
assert.match(basename(root),/^live-fx-[a-f0-9]{32}$/);
assert((await lstat(root)).isDirectory());
const proof=await mkdtemp(join(root,"proof-"));
const feed=JSON.parse(await readFile(join(root,"demo3d/site/updates.json"),"utf8"));
assert.match(feed.url,/^http:\/\/127\.0\.0\.1:\d+\/feed\/$/);
assert(feed.bundle);
const {origin,port}=new URL(feed.url);
const types={mjs:"text/javascript",html:"text/html",wgsl:"text/plain",json:"application/json",wasm:"application/wasm",png:"image/png"};
let directory,source,site,lossVersion;
const files=[];
// Abort once after preparation but before installing v3. This exercises
// the real browser rollback (including freeing the staged emitter).
const abortOnce=`
  let injected=false;
  const put=IDBObjectStore.prototype.put;
  IDBObjectStore.prototype.put=function(value,key){
    const result=put.apply(this,arguments);
    if(!injected && key==="active" && value.index.startsWith("BE4:3:")){
      injected=true;
      this.transaction.abort();
    }
    return result;
  };`;
const server=createServer(async(req,res)=>{
  res.setHeader("Cache-Control","no-store");
  const [,mount,file]=req.url.split("/");
  if (req.method!=="GET" || req.headers.host!=="127.0.0.1:"+port) return res.writeHead(403).end();
  if (mount==="feed") {
    files.push(file);
    if (!source) return res.writeHead(503).end();
    if (/^(bundle\.txt|[a-f0-9]{64}\.(becat|bechunk))$/.test(file)) {
      try {return res.end(await readFile(join(directory,source,file)));} catch {}
    }
  }
  if (mount==="play" && /^[a-z_-]+\.[a-z]+$/.test(file)) {
    try {
      let body=await readFile(join(directory,site,file));
      if (file==="player.mjs") {
        const anchor="const project = await projectControls(audio,uniforms);";
        const text=body.toString();
        assert.equal(text.split(anchor).length,2);
        body=text.replace(anchor,anchor+`globalThis.observed={project,uniforms,adapter,device,context,format,
          active:()=>[activeVersion,sceneVersion,textureVersion,canvas.dataset.audioVersion,tint]};`);
      }
      if (file==="scene-worker.mjs" && !lossVersion) body=abortOnce+"\n"+body;
      return res.writeHead(200,{"Content-Type":types[file.split(".").pop()]??"application/octet-stream"}).end(body);
    } catch (error) {return res.writeHead(500).end(error.message);}
  }
  res.writeHead(404).end();
});

async function run(browser,game,stripped=false) {
  directory=join(root,game);
  source="v1";
  site=stripped?"stripped":"site";
  const label=game+"-"+site,sprites=game==="demo2d";
  const page=await browser.newPage({viewport:{width:960,height:540},deviceScaleFactor:1});
  page.setDefaultTimeout(15000);
  const samples=[],errors=[],warnings=[];
  page.on("pageerror",err=>errors.push(err.message));
  page.on("console",msg=>{if(msg.type()==="warning") warnings.push(msg.text());});
  await page.addInitScript(observe);
  await page.addInitScript(()=>{
    const interval=setInterval.bind(globalThis);
    globalThis.setInterval=(cb,delay,...args)=>{
      if (delay===30000) globalThis.poll=cb;
      else return interval(cb,delay,...args);
    };
  });
  const warned=part=>page.waitForEvent("console",{predicate:m=>m.text().includes(part)});
  const wait=v=>page.waitForFunction(v=>globalThis.scheduled &&
    document.querySelector("canvas").dataset.audioVersion===String(v),v,{polling:30});
  const chunks=()=>files.filter(name=>name.endsWith(".bechunk")).length;
  let active=stripped?0:1;
  async function frame(name,ticks=0,png=false) {
    const {png:image,...f}=await page.evaluate(async ({ticks,png})=>{
      const f=await globalThis.capture({ms:ticks*1000/60+0.001,png});
      const d=document.querySelector("canvas").dataset;
      return {...f,versions:[d.version,d.audioVersion,d.sceneVersion,d.textureVersion]};
    },{ticks,png});
    assert.deepEqual(f.versions,Array(4).fill(String(active)));
    assert.equal(f.draws.length,f.instances?2:1);
    if (f.instances) {
      assert.deepEqual(f.draws[1],{vertices:6,count:f.instances,particle:true});
      assert.equal(f.depth,sprites?"none":f.mode===1?"less-equal":"always");
    }
    if (image) await writeFile(join(proof,label+"-"+name+".png"),Buffer.from(image,"base64"));
    samples.push({name,chunks:chunks(),...f});
    return f;
  }
  async function poll(next,reason) {
    files.length=0;
    source=next;
    const message=reason && warned(reason);
    await page.evaluate(()=>globalThis.poll());
    if (reason) await message;
    else {
      active=Number(next.slice(1));
      await wait(active);
    }
    const previous=samples.at(-1);
    const f=await frame(next+(reason?"-rejected":""));
    assert.deepEqual(f.pose,previous.pose,"game session changed");
    if (reason) {
      assert.equal(f.hash,previous.hash);
      assert.equal(f.sha256,previous.sha256);
      assert.equal(f.mode,previous.mode);
    }
    return f;
  }
  try {
    files.length=0;
    const refused=stripped && warned("BPK4 requires particle support");
    await page.goto(origin+"/play/index.html");
    if (refused) await refused;
    await wait(active);
    const gpu=await page.evaluate(()=>{
      const {vendor,architecture,isFallbackAdapter}=observed.adapter.info;
      return {vendor,architecture,isFallbackAdapter};
    });
    assert.equal(gpu.isFallbackAdapter,false);
    assert(gpu.vendor && !/swiftshader|software|llvmpipe|warp/i.test(JSON.stringify(gpu)));
    const boot=await frame("boot");
    if (stripped) {
      assert.equal(chunks(),0);
      assert.equal(boot.mode,0);
      const disabled=await poll("v5");
      assert.equal(disabled.mode,0);
      assert(chunks()>0);
    } else {
      assert.equal(boot.tick,0);
      assert.equal(boot.mode,sprites?2:1);
      await page.keyboard.down("ArrowRight");
      const day=await frame("day",8,true);
      await page.keyboard.up("ArrowRight");
      assert.equal(day.hash,2065112692);
      assert(day.pose[4]>boot.pose[4]);
      const fast=await poll("v2");
      assert.equal(chunks(),0);
      assert.equal(day.sha256,fast.sha256);
      assert.equal(day.hash,fast.hash);
      const moved=await frame("fast",4);
      assert.equal(moved.hash,434063869);
      await poll("noncanonical","invalid BPK4 particle field");
      assert.equal(chunks(),0);
      if (sprites) await poll("world","BPK4 sprite particles require Canvas");
      await poll("v3","Keeping BE4 generation 2");
      const changed=await poll("v3");
      assert.equal(chunks(),0);
      assert.equal(changed.mode,2);
      assert.equal(changed.tick,0);
      assert.equal(changed.instances,0);
      assert.notEqual(changed.sha256,moved.sha256);
      const playing=await frame("custom",4,true);
      assert.equal(playing.hash,2130572604);
      assert.equal(playing.instances,7);
      const night=await poll("v4");
      assert(chunks()>0);
      assert.equal(night.hash,playing.hash);
      assert.notEqual(night.sha256,playing.sha256);
      const live=await frame("night",0,true);
      assert.equal(live.sha256,night.sha256);
      await poll("v2","stale BE4 version");
      source=null;
      await page.reload();
      await wait(4);
      const offline=await frame("offline");
      assert.equal(offline.mode,2);
      assert.equal(offline.tick,0);
      assert.equal((await frame("restored",4,true)).hash,2130572604);
      const disabled=await poll("v5");
      assert.equal(disabled.mode,0);
      assert.equal(chunks(),0);
      assert.equal((await frame("off",4)).draws.length,1);
      const legacy=await poll("v6");
      assert.equal(legacy.tick,0);
      assert.equal(legacy.mode,sprites?2:1);
      assert.equal((await frame("legacy",8,true)).hash,2065112692);
    }
    assert.deepEqual(errors,[]);
    console.log("PASS",label,gpu.vendor,samples.length,"readbacks");
    return {label,gpu,samples,warnings};
  } catch (error) {
    console.error(label,errors,warnings,samples.map(s=>[s.name,s.tick,s.hash,s.chunks]));
    throw error;
  } finally {await page.close();}
}

// Destroy the actual device just after the prepare ACK. Hold only delivery
// of the commit message until device.lost resolves (not the IDB transaction).
async function deviceLoss(browser,version) {
  directory=join(root,"demo3d");
  site="site";
  source="v1";
  lossVersion=version;
  const page=await browser.newPage({viewport:{width:960,height:540},deviceScaleFactor:1});
  page.setDefaultTimeout(15000);
  const errors=[];
  page.on("pageerror",e=>errors.push(e.message));
  await page.addInitScript(observe);
  await page.addInitScript(target=>{
    const interval=setInterval.bind(globalThis);
    globalThis.setInterval=(cb,delay,...args)=>{
      if (delay===30000) globalThis.poll=cb;
      else return interval(cb,delay,...args);
    };
    globalThis.Worker=class extends Worker {
      constructor(...args) {
        super(...args);
        this.addEventListener("message",event=>{
          if(event.data.kind!=="BE4" || event.data.version!==target || !globalThis.loseDevice) return;
          const port=event.ports[0],post=port.postMessage.bind(port);
          const trace=globalThis.trace={acks:[],reuse:!!event.data.values.reuse};
          port.postMessage=value=>{
            trace.acks.push(value);
            if (trace.acks.length===1) {
              const deliver=port.onmessage;
              const {device}=globalThis.observed;
              port.onmessage=async message=>{
                trace.loss=(await device.lost).reason;
                deliver(message);
              };
              post(value);
              device.destroy();
            } else post(value);
          };
        });
      }
    };
  },version);
  const wait=v=>page.waitForFunction(v=>globalThis.scheduled && observed.active()[3]===String(v),v,{polling:30});
  try {
    await page.goto(origin+"/play/index.html");
    await wait(1);
    await page.evaluate(()=>capture({ms:0}));
    const before=await page.evaluate(async()=>{
      await capture({ms:134});
      const {project,adapter}=observed;
      return {hash:project.particles.hash(),active:observed.active(),fallback:adapter.info.isFallbackAdapter};
    });
    assert.equal(before.fallback,false);
    assert.equal(before.hash,2065112692);
    const logged=page.waitForEvent("console",{predicate:m=>m.text().includes(
      "Keeping BE4 generation 1: BE4 generation "+version+" cached but not activated in this session")});
    source="v"+version;
    await page.evaluate(()=>{globalThis.loseDevice=true;globalThis.poll();});
    const warning=(await logged).text();
    const after=await page.evaluate(()=>{
      const fx=observed.project.particles;
      fx.prepare(null)(false); // Must not still have a pending candidate.
      return {hash:fx.hash(),active:observed.active(),state:document.querySelector("canvas").dataset.state,...trace};
    });
    assert.deepEqual(after.acks,[true,false]);
    assert.equal(after.loss,"destroyed");
    assert.equal(after.state,"failed");
    assert.equal(after.reuse,version===3);
    assert.equal(after.hash,before.hash);
    assert.deepEqual(after.active,before.active);
    // Reopening offline must re-verify and activate the durable generation.
    source=null;
    await page.reload();
    await wait(version);
    await page.evaluate(()=>capture({ms:0}));
    const restored=await page.evaluate(()=>capture({ms:67}));
    assert.equal(restored.hash,2130572604);
    assert.equal(restored.instances,7);
    assert.equal(restored.mode,2);
    assert.deepEqual(errors,[]);
    console.log("PASS device loss between prepare and commit",version,after.acks,warning);
    return {version,before,after,warning,restored};
  } finally {lossVersion=undefined;await page.close();}
}

const browser=await chromium.launch({channel:"msedge",headless:true,args:["--mute-audio"]});
try {
  await new Promise((ok,fail)=>server.once("error",fail).listen(+port,"127.0.0.1",ok));
  const runs=[await run(browser,"demo3d"),await run(browser,"demo2d"),await run(browser,"demo3d",true)];
  const loss=[await deviceLoss(browser,3),await deviceLoss(browser,4)];
  await writeFile(join(proof,"report.json"),JSON.stringify({browser:browser.version(),runs,loss},null,2));
  console.log("Live particle evidence:",proof);
} finally {
  server.closeAllConnections();
  server.close();
  await browser.close();
}
