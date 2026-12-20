#!/usr/bin/env node
// Re-runnable acceptance for a WeChat mini-game export with remote assets:
// 1) online launch with one injected HTTP 503 -> runtime retries once and caches;
// 2) offline relaunch -> zero network requests, cached assets still render;
// 3) offline launch with empty cache -> fails cleanly.
import assert from 'node:assert/strict';
import {existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync, statSync} from 'node:fs';
import {dirname, join, resolve} from 'node:path';
import {createServer, get as httpGetRaw} from 'node:http';
import {tmpdir} from 'node:os';
import {platform} from './host.mjs';
import runtime from '../runtime/runtime.js';

const MIME={'.png':'image/png','.jpg':'image/jpeg','.bin':'application/octet-stream','.wav':'audio/wav'};

function configOf(exportDir) {
  const entry=readFileSync(join(exportDir,'game.js'),'utf8');
  const line=entry.match(/^const config=(.+);$/m);
  assert(line,'game.js missing config line');
  return JSON.parse(line[1]);
}

function gameStub(batchTile=4096) {
  return {
    HEAPF32:new Float32Array(8193),
    _BEGameInit(){}, _BEGameCreate(){return 7;},
    _malloc(n){assert.equal(n,32768); return 4;},
    _free(ptr){assert.equal(ptr,4); this.freed=(this.freed||0)+1;},
    _BEGameDestroy(id){assert.equal(id,7); this.destroyed=(this.destroyed||0)+1;},
    _BEGameFrame(id,ticks,bits){
      assert.equal(id,7); this.frames=(this.frames||0)+1;
      this.HEAPF32=new Float32Array(8193); return 1;
    },
    _BEGameSprites(id,w,h,ptr){
      assert.equal(id,7); assert.equal(ptr,4);
      this.HEAPF32=new Float32Array(8193);
      this.HEAPF32.set([0.5,0.5,1,1,batchTile,0,1,0],1);
      return 1;
    }
  };
}

function makeVirtualFs(cacheDir, tmpDir) {
  const real=p=>{
    if (p==='/wxuser' || p==='/wxtmp') return p==='/wxuser' ? cacheDir : tmpDir;
    if (p.startsWith('/wxuser/')) return join(cacheDir, p.slice(8));
    if (p.startsWith('/wxtmp/')) return join(tmpDir, p.slice(8));
    return p;
  };
  const fs=()=>({
    accessSync(p){ if (!existsSync(real(p))) throw Error('ENOENT '+p); },
    copyFileSync(from,to){ mkdirSync(dirname(real(to)),{recursive:true}); writeFileSync(real(to),readFileSync(real(from))); },
    readFile({filePath,success,fail}){
      queueMicrotask(()=>{
        try {
          const data=readFileSync(real(filePath));
          success({data:data.buffer.slice(data.byteOffset,data.byteOffset+data.byteLength)});
        } catch (error) { fail(error); }
      });
    }
  });
  return {fs,real};
}

async function flushUntil(predicate, timeoutMs=4000) {
  const deadline=Date.now()+timeoutMs;
  while (Date.now()<deadline) {
    if (predicate()) return;
    await new Promise(r=>setTimeout(r,10));
  }
  assert(predicate(),'timed out waiting for acceptance condition');
}

async function launch({config, remoteDir, cacheDir, tmpDir, offline, failFirst, requestLog}) {
  mkdirSync(cacheDir,{recursive:true}); mkdirSync(tmpDir,{recursive:true});
  const loaded=new Map();
  const server=createServer((req,res)=>{
    const path=req.url.split('?')[0];
    const key=path.replace(/^\/+/, '');
    requestLog.push({path:key,offline});
    const failKey=key;
    if (offline || (failFirst.get(failKey)||0)>0) {
      if ((failFirst.get(failKey)||0)>0) failFirst.set(failKey,failFirst.get(failKey)-1);
      res.statusCode=503; res.end('offline'); return;
    }
    const file=join(remoteDir,key);
    if (!file.startsWith(remoteDir) || !existsSync(file) || !statSync(file).isFile()) {
      res.statusCode=404; res.end('missing'); return;
    }
    const ext=key.slice(key.lastIndexOf('.'));
    res.setHeader('content-type',MIME[ext]||'application/octet-stream');
    res.end(readFileSync(file));
  });
  await new Promise(r=>server.listen(0,'127.0.0.1',r));
  const port=server.address().port;
  const baseUrl='http://127.0.0.1:'+port;
  const {fs,real}=makeVirtualFs(cacheDir,tmpDir);
  const host=platform({load:path=>{
    const file=real(path);
    if (!existsSync(file)) throw Error('unexpected load '+path);
    return readFileSync(file);
  }});
  Object.assign(globalThis,host.clock);
  host.api.env={USER_DATA_PATH:'/wxuser'};
  host.api.getFileSystemManager=fs;
  host.api.showLoading=()=>{}; host.api.hideLoading=()=>{};
  host.api.downloadFile=({url,timeout,success,fail})=>{
    const urlObj=new URL(url);
    const key=decodeURIComponent(urlObj.pathname.replace(/^\/+/, ''));
    const req=httpGet(baseUrl+'/'+key, timeout, (status, body)=>{
      if (status!==200) { fail({errMsg:'HTTP '+status}); return; }
      const tmpPath='/wxtmp/'+key.replace(/[^A-Za-z0-9._-]/g,'_');
      mkdirSync(dirname(real(tmpPath)),{recursive:true});
      writeFileSync(real(tmpPath),body);
      success({statusCode:200,tempFilePath:tmpPath});
    }, error=>fail({errMsg:String(error&&error.message||error)}));
    return req;
  };
  const cfg={...config,backend:'webgpu',remote:{...config.remote,baseUrl}};
  let app,error,closed=false;
  try { app=await runtime.start(host.api,gameStub(),cfg); }
  catch (e) { error=e; }
  return {
    host,get app(){return app;},get error(){return error;},
    async close(){
      if (closed) return;
      closed=true;
      if (app) app.close();
      try { host.clean(); }
      finally { await new Promise(r=>server.close(()=>r())); }
    },
    cacheDir
  };
}

function httpGet(url, timeout, onDone, onError) {
  // localhost-only HTTP, matching mini-game downloadFile callback semantics.
  const req=httpGetRaw(url,res=>{
    const chunks=[];
    res.on('data',c=>chunks.push(c));
    res.on('end',()=>onDone(res.statusCode,Buffer.concat(chunks)));
  });
  req.setTimeout(timeout,()=>{req.destroy(Error('timeout'));});
  req.on('error',onError);
  return req;
}

export async function runHotUpdateAcceptance(exportDir) {
  exportDir=resolve(exportDir);
  const config=configOf(exportDir);
  assert(config.remote,'export has no remote configuration');
  const remoteDir=join(exportDir,'remote');
  const root=mkdtempSync(join(tmpdir(),'be-hot-update-'));
  let online,offline,cold;
  try {
    const requests=[];
    const failFirst=new Map([['assets/hd/0.png',1]]);
    online=await launch({
      config,remoteDir,cacheDir:join(root,'cache-online'),tmpDir:join(root,'tmp-online'),
      offline:false,failFirst,requestLog:requests
    });
    assert(!online.error,'online startup failed: '+online.error);
    online.host.pump(0);
    await flushUntil(()=>online.app.stats().remote.downloads>=2);
    await new Promise(r=>setTimeout(r,20));
    online.host.pump(1);
    const first=online.app.stats();
    assert.equal(first.remote.errors,0);
    assert(first.remote.downloads>=2);
    assert(first.gpu.draws>=1);
    assert.equal(requests.filter(r=>r.path==='assets/hd/0.png').length,2);
    const cached=readdirNames(online.cacheDir);
    assert(cached.some(n=>n.includes('sprites.bin')));
    assert(cached.some(n=>n.includes('hd_0.png')));
    await online.close();
    const offlineRequestsStart=requests.length;
    offline=await launch({
      config,remoteDir,cacheDir:join(root,'cache-online'),tmpDir:join(root,'tmp-offline'),
      offline:true,failFirst,requestLog:requests
    });
    assert(!offline.error,'offline cached startup failed: '+offline.error);
    offline.host.pump(0);
    await new Promise(r=>setTimeout(r,30));
    offline.host.pump(1);
    const second=offline.app.stats();
    assert.equal(second.remote.downloads,0);
    assert.equal(second.remote.errors,0);
    assert.equal(requests.length,offlineRequestsStart);
    assert(second.gpu.draws>=1);
    await offline.close();
    cold=await launch({
      config,remoteDir,cacheDir:join(root,'cache-cold'),tmpDir:join(root,'tmp-cold'),
      offline:true,failFirst,requestLog:requests
    });
    assert(cold.error,'offline empty-cache launch should fail');
    assert.match(String(cold.error),/Cannot download/);
    await cold.close();
    return {
      ok:true, format:'be.hotupdate.acceptance/1', exportDir,
      config:{atlas:config.atlas,atlasBytes:config.atlasBytes,hd:config.hd,remote:config.remote},
      online:{downloads:first.remote.downloads,errors:first.remote.errors,draws:first.gpu.draws},
      offline:{downloads:second.remote.downloads,errors:second.remote.errors,draws:second.gpu.draws},
      coldError:String(cold.error),cached
    };
  } finally {
    for (const session of [online,offline,cold]) {
      if (session) await session.close().catch(()=>{});
    }
    rmSync(root,{recursive:true,force:true});
  }
}

function readdirNames(dir) {
  return existsSync(dir) ? readdirSync(dir) : [];
}

const isMain=process.argv[1] && resolve(process.argv[1])===resolve(new URL(import.meta.url).pathname);
if (isMain) {
  const dir=process.argv[2];
  if (!dir) { console.error('usage: node verify-hot-update.mjs <exportDir>'); process.exit(2); }
  const result=await runHotUpdateAcceptance(dir);
  console.log(JSON.stringify(result,null,2));
}