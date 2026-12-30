// Node-only deterministic gameplay proof using the real engine adapter.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {lstat,readFile} from 'node:fs/promises';
import {join,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createGame} from './game.mjs';
import {splitBundle} from './gameplay.mjs';

const root=dirname(fileURLToPath(import.meta.url));
const digest=bytes=>createHash('sha256').update(bytes).digest('hex');
const runtimeBytes=4487423;
const runtimeSHA='e2054d313437742304709258f17067801d71bebea9d8f377515581f09e1b59f0';
const marker=Buffer.from('\nBEWANG-BUNDLE/1\n','utf8');
async function contents(name,max){
  const pathname=join(root,name);
  const st=await lstat(pathname);
  assert(st.isFile()&&!st.isSymbolicLink()&&st.size>0&&st.size<=max);
  const bytes=await readFile(pathname);
  assert.equal(bytes.length,st.size);
  return bytes;
}
const raw=await contents('gameplay.wasm',runtimeBytes+marker.length+128*1024);
assert.equal(raw.indexOf(marker),runtimeBytes);
assert.equal(raw.lastIndexOf(marker),runtimeBytes);
assert.equal(digest(raw.subarray(0,runtimeBytes)),runtimeSHA);
const bundleBytes=raw.subarray(runtimeBytes+marker.length);
const {wasm,bundle}=splitBundle(raw);
assert.equal(digest(wasm),runtimeSHA);
assert.equal(bundle.format,'wang-bundle/1');
const paths=[
  'examples/web-dungeon-proof/src/Main.wang',
  'packages/BlackEngine-Dungeon2D/src/Dungeon2D.wang',
  'src/game/GameProtocol.wang',
];
const graph=JSON.parse(await contents('source-graph.json',16*1024));
assert.equal(graph.schema,'be.web-dungeon-source-graph/1');
assert.equal(graph.bundleSha256,digest(bundleBytes));
assert.equal(graph.bundleBytes,bundleBytes.length);
assert.equal(graph.runtimeSha256,runtimeSHA);
assert.equal(graph.runtimeBytes,runtimeBytes);
assert.equal(graph.files.length,paths.length);
assert.equal(bundle.files.length,paths.length);
assert.equal(bundle.entry,graph.files[0].name);
assert.deepEqual(graph.files.map(x=>x.path),paths);
assert.equal(new Set(graph.files.map(x=>x.name)).size,paths.length);
for(const row of graph.files){
  assert.equal(row.name,row.path);
  const matches=bundle.files.filter(x=>x.name===row.name);
  assert.equal(matches.length,1);
  const bytes=Buffer.from(matches[0].source,'utf8');
  assert.equal(bytes.length,row.bytes);
  assert.equal(digest(bytes),row.sha256);
}
assert.equal(graph.adapters.length,3);
for(const [idx,name] of ['game.mjs','gameplay.mjs','logger.mjs'].entries()){
  const row=graph.adapters[idx];assert.equal(row.path,'web/'+name);
  const bytes=await contents(name,128*1024);
  assert.equal(bytes.length,row.bytes);assert.equal(digest(bytes),row.sha256);
}
// Pure adapter split refuses missing/invalid marker; no fake gameplay bytes.
assert.throws(()=>splitBundle(Buffer.from([0,97,115,109])),/missing BEWANG-BUNDLE/);
assert.throws(()=>splitBundle(Buffer.concat([Buffer.from([0,97,115,109]),marker,Buffer.from('{}')])),/invalid Wang gameplay bundle/);

const expected=(x,y,key,escaped,steps)=>[
  x,y,key,escaped,steps,key,7,4,8,16,10,12,...Array(56).fill(0),
];
const initial=expected(1,1,0,0,0);
const first=await createGame(raw);
const second=await createGame(raw);
const frame=(game,ticks,mask,want)=>{
  const actual=new Float32Array(68);
  game.frame(ticks,mask,actual);
  assert.deepEqual(Array.from(actual),want);
};
try{
  frame(first,0,0,initial);frame(second,0,0,initial);
  const right=expected(2,1,0,0,1);
  frame(first,1,2,right);
  frame(first,1,2,right); // locked door before key
  assert.throws(()=>first.frame(1,3,new Float32Array(68)));
  assert.throws(()=>first.frame(2,2,new Float32Array(68)));
  frame(first,0,0,right);frame(second,0,0,initial);
  frame(first,1,8,expected(2,2,1,0,2)); // real collected key
  frame(first,1,4,expected(2,1,1,0,3));
  frame(first,1,2,expected(3,1,1,0,4)); // door now admits
  frame(first,1,2,expected(4,1,1,0,5));
  frame(first,1,2,expected(5,1,1,1,6));
  frame(first,1,1,expected(5,1,1,1,6)); // escaped: no more moves
  frame(second,1,2,right); // separate Wasm instance remains independent
  frame(first,1,128,initial);
  frame(first,0,0,initial);frame(second,0,0,right);
}finally{first.close();second.close();}
console.log(JSON.stringify({
  schema:'be.web-dungeon-node-proof/1',engineAdapter:'BE-GAME/1',sessions:2,
  poseFloats:68,acceptedPathMoves:6,malformedFrames:2,malformedBundleControls:2,
  blockedDoor:true,key:true,escape:true,reset:true,instanceIsolation:true,
  runtimeBytes,runtimeSha256:runtimeSHA,bundleBytes:bundleBytes.length,bundleSha256:digest(bundleBytes),
  gameplayBytes:raw.length,gameplaySha256:digest(raw),physicalBrowser:false,physicalGpu:false,
}));
