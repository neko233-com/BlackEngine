import assert from "node:assert/strict";
import test from "node:test";
import {checkAtlas, checkEmbedded, decodeTexture, decodeScene, material} from "./geometry.mjs";
import {textureArray} from "./verify-layers.mjs";

test("sprites require a single 512x512 BTX1 even with a signed BE4 graph", () => {
  const atlas = Buffer.alloc(12+512*512*4);
  atlas.write("BTX1");
  atlas.writeUInt32LE(512,4);
  atlas.writeUInt32LE(512,8);
  assert.doesNotThrow(()=>checkAtlas(decodeTexture(atlas)));
  atlas.writeUInt32LE(256,4);
  atlas.writeUInt32LE(1024,8);
  assert.throws(()=>checkAtlas(decodeTexture(atlas)),/single 512x512/);
  atlas.write("BTX2");
  atlas.writeUInt16LE(512,4);atlas.writeUInt16LE(512,6);
  atlas.writeUInt32LE(2,8);
  const array=Buffer.concat([atlas,atlas.subarray(12)]);
  assert.throws(()=>checkAtlas(decodeTexture(array)),/single 512x512/);
});

function triangle(a,b=a,c=a) {
  const mesh = Buffer.alloc(216);
  [a,b,c].forEach((v,i) => mesh.writeFloatLE(v,(31+i*11)*4));
  return mesh;
}

test("BE2 all codes; independent channels never depend on a second layer", () => {
  for (const code of [0,1,...Array.from({length:260},(_,i)=>256+i)]) {
    const n = code === 0 ? 0 : code === 1 ? 7 : code - 256;
    assert.equal(material(code), n);
    const layers = Math.floor(n/4);
    const mesh = triangle(code);
    assert.equal(decodeScene(mesh,Math.max(1,layers))[53],code);
    if (layers <= 1) assert.equal(decodeScene(mesh)[31],code);
    else {
      assert.throws(()=>decodeScene(mesh), /requires BE4/);
      assert.throws(()=>decodeScene(mesh,layers-1), /missing BE4/);
    }
  }
  for (const code of [-1,1.5,2,42,255,256.5,516,Infinity,NaN])
    assert.throws(()=>decodeScene(triangle(code),64),/invalid BE2/);
  for (const mesh of [triangle(264,1),triangle(264,264,1),triangle(1,263),triangle(0,256)])
    assert.throws(()=>decodeScene(mesh,64),/inconsistent BE2/);
});

test("BE2 validates all actor codes before layer lookup and preserves raw triangle equality", () => {
  for (let actor=1; actor<=16; ++actor) {
    for (let surface=256; surface<=515; ++surface) {
      const code = actor * 1024 + surface;
      assert.equal(material(code),surface-256);
      assert.equal(decodeScene(triangle(code),64)[53],code);
    }
    for (const n of [0,1,255,256.5,516,1023])
      assert.throws(()=>decodeScene(triangle(actor*1024+n),64),/invalid BE2/);
  }
  assert.throws(()=>decodeScene(triangle(17*1024+256),64),/invalid BE2/);
  assert.throws(()=>decodeScene(triangle(1280,2304),64),/inconsistent BE2/);
  assert.throws(()=>decodeScene(triangle(1280,256),64),/inconsistent BE2/);
  assert.throws(()=>decodeScene(triangle(1024+264),1),/missing BE4/);
});

test("BTX2 header, exact length, increasing plane order, shared 4 Mi texel budget", () => {
  const pixels = Buffer.from([0,20,40,60,80,100,120,140]);
  const exact = textureArray(1,1,2,pixels);
  const detail = decodeTexture(exact);
  assert.deepEqual(detail.pixels,pixels);
  assert.equal(detail.layers,2);
  const cap = textureArray(256,256,64,Buffer.alloc(16777216));
  assert.equal(decodeTexture(cap).layers,64);
  for (const [w,h,n] of [[0,1,2],[1,0,2],[2049,1,2],[1,65535,2],[1,1,1],[1,1,0],
    [1,1,65],[2048,2048,2],[2048,2048,0xffffffff],[257,256,64]])
    assert.throws(()=>decodeTexture(textureArray(w,h,n,pixels)),/dimensions|layers/);
  for (const bad of [exact.subarray(0,19),Buffer.concat([exact,Buffer.alloc(1)])])
    assert.throws(()=>decodeTexture(bad),/length/);
});

test("paired scene validation is mandatory for the baked baseline", () => {
  const detail = {layers:2};
  checkEmbedded(2,detail,null);
  checkEmbedded(2,detail,{bundle:true});
  checkEmbedded(1,detail,{bundle:false});
  assert.throws(()=>checkEmbedded(2,detail,{bundle:false}),/independent/);
  assert.throws(()=>checkEmbedded(2,{layers:1},{bundle:true}),/missing embedded/);
});
