import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync, existsSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createRequire} from 'node:module';
import {crc32, deflateSync} from 'node:zlib';
import {createHash} from 'node:crypto';
import {platform} from './host.mjs';
import runtime from '../runtime/runtime.js';
import {encodeAssetBundle} from '../asset-bundle.mjs';
import {assemble, inspect} from '../package.mjs';
import {configOf, launch, flushUntil} from './verify-hot-update.mjs';

const require=createRequire(import.meta.url);
const {openAssetBundle}=require('../runtime/asset-bundle.js');
const wxId='wx0123456789abcdef';
const gameplay=`function createBlackEngineGame(){return function(){return {
_BEGameInit(){},_BEGameCreate(){return 1;},_BEGameFrame(){return 1;},
_BEGameSprites(){return 1;},_BEGameDestroy(){},_malloc(){return 0;},_free(){},HEAPF32:[]
};};}`;

function chunk(tag,data) {
  const out=Buffer.alloc(12+data.length);
  out.writeUInt32BE(data.length,0); out.write(tag,4,'latin1'); data.copy(out,8);
  out.writeUInt32BE(crc32(out.subarray(4,8+data.length))>>>0,8+data.length);
  return out;
}
function png(width,height,rgba) {
  const ihdr=Buffer.alloc(13);
  ihdr.writeUInt32BE(width,0); ihdr.writeUInt32BE(height,4); ihdr[8]=8; ihdr[9]=6;
  const rows=Buffer.alloc((1+width*4)*height);
  for (let y=0;y<height;y++) {
    rows[y*(1+width*4)]=0;
    for (let x=0;x<width;x++) {
      const at=y*(1+width*4)+1+x*4;
      rows[at]=rgba[0]; rows[at+1]=rgba[1]; rows[at+2]=rgba[2]; rows[at+3]=rgba[3];
    }
  }
  return Buffer.concat([
    Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a]),
    chunk('IHDR',ihdr), chunk('IDAT',deflateSync(rows)), chunk('IEND',Buffer.alloc(0))
  ]);
}

test('BEAB bundle verifies deterministic hash, members and tamper rejection', () => {
  const first=encodeAssetBundle('ui', { 'b.bin':Buffer.from([1,2,3]), 'a.txt':Buffer.from('hello') });
  const second=encodeAssetBundle('ui', { 'a.txt':Buffer.from('hello'), 'b.bin':Buffer.from([1,2,3]) });
  assert(first.equals(second));
  const bundle=openAssetBundle(first);
  assert.equal(bundle.name,'ui');
  assert.equal(bundle.files.length,2);
  assert.deepEqual([...bundle.read('a.txt')], [...Buffer.from('hello')]);
  assert.deepEqual([...bundle.read('b.bin')], [1,2,3]);
  assert.equal(bundle.verify(),true);
  const tampered=Buffer.from(first);
  tampered[tampered.length-1]^=1;
  assert.throws(()=>openAssetBundle(tampered).read('b.bin'),/checksum mismatch/);
  const broken=Buffer.from(first);
  broken[0]=0;
  assert.throws(()=>openAssetBundle(broken),/magic/);
});

function exportBundleDir(fallback=false) {
  const buildRoot=join(dirname(fileURLToPath(import.meta.url)),'..','..','build');
  mkdirSync(buildRoot,{recursive:true});
  const root=mkdtempSync(join(buildRoot,'asset-bundle-test-'));
  const stage=join(root,'stage'), out=join(root,'out');
  mkdirSync(stage,{recursive:true}); mkdirSync(out,{recursive:true});
  const atlas=Buffer.alloc(12+512*512*4);
  atlas.write('BTX1',0,'latin1'); atlas.writeUInt32LE(512,4); atlas.writeUInt32LE(512,8);
  writeFileSync(join(stage,'atlas.betex'),atlas);
  writeFileSync(join(stage,'main.scene'),JSON.stringify({format:'be.scene/1',nodes:[{}]}));
  writeFileSync(join(stage,'gameplay.js'),gameplay);
  mkdirSync(join(stage,'hd'));
  writeFileSync(join(stage,'hd','manifest.json'),JSON.stringify({
    format:'be.hdmini/1',layers:1,width:16,height:8,files:['0.png']
  }));
  writeFileSync(join(stage,'hd','0.png'),png(16,8,[16,200,64,255]));
  const opts={
    platform:'wechat',backend:'auto',appid:wxId,title:'Bundle Game',width:1920,height:1080,
    post:null,remote:{baseUrl:'https://cdn.example.com/game',bundle:true}
  };
  try {
    if (fallback) {
      const bank=Buffer.alloc(24);bank.write('BAK1',0,'latin1');bank.writeUInt32LE(48000,4);
      bank.writeUInt32LE(1,8);bank.writeUInt32LE(1,12);bank.writeUInt32LE(1,16);
      writeFileSync(join(stage,'audio.beaudio'),bank);
    } else {
      // Preserve the old explicit placement assertions with measured source
      // bytes, not the obsolete placeholder metadata.
      const baseline=join(root,'baseline');mkdirSync(baseline);
      writeFileSync(join(stage,'export.json'),JSON.stringify({...opts,remote:null}));
      assemble(stage,baseline);
      const sizes={gameplay:readFileSync(join(baseline,'gameplay.js')).length,
        atlas:readFileSync(join(baseline,'assets/sprites.png')).length,
        atlasBytes:readFileSync(join(baseline,'assets/sprites.bin')).length,
        'hd/0':readFileSync(join(baseline,'assets/hd/0.png')).length};
      const asset=(address,bundle,pkg,kind='core')=>({address,bundle,package:pkg,kind,size:sizes[address],streamOrder:0});
      opts.assetPlan={
        ok:true,format:'blackengine.assetplan/1',mainBytes:sizes.gameplay,localBytes:sizes.gameplay,
        remoteBytes:sizes.atlas+sizes.atlasBytes+sizes['hd/0'],packages:0,streamOrder:[],
        bundles:[
          {name:'core_boot',package:'main',kind:'core',size:sizes.gameplay,assets:['gameplay'],deps:[]},
          {name:'atlas_remote',package:'remote',kind:'remote',size:sizes.atlas+sizes.atlasBytes,assets:['atlas','atlasBytes'],deps:[]},
          {name:'hd_remote',package:'remote',kind:'remote',size:sizes['hd/0'],assets:['hd/0'],deps:[]}
        ],assets:[
          asset('gameplay','core_boot','main'),asset('atlas','atlas_remote','remote','remote'),
          asset('atlasBytes','atlas_remote','remote','remote'),asset('hd/0','hd_remote','remote','remote')
        ]
      };
    }
    writeFileSync(join(stage,'export.json'),JSON.stringify(opts));
  const summary=assemble(stage,out);
    return {root,stage,out,summary};
  } catch(error) { rmSync(root,{recursive:true,force:true}); throw error; }
}

test('WeChat remote AssetBundle export packs remote files into BEAB archives and round-trips inspect', () => {
  const fixture=exportBundleDir();
  try {
    assert.equal(fixture.summary.platform,'wechat');
    assert(fixture.summary.remoteBytes>1024*1024);
    assert.deepEqual(inspect(fixture.out,'wechat'),fixture.summary);
    const manifest=JSON.parse(readFileSync(join(fixture.out,'remote','manifest.json'),'utf8'));
    assert.equal(manifest.format,'be.remote-manifest/1');
    assert.equal(manifest.bundles.length,2);
    assert.deepEqual(manifest.bundles.map(b=>b.name),['atlas_remote','hd_remote']);
    assert.equal(existsSync(join(fixture.out,'remote','assets')),false);
    assert.equal(existsSync(join(fixture.out,'remote','bundles','atlas_remote.assetbundle')),true);
    assert.equal(existsSync(join(fixture.out,'remote','bundles','hd_remote.assetbundle')),true);
    const cfg=configOf(fixture.out);
    assert.equal(cfg.remote.bundle,true);
    const atlasBundle=openAssetBundle(readFileSync(join(fixture.out,'remote','bundles','atlas_remote.assetbundle')));
    assert.equal(atlasBundle.has('assets/sprites.png'),true);
    assert.equal(atlasBundle.has('assets/sprites.bin'),true);
    // A tampered archive must be rejected before IDE import.
    const archive=join(fixture.out,'remote','bundles','atlas_remote.assetbundle');
    const bytes=readFileSync(archive);
    bytes[bytes.length-1]^=1;
    writeFileSync(archive,bytes);
    assert.throws(()=>inspect(fixture.out,'wechat'),/bundle checksum mismatch|Invalid/);
  } finally {
    rmSync(fixture.root,{recursive:true,force:true});
  }
});

test('WeChat runtime downloads AB bundles once, extracts members, and works offline from cache',{timeout:30000},async()=>{
  const fixture=exportBundleDir();
  let online,offline;
  try {
    const config=configOf(fixture.out);
    const remoteDir=join(fixture.out,'remote');
    const root=join(fixture.root,'runtime');
    mkdirSync(root,{recursive:true});
    const requests=[];
    let first;
    online=await launch({config,remoteDir,cacheDir:join(root,'cache'),tmpDir:join(root,'tmp-a'),
      offline:false,failFirst:new Map(),requestLog:requests});
    try {
      assert(!online.error,'bundle startup failed: '+online.error);
      online.host.pump(0);
      await flushUntil(()=>online.app.stats().remote.downloads>=2);
      await new Promise(r=>setTimeout(r,40));
      online.host.pump(1);
      await flushUntil(()=>online.app.stats().gpu.draws>=1);
      first=online.app.stats();
      assert.equal(first.remote.errors,0);
      assert(first.remote.downloads>=2);
      const assetRequests=requests.filter(r=>r.path.startsWith('assets/'));
      assert.deepEqual(assetRequests,[]);
      assert(requests.some(r=>r.path==='bundles/atlas_remote.assetbundle'));
      const cached=readdirSync(online.cacheDir);
      assert(cached.some(n=>n.includes('atlas_remote.assetbundle')));
      assert(cached.some(n=>n.includes('sprites.bin')));
    } finally { await online.close(); online=null; }
    offline=await launch({config,remoteDir,cacheDir:join(root,'cache'),tmpDir:join(root,'tmp-b'),
      offline:true,failFirst:new Map(),requestLog:requests});
    try {
      assert(!offline.error,'offline bundle startup failed: '+offline.error);
      offline.host.pump(0);
      await new Promise(r=>setTimeout(r,30));
      offline.host.pump(1);
      const second=offline.app.stats();
      assert.equal(second.remote.downloads,0);
      assert.equal(second.remote.errors,0);
      assert.equal(second.remote.manifestOffline,true);
      assert(second.gpu.draws>=1);
    } finally { await offline.close(); offline=null; }
  } finally {
    if (online) await online.close();
    if (offline) await offline.close();
    rmSync(fixture.root,{recursive:true,force:true});
  }
});
test('plan-free BEAB export defers optional archives and keeps hot-update bytes identical', async()=>{
  const fixture=exportBundleDir(true);
  let app,host;
  try {
    assert.deepEqual(inspect(fixture.out,'wechat'),fixture.summary);
    const remoteDir=join(fixture.out,'remote');
    const manifestBytes=readFileSync(join(remoteDir,'manifest.json'));
    const manifest=JSON.parse(manifestBytes);
    assert.deepEqual(manifest.bundles.map(b=>[b.name,b.files]),[
      ['remote_audio',['assets/1.wav']],
      ['remote_boot',['assets/sprites.bin','assets/sprites.png']],
      ['remote_hd',['assets/hd/0.png']]
    ]);
    const sha=data=>createHash('sha256').update(data).digest('hex');
    const members=new Map();
    for(const row of manifest.bundles) {
      const archive=readFileSync(join(remoteDir,row.path));
      assert.equal(row.size,archive.length);assert.equal(row.sha256,sha(archive));
      const reader=openAssetBundle(archive);
      assert.equal(reader.name,row.name);assert(reader.verify());
      assert.deepEqual(reader.files.map(f=>f.path),row.files);
      for(const rel of row.files) {
        const bytes=reader.read(rel);
        assert.equal(bytes.length,manifest.files[rel].size);
        assert.equal(sha(bytes),manifest.files[rel].sha256);members.set(rel,Buffer.from(bytes));
      }
    }
    const update=join(fixture.root,'update');mkdirSync(update);
    assemble(fixture.stage,update,{assetsOnly:true});
    assert.deepEqual(readFileSync(join(update,'remote','manifest.json')),manifestBytes);
    for(const row of manifest.bundles) assert.deepEqual(readFileSync(join(update,'remote',row.path)),readFileSync(join(remoteDir,row.path)));

    // Stock runtime, actual exported manifest/archive bytes; host callbacks
    // remain local synthetic and no optional download may gate the first tap.
    const files=new Map(),calls=[],frames=[];
    const get=path=>{assert(files.has(path),'missing '+path);return files.get(path);};
    host=platform({binary:true,binaryView:true,load:get});Object.assign(globalThis,host.clock);
    host.api.env={USER_DATA_PATH:'userdata'};
    host.api.getFileSystemManager=()=>({
      accessSync(path){get(path);},readFileSync(path){return get(path);},
      readFile({filePath,success,fail}){queueMicrotask(()=>{try{success({data:Uint8Array.from(get(filePath))});}catch(e){fail(e);}});},
      writeFileSync(path,data){files.set(path,Buffer.from(data));},
      copyFileSync(from,to){files.set(to,Buffer.from(get(from)));},
      unlinkSync(path){files.delete(path);}
    });
    host.api.downloadFile=call=>calls.push(call);
    let initialized=0,created=0;
    const game={HEAPF32:new Float32Array(8193),_BEGameInit(){initialized++;},_BEGameCreate(){created++;return 7;},
      _malloc(n){assert.equal(n,32768);return 4;},_free(ptr){assert.equal(ptr,4);},
      _BEGameDestroy(id){assert.equal(id,7);},
      _BEGameFrame(id,ticks,bits,ptr){assert.equal(id,7);assert.equal(ptr,4);frames.push([ticks,bits]);this.HEAPF32=new Float32Array(8193);this.HEAPF32[3]=1;return 1;},
      _BEGameSprites(id,w,h,ptr){assert.deepEqual([id,w,h,ptr],[7,1920,1080,4]);this.HEAPF32=new Float32Array(8193);this.HEAPF32.set([.5,.5,1,1,31,0,1,0],1);return 1;}
    };
    const config={...configOf(fixture.out),backend:'webgpu'};
    const start=runtime.start(host.api,game,config);
    const flush=()=>new Promise(r=>setImmediate(r));
    const paths=()=>calls.map(c=>new URL(c.url).pathname.replace('/game/',''));
    function deliver(i,rel) {
      assert.equal(paths()[i],rel);
      const name='tmp/'+i;files.set(name,readFileSync(join(remoteDir,rel)));
      calls[i].success({statusCode:200,tempFilePath:name});
    }
    await flush();assert.deepEqual(paths(),['manifest.json']);assert.equal(initialized,0);
    deliver(0,'manifest.json');await flush();
    assert.deepEqual(paths(),['manifest.json','bundles/remote_boot.assetbundle']);
    assert.equal(initialized,0);assert.equal(created,0);assert.deepEqual(frames,[]);
    deliver(1,'bundles/remote_boot.assetbundle');app=await start;
    assert.equal(initialized,1);assert.equal(created,1);
    assert.deepEqual(get('userdata/be_remote_assets_sprites.bin'),members.get('assets/sprites.bin'));
    host.pump(0);assert.equal(host.draws.length,1);assert.deepEqual(frames,[[0,0]]);
    assert.equal(calls.length,2);
    host.touch('Start',100,300);host.touch('End',100,300);
    // Stock warmNextHd runs after the first draw, not before it. Both
    // deferred requests may now be pending; neither callback gates the tap.
    await flush();assert.deepEqual(paths(),['manifest.json','bundles/remote_boot.assetbundle','bundles/remote_audio.assetbundle','bundles/remote_hd.assetbundle']);
    assert.deepEqual(host.played,[]);assert.equal(app.stats().gpu.hdLoaded,0);
    host.pump(17);assert.deepEqual(frames.at(-1),[1,16]);assert.equal(host.draws.length,2);assert.equal(calls.length,4);
    assert.deepEqual(host.played,[]);assert.equal(app.stats().gpu.hdLoaded,0);
    deliver(2,'bundles/remote_audio.assetbundle');deliver(3,'bundles/remote_hd.assetbundle');await flush();
    assert.deepEqual(get('userdata/be_remote_assets_1.wav'),members.get('assets/1.wav'));
    assert.deepEqual(get('userdata/be_remote_assets_hd_0.png'),members.get('assets/hd/0.png'));
    assert.deepEqual(host.played,['userdata/be_remote_assets_1.wav']);assert.equal(app.stats().gpu.hdLoaded,1);
    app.close();app=null;host.clean();host=null;
  } finally {
    if(app) app.close();if(host) host.clean();
    rmSync(fixture.root,{recursive:true,force:true});
  }
});
