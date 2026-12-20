import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync, existsSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createRequire} from 'node:module';
import {crc32, deflateSync} from 'node:zlib';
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

function exportBundleDir() {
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
  const asset=(address,bundle,pkg,kind='core')=>({address,bundle,package:pkg,kind,size:10,streamOrder:0});
  const plan={
    ok:true,format:'blackengine.assetplan/1',mainBytes:30,localBytes:30,remoteBytes:50,
    packages:0,streamOrder:[],
    bundles:[
      {name:'core_boot',package:'main',kind:'core',size:10,assets:['gameplay'],deps:[]},
      {name:'atlas_remote',package:'remote',kind:'remote',size:30,assets:['atlas','atlasBytes'],deps:[]},
      {name:'hd_remote',package:'remote',kind:'remote',size:20,assets:['hd/0'],deps:[]}
    ],
    assets:[
      asset('gameplay','core_boot','main'),
      asset('atlas','atlas_remote','remote','remote'),
      asset('atlasBytes','atlas_remote','remote','remote'),
      asset('hd/0','hd_remote','remote','remote')
    ]
  };
  writeFileSync(join(stage,'export.json'),JSON.stringify({
    platform:'wechat',backend:'auto',appid:wxId,title:'Bundle Game',width:1920,height:1080,
    post:null,remote:{baseUrl:'https://cdn.example.com/game',bundle:true},assetPlan:plan
  }));
  const summary=assemble(stage,out);
  return {root,out,summary};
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