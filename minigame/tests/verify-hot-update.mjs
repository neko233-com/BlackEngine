#!/usr/bin/env node
// Re-runnable acceptance for a WeChat mini-game export with remote assets:
// 1) online launch with one injected HTTP 503 -> runtime retries once and caches;
// 2) offline relaunch -> zero network requests, cached assets still render;
// 3) offline launch with empty cache -> fails cleanly.
import assert from 'node:assert/strict';
import {cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync, statSync} from 'node:fs';
import {crc32, deflateSync} from 'node:zlib';
import {dirname, join, resolve} from 'node:path';
import {createServer, get as httpGetRaw} from 'node:http';
import {tmpdir} from 'node:os';
import {platform} from './host.mjs';
import runtime from '../runtime/runtime.js';
import {sha256Hex} from '../runtime/sha256.js';
import {buildRemoteManifest} from '../package.mjs';

const MIME={'.png':'image/png','.jpg':'image/jpeg','.bin':'application/octet-stream','.wav':'audio/wav'};

export function configOf(exportDir) {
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
    unlinkSync(p){ const file=real(p); if (existsSync(file)) { rmSync(file,{force:true}); } },
    writeFileSync(p,data){ mkdirSync(dirname(real(p)),{recursive:true}); writeFileSync(real(p),Buffer.from(data)); },
    copyFileSync(from,to){ mkdirSync(dirname(real(to)),{recursive:true}); writeFileSync(real(to),readFileSync(real(from))); },
    writeFile({filePath,data,success,fail}){
      queueMicrotask(()=>{
        try { mkdirSync(dirname(real(filePath)),{recursive:true}); writeFileSync(real(filePath),Buffer.from(data)); success(); }
        catch (error) { fail(error); }
      });
    },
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

export async function flushUntil(predicate, timeoutMs=4000) {
  const deadline=Date.now()+timeoutMs;
  while (Date.now()<deadline) {
    if (predicate()) return;
    await new Promise(r=>setTimeout(r,10));
  }
  assert(predicate(),'timed out waiting for acceptance condition');
}

export async function launch({config, remoteDir, cacheDir, tmpDir, offline, failFirst, requestLog}) {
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
  // Keep the exported logical endpoint stable across ephemeral local servers.
  // Only the mock host transport maps that exact authority to localhost.
  const configured=new URL(config.remote.baseUrl);
  const prefix=configured.pathname.replace(/\/$/,'');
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
    assert(urlObj.origin===configured.origin && urlObj.pathname.startsWith(prefix+'/'));
    const key=decodeURIComponent(urlObj.pathname.slice(prefix.length+1));
    const req=httpGet(baseUrl+'/'+key, timeout, (status, body)=>{
      if (status!==200) { fail({errMsg:'HTTP '+status}); return; }
      const tmpPath='/wxtmp/'+key.replace(/[^A-Za-z0-9._-]/g,'_');
      mkdirSync(dirname(real(tmpPath)),{recursive:true});
      writeFileSync(real(tmpPath),body);
      success({statusCode:200,tempFilePath:tmpPath});
    }, error=>fail({errMsg:String(error&&error.message||error)}));
    return req;
  };
  const cfg={...config,backend:'webgpu'};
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

function pngChunk(tag,data) {
  const out=Buffer.alloc(12+data.length);
  out.writeUInt32BE(data.length,0);
  out.write(tag,4,'latin1');
  data.copy(out,8);
  out.writeUInt32BE(crc32(out.subarray(4,8+data.length))>>>0,8+data.length);
  return out;
}
function solidPng(width,height,rgba) {
  const ihdr=Buffer.alloc(13);
  ihdr.writeUInt32BE(width,0); ihdr.writeUInt32BE(height,4);
  ihdr[8]=8; ihdr[9]=6;
  const rows=Buffer.alloc((1+width*4)*height);
  for (let y=0;y<height;y++) {
    const at=y*(1+width*4)+1;
    for (let x=0;x<width;x++) {
      rows[at+x*4]=rgba[0]; rows[at+x*4+1]=rgba[1]; rows[at+x*4+2]=rgba[2]; rows[at+x*4+3]=rgba[3];
    }
  }
  return Buffer.concat([
    Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a]),
    pngChunk('IHDR',ihdr), pngChunk('IDAT',deflateSync(rows)), pngChunk('IEND',Buffer.alloc(0))
  ]);
}
function manifestFromDir(dir) {
  const files=new Map();
  function walk(sub) {
    for (const name of readdirSync(join(dir,sub))) {
      const rel=sub ? sub+'/'+name : name;
      if (rel==='manifest.json') continue;
      const full=join(dir,rel);
      if (statSync(full).isDirectory()) walk(rel);
      else files.set('remote/'+rel,readFileSync(full));
    }
  }
  walk('');
  return buildRemoteManifest(files);
}

export async function runHotUpdateAcceptance(exportDir) {
  assert.equal(sha256Hex(new Uint8Array([97,98,99])),'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  exportDir=resolve(exportDir);
  const config=configOf(exportDir);
  assert(config.remote,'export has no remote configuration');
  const remoteDir=join(exportDir,'remote');
  const root=mkdtempSync(join(tmpdir(),'be-hot-update-'));
  let online,offline,hot,bad,cold;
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
    assert(second.remote.manifestOffline===true);
    const offlineRequests=requests.slice(offlineRequestsStart);
    assert(offlineRequests.every(r=>r.path==='manifest.json'));
    assert(second.gpu.draws>=1);
    await offline.close();
    // CDN hot update: publish a new HD image + manifest; the cached atlas stays
    // intact (cache hit) while the changed HD layer is re-downloaded and verified.
    const hotRemote=join(root,'remote-hot');
    cpSync(remoteDir,hotRemote,{recursive:true});
    const hdRel=config.hd.files[0].slice('remote/'.length);
    writeFileSync(join(hotRemote,hdRel),solidPng(config.hd.width,config.hd.height,[200,32,48,255]));
    writeFileSync(join(hotRemote,'manifest.json'),JSON.stringify(manifestFromDir(hotRemote),null,2)+'\n');
    hot=await launch({
      config,remoteDir:hotRemote,cacheDir:join(root,'cache-online'),tmpDir:join(root,'tmp-hot'),
      offline:false,failFirst:new Map(),requestLog:requests
    });
    assert(!hot.error,'hot-update startup failed: '+hot.error);
    hot.host.pump(0);
    await flushUntil(()=>hot.app.stats().remote.updated>=1);
    await new Promise(r=>setTimeout(r,20));
    hot.host.pump(1);
    const third=hot.app.stats();
    assert.equal(third.remote.errors,0);
    assert(third.remote.updated>=1);
    assert(third.remote.cacheHits>=1);
    assert.notEqual(third.remote.manifestVersion,first.remote.manifestVersion);
    assert(third.gpu.draws>=1);
    await hot.close();
    // Tampered CDN file (manifest hash unchanged) must fail SHA-256 verification.
    const badRemote=join(root,'remote-bad');
    cpSync(remoteDir,badRemote,{recursive:true});
    writeFileSync(join(badRemote,hdRel),solidPng(config.hd.width,config.hd.height,[8,9,10,255]));
    bad=await launch({
      config,remoteDir:badRemote,cacheDir:join(root,'cache-bad'),tmpDir:join(root,'tmp-bad'),
      offline:false,failFirst:new Map(),requestLog:requests
    });
    assert(!bad.error,'tampered startup should reach frame loop: '+bad.error);
    bad.host.pump(0);
    await flushUntil(()=>/checksum mismatch/.test(bad.app.stats().failure));
    assert.match(String(bad.app.stats().failure),/checksum mismatch/);
    await bad.close();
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
      online:{downloads:first.remote.downloads,errors:first.remote.errors,draws:first.gpu.draws,manifestVersion:first.remote.manifestVersion},
      offline:{downloads:second.remote.downloads,errors:second.remote.errors,draws:second.gpu.draws,manifestOffline:second.remote.manifestOffline},
      hot:{downloads:third.remote.downloads,errors:third.remote.errors,updated:third.remote.updated,cacheHits:third.remote.cacheHits,manifestVersion:third.remote.manifestVersion,draws:third.gpu.draws},
      tamperedError:String(bad.app.stats().failure),coldError:String(cold.error),cached
    };
  } finally {
    for (const session of [online,offline,hot,bad,cold]) {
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