import test from 'node:test';
import assert from 'node:assert/strict';
import {assemble} from './model-import.mjs';

// Independent, small interleaved buffer with a nonzero bufferView and accessor offset.
function fixture(component=5123) {
  const nbytes=({5121:1,5123:2,5125:4})[component];
  const bin=Buffer.alloc(80+Math.ceil(3*nbytes/4)*4);
  const points=[[0,0,0],[1,0,0],[0,1,0]];
  for(const [i,p] of points.entries()){
    p.forEach((x,j)=>bin.writeFloatLE(x,8+i*24+j*4));
    bin.writeFloatLE(Math.SQRT1_2,20+i*24);
    bin.writeFloatLE(Math.SQRT1_2,24+i*24);
    bin.writeUIntLE(i,80+i*nbytes,nbytes);
  }
  const doc={asset:{version:'2.0'},buffers:[{byteLength:80+3*nbytes}],
    bufferViews:[{buffer:0,byteOffset:4,byteLength:76,byteStride:24,target:34962},
      {buffer:0,byteOffset:80,byteLength:nbytes*3,target:34963}],
    accessors:[{bufferView:0,byteOffset:4,type:'VEC3',componentType:5126,count:3,min:[0,0,0],max:[1,1,0]},
      {bufferView:0,byteOffset:16,type:'VEC3',componentType:5126,count:3},
      {bufferView:1,type:'SCALAR',componentType:component,count:3}],
    meshes:[{primitives:[{attributes:{POSITION:0,NORMAL:1},indices:2}]}]};
  return {doc,bin};
}
function pack({doc,bin},rewrite=s=>s){
  let data=rewrite(JSON.stringify(doc));
  data=Buffer.from(data.padEnd(Math.ceil(data.length/4)*4));
  const header=Buffer.alloc(20);
  header.write('glTF'); header.writeUInt32LE(2,4);
  header.writeUInt32LE(28+data.length+bin.length,8);
  header.writeUInt32LE(data.length,12); header.write('JSON',16);
  const chunk=Buffer.alloc(8);
  chunk.writeUInt32LE(bin.length); chunk.write('BIN',4);
  return Buffer.concat([header,data,chunk,bin]);
}
const node={mesh:'sample.glb',position:[2,3,4],scale:[2,4,3],yaw:Math.PI/2,color:0xf341ff,layer:64,spin:true,tint:true};
function run(bytes,nodes=[node],base=Buffer.alloc(84)){
  return assemble({nodes},base,()=>bytes);
}
function floats(buf,offset){
  return Array.from({length:11},(_,i)=>buf.readFloatLE(offset+4*i));
}
for(const component of [5121,5123,5125]){
  test('indexed stream, component '+component,()=>{
    const out=run(pack(fixture(component)));
    assert.equal(out.length,216);
    const v=floats(out,128);
    assert.deepEqual(v.slice(0,3),[2,3,2]);
    assert.deepEqual(v.slice(6),[0xf341ff,2,3,4,515]);
    assert(Math.abs(v[3])<1e-6 && Math.abs(v[4]-1/Math.sqrt(5))<1e-6 && Math.abs(v[5]+2/Math.sqrt(5))<1e-6);
    assert.deepEqual(floats(out,172).slice(0,3),[2,7,4]);
  });
}
test('mesh selection, multiple primitives and non-indexed face normal',()=>{
  const f=fixture();
  f.doc.meshes.push({primitives:[{attributes:{POSITION:0}},{attributes:{POSITION:0},indices:2}]});
  const base=Buffer.alloc(84+264,87);
  let reads=0;
  const inst={...node,meshIndex:1,layer:1};
  const data=assemble({nodes:[inst,{mesh:'plane'},node]},base,()=>{reads++;return pack(f);});
  assert.equal(reads,1);
  assert.equal(data.length,84+132*5);
  assert.deepEqual(data.subarray(0,84),base.subarray(0,84));
  assert.deepEqual(data.subarray(348,612),base.subarray(84));
  assert.deepEqual(data.subarray(84,216),data.subarray(216,348));
  const v=floats(data,84);
  assert.equal(v[3],1); assert.equal(v[4],0); assert(Math.abs(v[5])<1e-6);
  assert.equal(v[10],1);
});
test('zero supplied vertex normals fall back to the triangle face normal',()=>{
  const f=fixture();
  f.bin.fill(0,20,32);
  const out=run(pack(f));
  const v=floats(out,128);
  assert(Math.abs(v[3]-1)<1e-6 && Math.abs(v[4])<1e-6 && Math.abs(v[5])<1e-6);
});
test('inactive rows neither consume the Wang stream nor emit vertices; GLB layouts are still checked',()=>{
  const hidden={...node,active:true,activeInHierarchy:false};
  const plane={mesh:'plane'};
  const base=Buffer.alloc(84+264,23);
  const bytes=pack(fixture());
  const order=[hidden,{mesh:'cube',activeInHierarchy:false},plane,node,hidden];
  assert.deepEqual(run(bytes,order,base),run(bytes,[plane,node],base));
  assert.deepEqual(run(bytes,[hidden,plane],base),base);
  assert.throws(()=>run(bytes,[{...hidden,meshIndex:3},plane],base),/GLB:/);
  const bad=fixture();
  bad.doc.accessors[0].type='VEC2';
  assert.throws(()=>run(pack(bad),[hidden,plane],base),/unsupported layout/);
});
test('actor slots are canonical and never alias old materials',()=>{
  const bytes=pack(fixture());
  for(const [actor,layer,spin,tint,expected] of [
    [0,0,false,false,0],[1,0,false,false,1280],[1,1,true,true,1287],[16,64,true,true,16899]
  ]){
    const out=run(bytes,[{...node,actor,layer,spin,tint}]);
    for(const i of [31,42,53]) assert.equal(out.readFloatLE(4*i),expected);
  }
  for(const actor of [-1,17,0.5,'1']) assert.throws(()=>run(bytes,[{...node,actor}]),/invalid integer/);
});
test('combined triangle limit includes behavior and Wang geometry',()=>{
  const f=fixture();
  const bytes=pack(f);
  const max=8650836;
  // Simulate a cooked Wang stream of two-triangle planes without giant JSON.
  const block={mesh:'plane'};
  const full=Array.from({length:32767},()=>block);
  assert.equal(run(bytes,[...full,node,node],Buffer.alloc(max-264)).length,max);
  assert.equal(run(bytes,[...full,node,node,{...node,activeInHierarchy:false}],Buffer.alloc(max-264)).length,max);
  assert.throws(()=>run(bytes,[...full,node,node,node],Buffer.alloc(max-264)),/triangle limit/);
  // The behavior header costs exactly three triangles. Match the input
  // length to the plane count so a primitive mismatch cannot mask overflow.
  const planes=full.slice(1);
  const base=Buffer.alloc(480+planes.length*264);
  const withBehavior=(...models)=>assemble({nodes:[...planes,...models],behavior:[1]},base,()=>bytes);
  assert.equal(withBehavior(node).length,max);
  assert.throws(()=>withBehavior(node,node),/triangle limit/);
});
test('invalid GLB containers',()=>{
  const f=fixture();
  for(const offset of [0,4,8,12,16,pack(f).length-f.bin.length-8,pack(f).length-f.bin.length-4]){
    const b=pack(f); b[offset]^=1; assert.throws(()=>run(b),/GLB:/);
  }
  assert.throws(()=>run(pack(f,s=>s.replace('"version"', '"\\u0076ersion":"2.0","version"'))),/duplicate/);
  assert.throws(()=>run(pack(f),[{...node,meshIndex:1}]),/GLB:/);
});
const bad = {
  version:d=>d.asset.version='1.0', external:d=>d.buffers[0].uri='../x.bin', padding:d=>d.buffers[0].byteLength=76,
  image:d=>d.images=[{uri:'https://example.invalid/image'}], compression:d=>d.extensionsRequired=['KHR_draco_mesh_compression'],
  skin:d=>d.skins=[{}], animation:d=>d.animations=[{}], weight:d=>d.meshes[0].weights=[1],
  morph:(d,p)=>p.targets=[{}], joints:(d,p)=>p.attributes.JOINTS_0=2, line:(d,p)=>p.mode=1,
  view:d=>d.bufferViews[0].buffer=1, span:d=>d.bufferViews[0].byteLength=9999,
  stride:d=>d.bufferViews[0].byteStride=14, indexStride:d=>d.bufferViews[1].byteStride=4,
  misaligned:d=>d.accessors[1].byteOffset=15, truncated:d=>d.bufferViews[0].byteLength=75,
  sparse:d=>d.accessors[0].sparse={}, normalized:d=>d.accessors[0].normalized=true,
  negative:d=>d.accessors[0].count=-1, oversize:d=>d.accessors[1].count=1e12, length:d=>d.accessors[1].count=2,
  attribute:d=>d.accessors[1].type='VEC2', indexType:d=>d.accessors[2].componentType=5126,
  triangle:d=>d.accessors[2].count=2, index:(d,p,b)=>b.writeUInt16LE(3,82),
  finite:(d,p,b)=>b.writeFloatLE(NaN,8), infinity:(d,p,b)=>b.writeFloatLE(Infinity,20),
  overflow:(d,p,b)=>b.writeFloatLE(9000000,8),
  degenerate:(d,p,b)=>{delete p.attributes.NORMAL;b.writeUInt16LE(0,82);}
};
for(const [name,edit] of Object.entries(bad)) test('reject '+name,()=>{
  const f=fixture();
  edit(f.doc,f.doc.meshes[0].primitives[0],f.bin);
  assert.throws(()=>run(pack(f)),/GLB:/);
});
test('sparse accessors and sparse-only indices are applied before cooking',()=>{
  const bin=Buffer.alloc(64);
  [[0,2,0],[1,0,0],[0,1,0]].forEach((p,i)=>p.forEach((x,j)=>bin.writeFloatLE(x,i*12+j*4)));
  bin.writeUInt8(1,36);
  [3,5,0].forEach((x,j)=>bin.writeFloatLE(x,40+j*4));
  bin.writeUInt8(0,52); bin.writeUInt8(1,53); bin.writeUInt8(2,54);
  bin.writeUInt16LE(0,56); bin.writeUInt16LE(1,58); bin.writeUInt16LE(2,60);
  const doc={asset:{version:'2.0'},buffers:[{byteLength:64}],
    bufferViews:[{buffer:0,byteOffset:0,byteLength:36},{buffer:0,byteOffset:36,byteLength:3},
      {buffer:0,byteOffset:40,byteLength:12},{buffer:0,byteOffset:52,byteLength:3},
      {buffer:0,byteOffset:56,byteLength:6}],
    accessors:[{bufferView:0,componentType:5126,type:'VEC3',count:3,min:[0,0,0],max:[1,5,0],
      sparse:{count:1,indices:{bufferView:1,componentType:5121},values:{bufferView:2}}},
      {componentType:5123,type:'SCALAR',count:3,
      sparse:{count:3,indices:{bufferView:3,componentType:5121},values:{bufferView:4}}}],
    meshes:[{primitives:[{attributes:{POSITION:0},indices:1}]}]};
  const out=run(pack({doc,bin}),[{...node,position:[0,0,0],scale:[1,1,1],yaw:0}]);
  assert.equal(out.length,216);
  const fs=[]; for(let i=84;i<out.length;i+=4) fs.push(out.readFloatLE(i));
  assert(fs.some((v,i)=>v===3 && fs[i+1]===5 && fs[i+2]===0),'sparse position override');
  assert.throws(()=>run(pack({doc:{...doc,accessors:[{...doc.accessors[0],sparse:{...doc.accessors[0].sparse,count:2}}],meshes:doc.meshes},bin}),/GLB:/));
});
