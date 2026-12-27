// Exercise the shipping verifier and player event loop with no network, browser
// or persistent IDB. All keys, chunks and transactions live in this process.
import test from "node:test";
import assert from "node:assert/strict";
import {createHash, generateKeyPairSync, sign, webcrypto} from "node:crypto";
import {setImmediate as turn} from "node:timers/promises";
import {createBundleUpdater} from "./bundle.mjs";
import {bundleDownloads, watchUpdates} from "./updates.mjs";

const app = "com.example.garden";
const root = "https://offline.invalid/feed/";
const hash = bytes => createHash("sha256").update(bytes).digest("hex");
const chunk = 262144;

function replace(t, name, value) {
  const before = Object.getOwnPropertyDescriptor(globalThis, name);
  Object.defineProperty(globalThis, name, {configurable:true, value});
  t.after(() => before ? Object.defineProperty(globalThis,name,before) : delete globalThis[name]);
}

// Minimal asynchronous IDB adapter. A failed commit applies no cursor deletes
// or pointer writes. Reads clone data so in-place corruption is observable.
function database() {
  const db = {
    state:new Map([["bucket",42]]), chunks:new Map(), assets:new Map(), failCommit:false,
    transaction() {
      const operations = [];
      let committing = false, aborted = false;
      const tx = {
        abort() { aborted = true; },
        objectStore(name) {
          const store = db[name];
          return {
            get(key) {
              const req = {};
              operations.push(()=>{ req.result=structuredClone(store.get(key)); req.onsuccess?.(); });
              return req;
            },
            put(value,key) {
              const copy=structuredClone(value);
              if (name==="state" && key==="active") committing=true;
              operations.push(()=>store.set(key,copy));
              return {};
            },
            openCursor() {
              const req = {};
              operations.push(()=>{
                for (const [key,value] of store) {
                  req.result={key,value,delete:()=>store.delete(key),continue(){}};
                  req.onsuccess();
                }
                req.result=undefined;
                req.onsuccess();
              });
              return req;
            },
          };
        },
      };
      queueMicrotask(()=>{
        if (aborted || (committing && db.failCommit)) {
          tx.error=Error("quota");
          tx.onabort?.();
        } else {
          for (const run of operations) run();
          tx.oncomplete();
        }
      });
      return tx;
    },
  };
  return db;
}

function fixture(t) {
  const {publicKey,privateKey}=generateKeyPairSync("ec",{namedCurve:"P-256"});
  const config={bundle:true,url:root,applicationId:app,assetGroup:"night",
    spki:publicKey.export({type:"spki",format:"der"}).toString("base64")};
  const db=database(), files=new Map(), requests=[], decisions=[];
  const env={db,config,files,requests,decisions,online:true,locked:false,held:"",pending:0,peak:0,aborts:0};
  replace(t,"crypto",webcrypto);
  replace(t,"indexedDB",{open(){
    const req={result:db};queueMicrotask(()=>req.onsuccess());return req;
  }});
  replace(t,"navigator",{locks:{request:async(name,opts,fn)=>{
    assert.equal(opts.ifAvailable,true);
    return fn(env.locked ? null : {name});
  }}});
  replace(t,"fetch",async (url,{signal,redirect,credentials})=>{
    assert.ok(url.startsWith(root));
    assert.equal(redirect,"error");assert.equal(credentials,"omit");
    const key=url.slice(root.length);
    requests.push(key);
    if (!env.online) throw Error("offline");
    signal.throwIfAborted();
    env.pending++;
    env.peak=Math.max(env.peak,env.pending);
    try {
      if (key===env.held) {
        await new Promise((resolve,reject)=>{
          signal.addEventListener("abort",()=>{env.aborts++;reject(signal.reason);},{once:true});
        });
      }
      await turn();
      signal.throwIfAborted();
      return files.has(key) ? new Response(files.get(key)) : new Response(null,{status:404});
    } finally { env.pending--; }
  });
  t.mock.method(console,"warn",()=>{});
  t.mock.method(console,"info",()=>{});
  env.publishPlayer=version=>{
    const streams=[
      ["manifest.txt","BE1",".rgb",Buffer.from([1,2,3])],
      ["scene.txt","BE2",".bemesh",Buffer.alloc(216)],
      ["texture.txt","BE3",".betex",Buffer.from("425458310100000001000000ffffffff","hex")],
      ["audio.txt","BE5",".beaudio",Buffer.from("42414b3180bb000001000000010000000100000000000000","hex")],
    ];
    const publish=([file,kind,suffix,bytes])=>{
      const digest=hash(bytes), message=kind+":"+version+":"+digest;
      const signature=sign("sha256", Buffer.from("BEP1:"+app+":"+message),
        {key:privateKey,dsaEncoding:"ieee-p1363"}).toString("base64");
      files.set(file,message+":"+signature);
      files.set(digest+suffix,bytes);
      files.set(digest+".bechunk",bytes);
      return "A:asset"+kind.slice(2)+":"+kind+":"+bytes.length+":"+digest;
    };
    const lines=streams.map(publish);
    const catalog=Buffer.from(["BPQ1:10000:night:3:target_fps=120",...lines,
      "P:night:asset1,asset2,asset3,asset5"].join("\n"));
    publish(["bundle.txt","BE4",".becat",catalog]);
    return files.get("bundle.txt");
  };
  env.publish=(version,{identity=app,rollout=10000}={})=>{
    function block(n,id) {
      const bytes=Buffer.alloc(n,id);
      const h=hash(bytes);
      files.set(h+".bechunk",bytes);
      return h;
    }
    const day=block(3,77), rgb=block(3,version), scene=block(216,20+version), tile=block(chunk,40+version);
    const catalog=Buffer.from([
      "BPK3:"+rollout+":main:2",
      "A:day:BE1:3:"+day, "A:tint:BE1:3:"+rgb, "A:mesh:BE2:216:"+scene,
      "A:texture:BE3:"+2*chunk+":"+tile+","+tile,
      "P:shared:mesh,texture", "P:main:day,shared", "P:night:tint,shared",
    ].join("\n"));
    const digest=hash(catalog);
    const message="BE4:"+version+":"+digest;
    const signature=sign("sha256", Buffer.from("BEP1:"+identity+":"+message),
      {key:privateKey,dsaEncoding:"ieee-p1363"}).toString("base64");
    const index=message+":"+signature;
    files.set("bundle.txt",index);files.set(digest+".becat",catalog);
    requests.length=0;env.peak=0;
    return {day,rgb,scene,tile,index,digest};
  };
  env.open=()=>createBundleUpdater(config,
    {limit:216,decode:bytes=>bytes},
    {limit:2*chunk,decode:bytes=>({pixels:bytes,layers:1})},
    {limit:24,decode:bytes=>bytes},
    async(version,values)=>{
      if (env.rejectPrepare) throw Error("GPU unavailable");
      assert.equal(values.texture.pixels.length,2*chunk);
      assert.equal(values.texture.pixels[0],values.texture.pixels[chunk]);
      env.onPrepare?.();
      return accepted=>decisions.push([version,accepted]);
    });
  return env;
}

test("signed named prefetch pins old generation, deduplicates and activates offline",async t=>{
  const f=fixture(t), run=await f.open();
  const first=f.publish(1);
  assert.equal((await run()).phase,"active");
  const next=f.publish(2), progress=[];
  const result=await run({mode:"prefetch",onProgress:s=>progress.push(s)});
  assert.equal(result.phase,"prefetched");
  assert.equal(result.active,1);
  assert.equal(f.db.state.get("index"),first.index);
  assert.deepEqual(f.decisions,[[1,true]]);
  assert.equal(f.peak,2);
  assert.equal(f.db.chunks.size,6);
  assert.equal(result.totalChunks,3);
  assert.equal(result.downloadedBytes,3+216+chunk);
  assert.equal(result.totalBytes,result.bytes);
  assert.equal(f.requests.filter(key=>key===next.tile+".bechunk").length,1);
  assert(!f.requests.includes(next.day+".bechunk"));
  assert.deepEqual(progress.filter(s=>s.phase==="downloading").map(s=>s.chunks),[0,1,2,3]);
  f.online=false;f.requests.length=0;
  const applied=await run({mode:"activate"});
  assert.equal(applied.phase,"active");assert.equal(applied.active,2);
  assert.equal(applied.cachedBytes,result.totalBytes);
  assert.equal(f.requests.length,0);
  assert.equal(f.db.state.get("index"),next.index);
  assert.equal(f.db.chunks.size,3);
  assert.deepEqual(f.decisions,[[1,true],[2,true]]);
});

test("abort in-flight fetch, drain lanes and resume only missing verified blocks",async t=>{
  const f=fixture(t), run=await f.open();
  const first=f.publish(1);await run();
  const next=f.publish(2);
  f.held=next.scene+".bechunk";
  const control=new AbortController();
  const result=await run({mode:"prefetch",signal:control.signal,onProgress:s=>{
    if(s.chunks===1) control.abort();
  }});
  assert.equal(result.phase,"cancelled");assert.equal(f.aborts,1);assert.equal(f.pending,0);
  assert.equal(f.db.state.get("index"),first.index);
  assert(f.db.chunks.has(next.rgb));assert(f.db.chunks.has(first.scene));
  f.held="";f.requests.length=0;
  const retried=await run({mode:"update"});
  assert.equal(retried.active,2);assert.equal(retried.cachedBytes,3);
  assert(!f.requests.includes(next.rgb+".bechunk"));
  assert.deepEqual(f.decisions,[[1,true],[2,true]]);
});

test("signature, rollout, stale releases, cross-tab lock and corrupt blocks cannot switch",async t=>{
  const f=fixture(t), run=await f.open();
  const initial=f.publish(3);await run();
  f.publish(4,{identity:"com.other.game"});
  assert.match((await run({mode:"prefetch"})).error,/signature/);
  assert.deepEqual(f.requests,["bundle.txt"]);
  f.publish(2);assert.match((await run()).error,/stale/);
  f.publish(4,{rollout:1});assert.equal((await run({mode:"prefetch"})).phase,"deferred");
  assert(!f.requests.some(key=>key.endsWith(".bechunk")));
  const next=f.publish(5);f.locked=true;
  assert.equal((await run({mode:"prefetch"})).phase,"busy");
  assert.equal(f.requests.length,0);f.locked=false;
  const file=next.tile+".bechunk";
  const good=f.files.get(file);
  f.files.set(file,Buffer.alloc(chunk));
  assert.match((await run({mode:"prefetch"})).error,/invalid BE4 chunk/);
  assert(!f.db.chunks.has(next.tile));
  f.files.set(file,good);
  assert.equal((await run({mode:"prefetch"})).phase,"prefetched");
  f.db.chunks.get(next.tile)[0]^=1;
  assert.match((await run({mode:"activate"})).error,/damaged prefetched/);
  assert.equal(f.db.state.get("index"),initial.index);
  assert.deepEqual(f.decisions,[[3,true]]);
});

test("GPU prepare, late cancellation and transaction failure preserve playable bytes",async t=>{
  const f=fixture(t), run=await f.open();
  const initial=f.publish(1);await run();f.publish(2);
  f.rejectPrepare=true;assert.match((await run()).error,/GPU/);
  f.rejectPrepare=false;
  const controller=new AbortController();
  f.onPrepare=()=>controller.abort();
  assert.equal((await run({mode:"update",signal:controller.signal})).phase,"cancelled");
  f.onPrepare=null;f.db.failCommit=true;
  assert.match((await run()).error,/quota/);
  assert.deepEqual(f.decisions,[[1,true],[2,false],[2,false]]);
  assert.equal(f.db.state.get("active").index,initial.index);
  assert(f.db.chunks.has(initial.tile));
  f.online=false;f.requests.length=0;
  const reboot=await f.open();
  assert.equal((await reboot({mode:"restore"})).active,1);
  assert.equal(f.requests.length,0);
});

test("single-thread player: manual boot, coalesced prefetch, cancel, resume",async t=>{
  const f=fixture(t);
  let tick, alive=true;
  replace(t,"document",{hidden:false});
  replace(t,"setInterval",fn=>{tick=fn;});
  replace(t,"Worker",undefined);
  replace(t,"MessageChannel",undefined);
  await watchUpdates({...f.config,bundleManual:true},null,null,null,null,null,()=>alive);
  await turn();
  const api=bundleDownloads();
  assert.equal(api.automatic,false);
  assert.equal(api.status.phase,"embedded");
  const states=[];
  const unsubscribe=api.subscribe(state=>states.push(state.phase));
  tick();assert.equal(f.requests.length,0);
  const next=f.publish(1);
  const first=api.prefetch();
  assert.equal(api.prefetch(),first);
  assert.equal((await first).phase,"prefetched");
  assert(states.includes("downloading"));
  f.requests.length=0;tick();await turn();
  assert.equal(f.requests.length,0);assert(!f.db.state.has("active"));
  assert(f.db.chunks.has(next.tile));
  f.publish(2);
  const cancelled=api.update();
  assert(api.cancel());
  assert.equal((await cancelled).phase,"cancelled");
  assert(!f.db.state.has("index"));
  f.publish(3,{rollout:0});
  assert.equal((await api.resume()).phase,"deferred");
  assert(api.automatic);
  unsubscribe();
  alive=false;
  tick();
  assert.equal(bundleDownloads(),null);
});

test("signed BE4 from fetch through commit, device loss and offline restore on the player loop", async t=>{
  const f=fixture(t);
  replace(t,"Worker",undefined);
  replace(t,"MessageChannel",undefined);
  replace(t,"document",{hidden:false});
  replace(t,"setInterval",()=>{});
  let alive=true;
  const events=[];
  const prepare=kind=>version=>accepted=>events.push([kind,version,accepted]);
  const boot=()=>watchUpdates({...f.config,bundleManual:true}, v=>events.push(["color",v,true]),
    prepare("scene"),prepare("texture"),prepare("audio"),prepare("settings"),
    (v,speed,particles,reuse,quality)=>{
      assert.deepEqual(quality,{tier:3,overrides:[["target_fps",120]]});
      return prepare("quality")(v);
    },()=>alive);
  await boot();
  const api=bundleDownloads();
  const first=f.publishPlayer(1);
  assert.equal((await api.update()).phase,"active");
  assert.equal(f.db.state.get("index"),first);
  const full=["settings","scene","texture","audio","quality","color"];
  assert.deepEqual(events.splice(0),full.map(k=>[k,1,true]));
  const next=f.publishPlayer(2);
  api.subscribe(s=>{ if (s.phase==="committing") alive=false; });
  const lost=await api.update();
  assert.match(lost.error,/cached but not activated/);
  assert.equal(lost.active,1);
  assert.equal(f.db.state.get("index"),next);
  assert.deepEqual(events.splice(0),[["settings",2,false],["quality",2,false]]);
  f.online=false;alive=true;f.requests.length=0;
  await boot();
  assert.deepEqual(events,full.map(k=>[k,2,true]));
  assert.deepEqual(f.requests,[]);
});

test("single-thread independent signed streams preserve texture reuse",async t=>{
  const f=fixture(t);
  replace(t,"Worker",undefined);
  replace(t,"MessageChannel",undefined);
  replace(t,"document",{hidden:false});
  let tick;
  replace(t,"setInterval",fn=>{tick=fn;});
  const active={}, textures=[];
  const prepare=kind=>(version,value)=>ok=>{
    if (ok) active[kind]=version;
    if (kind==="texture") textures.push(value);
  };
  async function wait(version) {
    for (let i=0;i<200 && !["color","scene","texture","audio"].every(k=>active[k]===version);i++) await turn();
    assert.deepEqual(active,{color:version,scene:version,texture:version,audio:version});
  }
  f.publishPlayer(1);
  await watchUpdates({...f.config,bundle:false},v=>{active.color=v;},prepare("scene"),prepare("texture"),prepare("audio"));
  await wait(1);
  f.publishPlayer(2);
  tick();
  await wait(2);
  assert.equal(textures[0].pixels.length,4);
  assert.equal(textures[1],null);
});
