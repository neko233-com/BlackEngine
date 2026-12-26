import test from "node:test";
import assert from "node:assert/strict";
import {createSettledPoseCache,splitBundle} from "./gameplay.mjs";

const marker=new TextEncoder().encode("\nBEWANG-BUNDLE/1\n");
function pack(runtime,bundle) {
  const json=new TextEncoder().encode(JSON.stringify(bundle));
  const bytes=new Uint8Array(runtime.length+marker.length+json.length);
  bytes.set(runtime);bytes.set(marker,runtime.length);bytes.set(json,runtime.length+marker.length);
  return bytes;
}

test("gameplay.wasm carries a valid Wang source bundle",()=>{
  const bundle={format:"wang-bundle/1",entry:"main.wang",files:[{name:"main.wang",source:"fn main(){}"}]};
  const parsed=splitBundle(pack(new Uint8Array([0,97,115,109,1,0,0,0]),bundle));
  assert.deepEqual(Array.from(parsed.wasm),[0,97,115,109,1,0,0,0]);
  assert.deepEqual(parsed.bundle,bundle);
});

test("malformed or missing Wang source bundles are rejected",()=>{
  assert.throws(()=>splitBundle(new Uint8Array([0,97,115,109])),/missing BEWANG-BUNDLE\/1/);
  assert.throws(()=>splitBundle(pack(new Uint8Array([0,97,115,109]),{format:"bad",entry:"x",files:[]})),/invalid Wang gameplay bundle/);
});

test("settled pose cache waits for equal zero-input ticked poses", () => {
  let calls=0;
  const cache=createSettledPoseCache(()=>{calls++;return {poses:[0,1,2],idleCacheSafe:true};});
  assert.deepEqual(cache.frame(0,0),[0,1,2]);
  assert.equal(calls,1);
  assert.deepEqual(cache.frame(1,0),[0,1,2]);
  assert.equal(calls,2);
  assert.deepEqual(cache.frame(1,0),[0,1,2]);
  assert.deepEqual(cache.frame(0,0),[0,1,2]);
  assert.equal(calls,2);
});

test("held input and pause bit wake Wang and clear the settled pose", () => {
  const calls=[];
  const cache=createSettledPoseCache((ticks,buttons)=>{
    calls.push({ticks,buttons});
    return {poses:[7,8],idleCacheSafe:true};
  });
  cache.frame(1,0);
  cache.frame(1,0);
  assert.equal(calls.length,2);
  cache.frame(0,2);
  assert.deepEqual(calls.at(-1),{ticks:0,buttons:2});
  cache.frame(0,0);
  assert.deepEqual(calls.at(-1),{ticks:0,buttons:0});
  cache.frame(1,0);
  assert.deepEqual(calls.at(-1),{ticks:1,buttons:0});
  cache.frame(1,0);
  const beforePause=calls.length;
  cache.frame(0,128);
  assert.equal(calls.length,beforePause+1);
  assert.deepEqual(calls.at(-1),{ticks:0,buttons:128});
  cache.frame(0,0);
  assert.equal(calls.length,beforePause+2);
});

test("pose changes postpone settlement until two adjacent outputs match", () => {
  const rows=[[0],[1],[1],[1]];
  let calls=0;
  const cache=createSettledPoseCache(()=>{calls++;return {poses:rows.shift(),idleCacheSafe:true};});
  assert.deepEqual(cache.frame(1,0),[0]);
  assert.deepEqual(cache.frame(1,0),[1]);
  assert.deepEqual(cache.frame(1,0),[1]);
  assert.equal(calls,3);
  assert.deepEqual(cache.frame(1,0),[1]);
  assert.equal(calls,3);
});

test("projects without an explicit idle-safe marker never skip Wang frames", () => {
  let calls=0;
  const cache=createSettledPoseCache(()=>{calls++;return {poses:[0,0],idleCacheSafe:false};});
  cache.frame(1,0);
  cache.frame(1,0);
  cache.frame(1,0);
  assert.equal(calls,3);
});
