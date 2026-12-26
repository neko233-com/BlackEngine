import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import {realpathSync, mkdtempSync, mkdirSync, writeFileSync, rmSync, linkSync, symlinkSync, statSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {spawn} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {createHotServer, parseArgs} from './hot-server.mjs';

const script=fileURLToPath(new URL('./hot-server.mjs',import.meta.url));

function request(port,path,{method='GET',headers={}}={}) {
  return new Promise((resolve,reject)=>{
    const req=http.request({host:'127.0.0.1',port,path,method,headers},res=>{
      const chunks=[];
      res.on('data',chunk=>chunks.push(chunk));
      res.on('end',()=>resolve({status:res.statusCode,headers:res.headers,body:Buffer.concat(chunks)}));
    });
    req.on('error',reject);
    req.end();
  });
}

function workspace() {
  const root=mkdtempSync(join(realpathSync(tmpdir()),'be-hot-server-'));
  const feed=join(root,'feed'), cdn=join(root,'cdn');
  mkdirSync(feed);
  mkdirSync(join(cdn,'assets'),{recursive:true});
  writeFileSync(join(feed,'bundle.txt'),'BE4:1:abc');
  const hashed='a'.repeat(64)+'.becat';
  writeFileSync(join(feed,hashed),'catalog');
  writeFileSync(join(feed,'secret.bin'),'not-a-feed');
  writeFileSync(join(cdn,'assets','sprites.png'),Buffer.from([0x89,0x50,0x4e,0x47,1,2,3]));
  writeFileSync(join(cdn,'assets','sprites.bin'),Buffer.from('atlas-bytes'));
  writeFileSync(join(cdn,'assets','1.wav'),Buffer.from('RIFFdata'));
  writeFileSync(join(cdn,'assets','config.json'),'{"ok":true}');
  writeFileSync(join(cdn,'assets','evil.js'),'alert(1)');
  writeFileSync(join(cdn,'.env'),'SECRET=1');
  return {root,feed,cdn,hashed};
}

async function start(options) {
  const hot=await createHotServer({...options,port:0,quiet:true});
  await hot.listen();
  return {hot,port:hot.address().port};
}

test('MP4 byte ranges support seeks, suffixes and unsatisfied offsets',async()=>{
  const ws=workspace();
  writeFileSync(join(ws.cdn,'intro.mp4'),'abcdefgh');
  const {hot,port}=await start({root:ws.cdn,mode:'cdn'});
  try {
    const range=Range=>request(port,'/intro.mp4',{headers:{Range}});
    const r=await range('bytes=2-4');
    assert.equal(r.status,206);
    assert.equal(r.headers['content-type'],'video/mp4');
    assert.equal(r.headers['content-range'],'bytes 2-4/8');
    assert.equal(r.body.toString(),'cde');
    assert.equal((await range('bytes=-2')).body.toString(),'gh');
    assert.equal((await range('bytes=5-')).body.toString(),'fgh');
    assert.equal((await range('bytes=9-')).status,416);
  } finally {await hot.close();rmSync(ws.root,{recursive:true,force:true});}
});

test('hot server feed mode enforces whitelist, no listing, no links and no-store', async () => {
  const ws=workspace();
  writeFileSync(join(ws.feed,'manifest.txt'),'BE4:manifest');
  const hard=join(ws.feed,'linked.txt');
  linkSync(join(ws.feed,'manifest.txt'),hard);
  try {
    const {hot,port}=await start({root:ws.feed,mode:'feed'});
    try {
      const ok=await request(port,'/bundle.txt?fresh=1');
      assert.equal(ok.status,200);
      assert.equal(ok.body.toString(),'BE4:1:abc');
      assert.equal(ok.headers['content-type'],'application/octet-stream');
      assert.equal(ok.headers['cache-control'],'no-store');
      assert.equal(ok.headers['x-content-type-options'],'nosniff');
      assert.equal(ok.headers['access-control-allow-origin'],undefined);
      const hashed=await request(port,'/'+ws.hashed);
      assert.equal(hashed.status,200);
      assert.equal((await request(port,'/secret.bin')).status,404);
      assert.equal((await request(port,'/')).status,404);
      assert.equal((await request(port,'/linked.txt')).status,404);
      assert.equal((await request(port,'/manifest.txt')).status,404);
      assert.equal((await request(port,'/.hidden.txt')).status,404);
      assert.equal((await request(port,'/%2e%2e/secret.bin')).status,400);
      assert.equal((await request(port,'/bundle.txt',{method:'POST'})).status,405);
      assert.equal((await request(port,'/bundle.txt',{method:'HEAD'})).status,405);
    } finally { await hot.close(); }
  } finally { rmSync(ws.root,{recursive:true,force:true}); }
});

test('hot server CDN mode serves assets with CORS, MIME, HEAD, OPTIONS, ETag and cache policy', async () => {
  const ws=workspace();
  try {
    const {hot,port}=await start({root:ws.cdn,mode:'cdn'});
    try {
      const png=await request(port,'/assets/sprites.png');
      assert.equal(png.status,200);
      assert.deepEqual([...png.body],[0x89,0x50,0x4e,0x47,1,2,3]);
      assert.equal(png.headers['content-type'],'image/png');
      assert.equal(png.headers['access-control-allow-origin'],'*');
      assert.equal(png.headers['cache-control'],'no-store');
      assert.equal(png.headers['x-content-type-options'],'nosniff');
      const wav=await request(port,'/assets/1.wav');
      assert.equal(wav.headers['content-type'],'audio/wav');
      const json=await request(port,'/assets/config.json');
      assert.equal(json.headers['content-type'],'application/json');
      const head=await request(port,'/assets/sprites.png',{method:'HEAD'});
      assert.equal(head.status,200);
      assert.equal(head.body.length,0);
      assert.equal(head.headers['content-length'],'7');
      const options=await request(port,'/assets/sprites.png',{method:'OPTIONS'});
      assert.equal(options.status,204);
      assert.equal(options.headers['access-control-allow-methods'],'GET, HEAD, OPTIONS');
      assert.equal((await request(port,'/assets/evil.js')).status,404);
      assert.equal((await request(port,'/.env')).status,404);
      assert.equal((await request(port,'/assets/')).status,404);
      assert.equal((await request(port,'/assets/sprites.png',{method:'POST'})).status,405);
      assert.equal((await request(port,'/assets/%2e%2e/%2e%2e/feed/bundle.txt')).status,400);
    } finally { await hot.close(); }
    const cached=await start({root:ws.cdn,mode:'cdn',maxAge:60});
    try {
      const first=await request(cached.port,'/assets/sprites.png');
      assert.equal(first.status,200);
      assert.equal(first.headers['cache-control'],'public, max-age=60');
      const etag=first.headers.etag;
      assert.match(etag,/^"[^"]+"$/);
      const again=await request(cached.port,'/assets/sprites.png',{headers:{'If-None-Match':etag}});
      assert.equal(again.status,304);
      assert.equal(again.body.length,0);
    } finally { await cached.hot.close(); }
  } finally { rmSync(ws.root,{recursive:true,force:true}); }
});

test('hot server mounts feed and CDN together and auto mode picks asset rules', async () => {
  const ws=workspace();
  try {
    const {hot,port}=await start({mode:'auto',mounts:[
      {prefix:'/updates',dir:ws.feed,mode:'feed'},
      {prefix:'/cdn',dir:ws.cdn,mode:'cdn'}
    ]});
    try {
      const feed=await request(port,'/updates/bundle.txt');
      assert.equal(feed.status,200);
      assert.equal(feed.headers['cache-control'],'no-store');
      assert.equal((await request(port,'/updates/assets/sprites.png')).status,404);
      const cdn=await request(port,'/cdn/assets/sprites.png');
      assert.equal(cdn.status,200);
      assert.equal(cdn.headers['content-type'],'image/png');
      assert.equal((await request(port,'/other/bundle.txt')).status,404);
    } finally { await hot.close(); }
    const autoDir=join(ws.root,'auto');
    mkdirSync(autoDir);
    writeFileSync(join(autoDir,'bundle.txt'),'auto-feed');
    writeFileSync(join(autoDir,'pic.png'),'png-bytes');
    writeFileSync(join(autoDir,'notes.exe'),'blocked');
    const auto=await start({root:autoDir,mode:'auto'});
    try {
      const feed=await request(auto.port,'/bundle.txt');
      assert.equal(feed.headers['content-type'],'application/octet-stream');
      assert.equal(feed.headers['access-control-allow-origin'],undefined);
      const pic=await request(auto.port,'/pic.png');
      assert.equal(pic.status,200);
      assert.equal(pic.headers['access-control-allow-origin'],'*');
      assert.equal((await request(auto.port,'/notes.exe')).status,404);
    } finally { await auto.hot.close(); }
  } finally { rmSync(ws.root,{recursive:true,force:true}); }
});

test('hot server rejects linked mounts, bad options and non-loopback binds unless allowed', async () => {
  const ws=workspace();
  try {
    await assert.rejects(createHotServer({root:join(ws.root,'missing')}),/ENOENT|no such file/);
    await assert.rejects(createHotServer({root:ws.feed,host:'0.0.0.0'}),/loopback only/);
    await assert.rejects(createHotServer({root:ws.feed,cert:'a.pem'}),/both cert and key/);
    await assert.rejects(createHotServer({mode:'auto'}),/Specify --(project, )?--root or --mount/);
    await assert.rejects(createHotServer({mounts:[{prefix:'/x',dir:ws.feed},{prefix:'/x',dir:ws.cdn}]}),/Duplicate mount prefix/);
    const lan=await createHotServer({root:ws.feed,mode:'feed',host:'0.0.0.0',allowLan:true,quiet:true});
    await lan.close();
    const linked=join(ws.root,'linked-feed');
    let madeLink=false;
    try { symlinkSync(ws.feed,linked,'junction'); madeLink=true; } catch {}
    if (madeLink) await assert.rejects(createHotServer({root:linked}),/Expected a physical directory|Linked mount directory/);
    const outside=join(ws.root,'outside');
    mkdirSync(outside);
    writeFileSync(join(outside,'secret.png'),'outside');
    const linkedInside=join(ws.cdn,'linked');
    let innerLink=false;
    try { symlinkSync(outside,linkedInside,'junction'); innerLink=true; } catch {}
    if (innerLink) {
      const {hot,port}=await start({root:ws.cdn,mode:'cdn'});
      try { assert.equal((await request(port,'/linked/secret.png')).status,404); }
      finally { await hot.close(); }
    }
  } finally { rmSync(ws.root,{recursive:true,force:true}); }
});

test('hot server arguments and CLI ready line work', async () => {
  const parsed=parseArgs(['--mount','feed:/updates=feed-dir','--mount','/cdn=cdn-dir','--port','17890','--max-age','5']);
  assert.deepEqual(parsed.mounts,[
    {prefix:'/updates',dir:'feed-dir',mode:'feed'},
    {prefix:'/cdn',dir:'cdn-dir',mode:'auto'}
  ]);
  assert.equal(parsed.mode,'auto');
  assert.equal(parsed.maxAge,5);
  assert.equal(parseArgs(['--root','x']).port,6570);
  assert.throws(()=>parseArgs(['--root','x','--port','70000']),/Invalid port/);
  assert.throws(()=>parseArgs(['--root','x','--unknown']),/Unknown option/);
  assert.throws(()=>parseArgs(['--root','x','--mode','bogus']),/Unknown server mode/);
  const ws=workspace();
  try {
    const byProject=parseArgs(['--project',ws.root]);
    assert.equal(byProject.port,6570);
    assert.equal(byProject.root,join(ws.root,'.local-cdn-server'));
    assert.equal(statSync(byProject.root).isDirectory(),true);
    const child=spawn(process.execPath,[script,'--root',ws.feed,'--mode','feed','--port','0','--quiet'],{
      stdio:['ignore','pipe','pipe']
    });
    try {
      const line=await new Promise((resolve,reject)=>{
        const timer=setTimeout(()=>reject(Error('ready line timeout')),8000);
        let out='';
        child.stdout.on('data',chunk=>{
          out+=chunk.toString();
          const idx=out.indexOf('\n');
          if (idx>=0) { clearTimeout(timer); resolve(out.slice(0,idx).trim()); }
        });
        child.once('exit',code=>{clearTimeout(timer); reject(Error('server exited '+code));});
        child.stderr.on('data',chunk=>{out+=chunk.toString();});
      });
      const match=/^Hot server ready: http:\/\/127\.0\.0\.1:(\d+)\/$/.exec(line);
      assert.ok(match,'unexpected ready line: '+line);
      const port=Number(match[1]);
      const res=await request(port,'/bundle.txt');
      assert.equal(res.status,200);
      assert.equal(res.body.toString(),'BE4:1:abc');
    } finally {
      child.kill();
      await new Promise(resolve=>child.once('exit',resolve));
    }
  } finally { rmSync(ws.root,{recursive:true,force:true}); }
});
