import test from "node:test";
import assert from "node:assert/strict";
import {geometryPages, pageTriangles} from "./geometry.mjs";

test("full-detail page cache handles a moving actor, tail, eviction and reload",()=>{
  const v=new Float32Array((pageTriangles*33)*33+33);
  for(let i=0;i<v.length-33;i+=11) { v[i]=4; v[i+10]=1280; }
  let uploads=0,drops=0;
  const cache=geometryPages(v,data=>({id:uploads++,data,destroy(){drops++}}));
  assert.equal(cache.count,34);
  const u=new Float32Array(96);
  u[0]=u[5]=u[10]=u[15]=u[21]=u[25]=1;
  assert.deepEqual(cache.select(u).map(b=>b.data.length),[33]);
  assert.equal(uploads,1);
  u[32]=-3; // exactly on right edge
  assert.equal(cache.select(u).length,34);
  u[35]=100;
  for(let i=0;i<60;i++) assert.equal(cache.select(u).length,1);
  assert.equal(drops,33);
  u[35]=0;
  assert.equal(cache.select(u).length,34);
  assert.equal(uploads,67);
  cache.destroy(); assert.equal(uploads,drops);
});
test("mixed transforms stay visible; rotating camera sees previously hidden geometry",()=>{
  const v=new Float32Array(66),u=new Float32Array(96);
  u[0]=u[5]=u[10]=u[15]=u[21]=u[25]=1;
  for(let i=0;i<v.length;i+=11) v[i]=1.2;
  const cache=geometryPages(v,()=>({}));
  assert.equal(cache.select(u).length,0);
  u[28]=Math.PI/4;
  assert.equal(cache.select(u).length,1);
  u[28]=0; v[43]=1280;
  assert.equal(geometryPages(v,()=>({})).select(u).length,1);
  assert.throws(()=>geometryPages(v.subarray(1),()=>({})));
});
