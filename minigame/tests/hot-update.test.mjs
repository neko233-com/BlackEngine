import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdirSync, mkdtempSync, rmSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {crc32, deflateSync} from 'node:zlib';
import {assemble, inspect} from '../package.mjs';
import {runHotUpdateAcceptance} from './verify-hot-update.mjs';

const wxId='wx0123456789abcdef';
const gameplay=`function createBlackEngineGame(){return function(){return {
_BEGameInit(){},_BEGameCreate(){return 1;},_BEGameFrame(){return 1;},
_BEGameSprites(){return 1;},_BEGameDestroy(){},_malloc(){return 0;},_free(){},HEAPF32:[]
};};}`;

function chunk(tag,data) {
  const out=Buffer.alloc(12+data.length);
  out.writeUInt32BE(data.length,0);
  out.write(tag,4,'latin1');
  data.copy(out,8);
  out.writeUInt32BE(crc32(out.subarray(4,8+data.length))>>>0,8+data.length);
  return out;
}
function png(width,height,rgba) {
  const ihdr=Buffer.alloc(13);
  ihdr.writeUInt32BE(width,0); ihdr.writeUInt32BE(height,4);
  ihdr[8]=8; ihdr[9]=6;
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

function exportDir() {
  const buildRoot=join(dirname(fileURLToPath(import.meta.url)),'..','..','build');
  mkdirSync(buildRoot,{recursive:true});
  const root=mkdtempSync(join(buildRoot,'hot-update-test-'));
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
  const asset=(address,bundle,pkg,kind='core')=>{return {
    address,bundle,package:pkg,kind,size:10,streamOrder:0
  };};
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
    platform:'wechat',backend:'auto',appid:wxId,title:'Hot Update',width:1920,height:1080,
    post:null,remote:{baseUrl:'https://cdn.example.com/game'},assetPlan:plan
  }));
  const summary=assemble(stage,out);
  return {root,stage,out,summary};
}

test('WeChat export with SmartPack plan passes online retry and offline cache acceptance',{timeout:30000},async()=>{
  const fixture=exportDir();
  try {
    assert.equal(fixture.summary.platform,'wechat');
    assert(fixture.summary.remoteBytes>1024*1024);
    assert.deepEqual(inspect(fixture.out,'wechat'),fixture.summary);
    const result=await runHotUpdateAcceptance(fixture.out);
    assert.equal(result.ok,true);
    assert(result.online.downloads>=2);
    assert.equal(result.online.errors,0);
    assert(result.online.draws>=1);
    assert.equal(result.offline.downloads,0);
    assert.equal(result.offline.errors,0);
    assert.equal(result.offline.manifestOffline,true);
    assert(result.offline.draws>=1);
    assert(result.online.manifestVersion);
    assert.notEqual(result.hot.manifestVersion,result.online.manifestVersion);
    assert(result.hot.updated>=1);
    assert(result.hot.cacheHits>=1);
    assert.equal(result.hot.errors,0);
    assert(result.hot.draws>=1);
    assert.match(result.tamperedError,/checksum mismatch/);
    assert.match(result.coldError,/Cannot download/);
  } finally {
    rmSync(fixture.root,{recursive:true,force:true});
  }
});