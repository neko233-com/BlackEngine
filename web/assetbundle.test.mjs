import {test} from "node:test";
import assert from "node:assert/strict";
import {randomBytes} from "node:crypto";
import {sealBundle, openBundle, httpBundle} from "./assetbundle.mjs";

const key = randomBytes(32), block = 262144;
const data = Buffer.concat([Buffer.alloc(block,1),randomBytes(block),Buffer.alloc(block,2)]);
async function pack() {
  const parts = [];
  const stats = await sealBundle(key,[{id:"movie/shot01",size:data.length,async *stream() {
    yield data.subarray(0,3); yield data.subarray(3);
  }}],async part => parts.push(part));
  assert.equal(stats.compressed,2);
  assert.equal(stats.chunks,3);
  const buf = Buffer.concat(parts);
  assert.equal(stats.stored,buf.length);
  assert(!buf.includes("movie/shot01"));
  return buf;
}
const memory = (buf, reads=[]) => ({size:buf.length,async read(i,n){
  reads.push([i,n]);
  return buf.subarray(i,i+n);
}});
const concat = async stream => Buffer.concat(await Array.fromAsync(stream));
test("lazy cross-block seek, empty ranges and cancellation", async () => {
  const bytes = await pack(), reads = [];
  const bundle = await openBundle(key,memory(bytes,reads));
  assert.equal(reads.length,2);
  const from=block-4,to=block+3;
  assert.deepEqual(await concat(bundle.stream("movie/shot01",{from,to})),data.subarray(from,to));
  assert.equal(reads.length,4);
  assert.equal(reads[3][1],block+16);
  await concat(bundle.stream("movie/shot01",{from:4,to:4}));
  await assert.rejects(concat(bundle.stream("movie/shot01",{from:-1})));
  assert.equal(reads.length,4);
  const controller = new AbortController();
  const it = bundle.stream("movie/shot01",{signal:controller.signal});
  assert.deepEqual(Buffer.from((await it.next()).value),data.subarray(0,block));
  controller.abort();
  await assert.rejects(it.next(),{name:"AbortError"});
  assert.equal(reads.length,5);
});
test("wrong key, truncated source, index damage and substituted block fail closed",async()=>{
  const bytes = await pack();
  assert.notDeepEqual(bytes,await pack());
  await assert.rejects(openBundle(randomBytes(32),memory(bytes)));
  await assert.rejects(openBundle(key,memory(bytes.subarray(1))));
  bytes[bytes.length-41] ^= 1;
  await assert.rejects(openBundle(key,memory(bytes)));
  bytes[bytes.length-41] ^= 1;
  const b = await openBundle(key,memory(bytes));
  bytes[0] ^= 1;
  await assert.rejects(b.stream("movie/shot01").next());
  assert.deepEqual(await concat(b.stream("movie/shot01",{from:2*block})),data.subarray(2*block));
});
test("exact HTTP ranges only, reject full body, short response or lying offset",async t=>{
  const bytes = await pack(), size = bytes.length;
  const source = httpBundle("https://cdn.example/level.assetbundle",size);
  let mode = "ok";
  t.mock.method(globalThis,"fetch",async (url,opts)=>{
    assert.equal(opts.redirect,"error");
    const [,a,b] = opts.headers.Range.match(/^bytes=(\d+)-(\d+)$/).map(Number);
    const end = mode==="short" ? b : b+1;
    return new Response(bytes.subarray(a,end),{status:mode==="full"?200:206,
      headers:{"content-range":"bytes "+(mode==="lie"?a+1:a)+"-"+b+"/"+size}});
  });
  const bundle = await openBundle(key,source);
  assert.deepEqual(await concat(bundle.stream("movie/shot01")),data);
  for (mode of ["lie","full","short"]) await assert.rejects(openBundle(key,source));
});

test("Wang encrypted snapshot is handed only to the matching trusted host",async()=>{
  const recipient = randomBytes(16), magic = Buffer.from("WANG.publisher.encrypted\0");
  const header = magic.length+57, wire = randomBytes(header+192);
  magic.copy(wire);
  wire[magic.length] = 1;
  recipient.copy(wire,magic.length+1);
  wire.writeUInt32LE(6,magic.length+17);
  wire.writeUInt32LE(192,header-4);
  const parts = [];
  await sealBundle(key,[{id:"game.wanglib",size:wire.length,stream:()=>[wire]}],async bytes=>parts.push(bytes));
  const b = await openBundle(key,memory(Buffer.concat(parts)));
  let calls = 0;
  const host = {recipient,epoch:6,openEncrypted(payload){
    calls++;
    assert.deepEqual(Buffer.from(payload),wire);
    throw Error("Rejected by publisher");
  }};
  await assert.rejects(b.openWang("game.wanglib",{...host,epoch:5}),/Unexpected Wang/);
  await assert.rejects(b.openWang("game.wanglib",{...host,recipient:randomBytes(16)}),/Unexpected Wang/);
  await assert.rejects(b.openWang("game.wanglib",{recipient,epoch:6}),/Missing trusted/);
  assert.equal(calls,0);
  await assert.rejects(b.openWang("game.wanglib",host),/Rejected by publisher/);
  assert.equal(calls,1);
});
