// WebGPU differential replay of fresh gameplay projects. Test-only hooks
// observe the packaged player in one isolated, local browser at a time.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {createServer} from "node:http";
import {lstat,mkdir,readFile,writeFile} from "node:fs/promises";
import {createRequire} from "node:module";
import {basename,dirname,join,resolve} from "node:path";
import {fileURLToPath} from "node:url";
import {observe} from "./particle-observer.mjs";
const {chromium}=createRequire(import.meta.url)("playwright-core");
const root=resolve(process.argv[2]??"");
assert.equal(dirname(root),fileURLToPath(new URL("../build/web",import.meta.url)));
assert.match(basename(root),/^particles(?:-[a-f0-9]{32})?$/);
for (const dir of [dirname(dirname(root)),dirname(root)]) assert((await lstat(dir)).isDirectory(),"Linked build directory");
assert((await lstat(root)).isDirectory(),"Use a local build from web/test-particles.ps1");
const hashes=(await readFile(join(root,"reference/hashes.txt"),"ascii")).trim().split(/\s+/).map(Number);
assert.equal(hashes.length,2201);
const proof=join(root,"proof");
await mkdir(proof,{recursive:true});
assert((await lstat(proof)).isDirectory(),"Linked proof directory");
async function saveProof(name,data) {
  const path=join(proof,name);
  const prior=await lstat(path).catch(error=>{if (error.code!=="ENOENT") throw error;});
  if (prior) assert(prior.isFile() && prior.nlink===1,"Linked proof file");
  await writeFile(path,data,{flag:prior?"w":"wx"});
}
console.log("WebGPU particle captures:",proof);
const sha=data=>createHash("sha256").update(data).digest("hex");
const types={mjs:"text/javascript",html:"text/html",wgsl:"text/plain",json:"application/json",wasm:"application/wasm",png:"image/png"};
const size={width:960,height:540};

async function serve(dir) {
  assert((await lstat(dir)).isDirectory());
  assert.equal(JSON.parse(await readFile(join(dir,"updates.json"),"utf8")),null);
  const server=createServer(async(req,res)=>{
    const name=req.url==="/"?"index.html":req.url.slice(1);
    if (req.method!=="GET" || !/^[a-z_-]+\.[a-z]+$/.test(name)) return res.writeHead(404).end();
    try {
      const file=join(dir,name);
      if (!(await lstat(file)).isFile()) return res.writeHead(404).end();
      let body=await readFile(file);
      if (name==="player.mjs") {
        // Observe the actual instance, never run a second JS simulation.
        const point="const project = await projectControls(audio,uniforms);";
        const source=body.toString();
        assert.equal(source.split(point).length,2);
        body=source.replace(point,point+"\n  globalThis.observed={project,uniforms,adapter,device,context,format};");
      }
      res.writeHead(200,{"Content-Type":types[name.split(".").pop()]??"application/octet-stream","Cache-Control":"no-store"}).end(body);
    } catch (err) { res.writeHead(500).end(String(err)); }
  });
  await new Promise((ok,fail)=>server.once("error",fail).listen(0,"127.0.0.1",ok));
  return {server,url:"http://127.0.0.1:"+server.address().port+"/"};
}


function difference(a,b) {
  assert.equal(a.length,b.length);
  let count=0,left=size.width,right=-1,top=size.height,bottom=-1;
  for (let i=0;i<a.length;i+=4) {
    if (a[i]===b[i] && a[i+1]===b[i+1] && a[i+2]===b[i+2]) continue;
    const x=(i/4)%size.width,y=Math.floor(i/(4*size.width));
    count++;left=Math.min(left,x);right=Math.max(right,x);top=Math.min(top,y);bottom=Math.max(bottom,y);
  }
  return {count,bounds:count?[left,top,right,bottom]:null};
}

async function verify(browser,name,baseline) {
  const dir=join(root,name);
  const sprites=name.endsWith("2d"),mode=name.startsWith("control")?0:name==="world3d"?1:2;
  const {server,url}=await serve(dir);
  const page=await browser.newPage({viewport:size,deviceScaleFactor:1});
  const errors=[],samples=[],controls=new Map();
  page.on("pageerror",err=>errors.push(err.message));
  page.on("console",msg=>{if (msg.type()==="error") errors.push(msg.text());});
  try {
    await page.route("**/*",r=>r.request().url().startsWith(url)?r.continue():r.abort());
    await page.addInitScript(observe);
    await page.goto(url);
    await page.waitForFunction(()=>globalThis.scheduled||document.querySelector("canvas").dataset.state==="failed",
      null,{timeout:20000,polling:40});
    assert.deepEqual(errors,[],name+" startup: "+errors.join("; "));
    const adapter=await page.evaluate(()=>{
      const {vendor,architecture,description,device,isFallbackAdapter}=observed.adapter.info;
      return {vendor,architecture,description,device,isFallbackAdapter};
    });
    assert.equal(adapter.isFallbackAdapter,false,"Hardware WebGPU required");
    assert(adapter.vendor && !/swiftshader|software|llvmpipe|warp/i.test(JSON.stringify(adapter)));
    async function frame(label,tick,ms,collect=false) {
      const png=collect && [1,9,33].includes(tick);
      const {raw,png:image,...s}=await page.evaluate(o=>globalThis.capture(o),{ms,collect,png});
      assert.equal(s.mode,mode);
      assert.equal(s.depth,!mode||!tick?null:sprites?"none":mode===1?"less-equal":"always");
      assert.equal(s.draws[0].particle,false);
      assert(sprites?s.draws[0].vertices===6 && s.draws[0].count>0:s.draws[0].vertices===65034);
      if (sprites) assert.equal(s.pose[0],tick);
      if (mode) {
        assert.equal(s.tick,tick,label);
        assert.equal(s.hash,hashes[tick],"Wrong Wang hash at "+label);
        assert(tick?s.instances>0 && s.instances<=(tick<=24?48:96):s.instances===0);
        if (tick) assert.deepEqual(s.draws[1],{vertices:6,count:s.instances,particle:true});
      }
      assert.equal(s.draws.length,mode && tick?2:1);
      if (image) await saveProof(name+"-"+tick+".png",Buffer.from(image,"base64"));
      let delta;
      if (raw) {
        const pixels=Buffer.from(raw,"base64");
        assert.equal(sha(pixels),s.sha256);
        if (!mode) controls.set(tick,{pixels,pose:s.pose});
        else {
          const reference=baseline.get(tick);
          assert.deepEqual(s.pose,reference.pose,"Emitter changed game simulation");
          const diff=difference(reference.pixels,pixels);
          if (!tick || (mode===1 && tick===1)) {
            // The entire first world burst is inside the opaque deck.
            assert.equal(diff.count,0,"Depth occlusion or initial clear failed");
          } else {
            assert(diff.count>2 && diff.count<size.width*size.height/4,name+" bad RGB delta at "+tick);
            if (tick===1) {
              const [l,t,r,b]=diff.bounds;
              assert(l>=474 && r<=485 && t>=287 && b<=298,"Wrong Canvas scale or anchor");
            }
          }
          delta=diff;
        }
      }
      samples.push({label,...s,diff:delta});
      return s;
    }
    const first=[];
    const ticks=[0,1,9,17,25,33,41,49,57];
    for (const t of ticks) first.push(await frame("tick"+t,t,!t?0:t===1?17:134,true));
    assert.deepEqual(await frame("hold",57,0),first.at(-1));
    // R is a latched tap on sprites; use exactly one tick. The 3D renderer
    // also has an independent six-second material spin cycle: align it by
    // completing that cycle while holding reset (elapsed so far: 955 ms).
    await page.keyboard.down("r");
    const reset=await frame("reset",0,sprites?17:6000-955);
    await page.keyboard.up("r");
    assert.deepEqual(reset,first[0],"Reset did not restore initial GPU and gameplay state");
    for (let i=1;i<ticks.length;i++) {
      const t=ticks[i];
      assert.deepEqual(await frame("repeat"+t,t,t===1?17:134),first[i],"Replay diverged at tick "+t);
    }
    if (sprites && mode) {
      const at=await page.evaluate(()=>globalThis.upgrade());
      assert.equal(at,2057);
      const paused=await frame("upgrade",at,0);
      assert.equal(paused.pose[2],1);
      assert.deepEqual(await frame("paused",at,134),paused,"Particles moved behind upgrade prompt");
    }
    assert.deepEqual(errors,[]);
    const wasm=sha(await readFile(join(dir,"gameplay.wasm")));
    const result={name,adapter,wasm,samples};
    await saveProof(name+".json",JSON.stringify(result,null,2));
    console.log("PASS",name,adapter.vendor,samples.length,"frames");
    return {result,controls};
  } catch (error) {
    console.error(name,errors);
    throw error;
  } finally {
    await page.close();
    server.closeAllConnections();
    server.close();
  }
}

const browser=await chromium.launch({channel:"msedge",headless:true,args:["--mute-audio"]});
try {
  const runs=[];
  for (const game of ["3d","2d"]) {
    const {result,controls}=await verify(browser,"control"+game);
    runs.push(result);
    if (game==="3d") runs.push((await verify(browser,"world3d",controls)).result);
    runs.push((await verify(browser,"canvas"+game,controls)).result);
  }
  await saveProof("report.json",JSON.stringify({format:"be.web-particles/1",browser:browser.version(),size,runs},null,2));
  console.log("Verified:",join(proof,"report.json"));
} finally {await browser.close();}
