import test from "node:test";
import assert from "node:assert/strict";
import {createHash, generateKeyPairSync, sign, webcrypto} from "node:crypto";
import {openPresentationFeed, presentationConfig} from "./presentation.mjs";

const app="com.example.presentation", url="https://cdn.invalid/show/";
const dataset={game:"verified",applicationId:app,appVersion:"1.0.0",appBuild:"1",updateProtocol:"BEP1"};
const hash=bytes=>createHash("sha256").update(bytes).digest("hex");

function replace(t,name,value) {
  const old=Object.getOwnPropertyDescriptor(globalThis,name);
  Object.defineProperty(globalThis,name,{value,configurable:true});
  t.after(()=>{ if(old) Object.defineProperty(globalThis,name,old); else delete globalThis[name]; });
}

function fixture(t) {
  const {publicKey,privateKey}=generateKeyPairSync("ec",{namedCurve:"P-256"});
  const config=presentationConfig(dataset,{url,channel:"main",spki:publicKey.export({type:"spki",format:"der"}).toString("base64")});
  const state=new Map(), requests=[], draws=[], cancelled=[];
  const env={config,state,requests,draws,cancelled,files:new Map(),quota:false,online:true,reject:0};
  replace(t,"crypto",webcrypto);
  replace(t,"indexedDB",{open(){
    const result={close(){},transaction(_,mode){
      const operations=[], staged=new Map();
      let aborted=false;
      const tx={abort(){aborted=true;},objectStore(){return {
        get(key){const request={};operations.push(()=>{request.result=structuredClone(state.get(key));request.onsuccess?.();});return request;},
        put(value,key){assert.equal(mode,"readwrite");staged.set(key,structuredClone(value));},
      };}};
      queueMicrotask(()=>{
        for(const operation of operations) operation();
        if(aborted || (env.quota&&mode==="readwrite")){tx.error=Error("quota");tx.onabort?.();return;}
        for(const [key,value] of staged)state.set(key,value);
        tx.oncomplete?.();
      });
      return tx;
    }};
    const request={result};queueMicrotask(()=>request.onsuccess());return request;
  }});
  replace(t,"fetch",async(address,options)=>{
    assert.ok(address.startsWith(url));assert.equal(options.redirect,"error");assert.equal(options.credentials,"omit");
    const path=address.slice(url.length);
    requests.push(path);
    if(!env.online)throw Error("offline");
    return env.files.has(path) ? new Response(env.files.get(path)) : new Response(null,{status:404});
  });
  t.mock.method(console,"warn",()=>{});
  env.publish=(version,scope=app,channel="main")=>{
    const files=[Buffer.from("timeline"),Buffer.from("director"),Buffer.from("post")];
    const head=["BEPRES1",channel,version,...files.flatMap(bytes=>[bytes.length,hash(bytes)])].join(":");
    const signature=sign("sha256",Buffer.from(`BEP1:${scope}:${head}`),{key:privateKey,dsaEncoding:"ieee-p1363"});
    env.files=new Map(files.map(bytes=>[`${hash(bytes)}.bepres`,bytes]));
    env.files.set("presentation.txt",head+":"+signature.toString("base64"));
  };
  env.open=()=>openPresentationFeed(config,payload=>{
    if(payload.version===env.reject)throw Error("invalid candidate semantics");
    assert.equal(payload.director,"director");
    return {activate:()=>draws.push(payload.version),cancel:()=>cancelled.push(payload.version)};
  });
  return env;
}

test("wrong project and channel request no objects; digest mismatch never prepares", async t=>{
  const env=fixture(t), feed=await env.open();
  try {
    env.publish(1,"com.foreign.presentation");
    await assert.rejects(feed.refresh(),/signature/);
    assert.deepEqual(env.requests,["presentation.txt"]);
    env.requests.length=0;
    env.publish(1,app,"other");
    await assert.rejects(feed.refresh(),/channel/);
    assert.deepEqual(env.requests,["presentation.txt"]);
    env.publish(1);
    env.files.set(`${hash(Buffer.from("director"))}.bepres`,Buffer.from("Director"));
    await assert.rejects(feed.refresh(),/digest/);
    assert.deepEqual(env.draws,[]);
    assert.equal(env.state.size,0);
  }finally{await feed.close();}
});

test("atomic floor survives rejected staging, failed storage, offline restore and lost content", async t=>{
  const env=fixture(t), feed=await env.open();
  let durableFiles;
  try {
    env.publish(2);
    durableFiles=new Map(env.files);
    assert.equal(await feed.refresh(),2);
    const saved=env.state.get("floor");
    env.publish(3);
    env.reject=3;
    await assert.rejects(feed.refresh(),/semantics/);
    env.reject=0;
    env.quota=true;
    await assert.rejects(feed.refresh(),/quota/);
    assert.deepEqual(env.cancelled,[3]);
    assert.deepEqual(env.draws,[2]);
    assert.equal(env.state.get("floor"),saved);
  }finally{await feed.close();}
  env.quota=false;
  env.online=false;
  const restored=await env.open();
  try {assert.equal(await restored.restore(),2);}
  finally{await restored.close();}
  env.online=true;
  env.state.delete("accepted");
  env.publish(1);
  env.requests.length=0;
  const damaged=await env.open();
  try {
    await assert.rejects(damaged.refresh(),/stale/);
    assert.deepEqual(env.requests,["presentation.txt"]);
    env.files=durableFiles;
    assert.equal(await damaged.refresh(),2);
  }finally{await damaged.close();}
  assert.deepEqual(env.draws,[2,2,2]);
});
