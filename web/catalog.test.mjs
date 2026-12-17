// Parser-only limits and negative cases. Signed worker + GPU cases run in verify-browser.mjs.
import assert from "node:assert/strict";
import test from "node:test";
import {parseCatalog} from "./bundle.mjs";

const limits = [3, 84 + 132 * 65536, 12 + 2048**2 * 4, 6291456];
const hash = n => n.toString(16).padStart(64,"0");
const header = "BPK2:10000:main";
const rows = [
  "A:tint:BE1:3:" + hash(1), "A:scene:BE2:216:" + hash(2), "P:base:scene,tint",
  "A:tile:BE3:16:" + hash(3), "P:shared:tile,scene", "P:quiet:shared,base",
  "A:audio:BE5:24:" + hash(5), "P:main:audio,quiet",
];
const text = [header,...rows].join("\n");
const parse = (input, selector) => parseCatalog(Buffer.from(input),limits,selector);
const deps = (input, selector) => parse(input,selector).dependencies.map(d => d.length);

test("interleaved diamond merges identical asset IDs in wire order", () => {
  assert.deepEqual(deps(text), [3,216,16,24]);
  assert.deepEqual(deps(text,"quiet"), [3,216,16]);
  for (const group of ["tile","shared","missing","Main"," quiet"])
    assert.throws(() => parse(text,group));
  const legacy = ["BPK1:10000",...[0,1,3,6].map(i => rows[i].split(":").slice(2).join(":"))].join("\n");
  assert.deepEqual(deps(legacy), [3,216,16,24]);
  assert.equal(parse(legacy).speed,0);
  assert.equal(parse(text).speed,0);
  assert.throws(() => parse(legacy,"main"));
  assert.throws(() => parse(legacy.padEnd(8193,"a")), /header/);
});

test("BPK3 requires game scope, canonical speed and a valid complete BPK2 graph", () => {
  const data=suffix=>Buffer.from(text.replace(header,"BPK3:10000:main"+suffix));
  const project=(bytes,selector)=>parseCatalog(bytes,limits,selector,"com.example.game");
  for (const speed of [1,2,3,4]) {
    const bytes=data(":"+speed);
    assert.throws(()=>parseCatalog(bytes,limits),/BPK3/);
    for (const selector of ["","quiet"])
      assert.deepEqual(project(bytes,selector),{...parse(text,selector),speed});
    assert.throws(()=>project(bytes,"missing"));
  }
  for (const suffix of ["",":",":0",":5",":01",":1.0",": 1",":3:4",":1\r",":+2",":２"])
    assert.throws(()=>project(data(suffix)),suffix);
  assert.throws(()=>project(Buffer.concat([data(":1"),Buffer.from("\nP:extra:missing")])));
});

test("BPK4 checks every particle field before dispatch; a legacy graph restores the baked emitter",()=>{
  const id="com.example.demo", enabled={hasParticles:true};
  const data=values=>Buffer.from(text.replace(header,"BPK4:10000:main:3:"+values.join(":")));
  const min=[0,0,1,1,1,1,-1000000,-1000000,-1000000,0];
  const max=[1,1,2147483646,4096,3600,3600,1000000,1000000,1000000,16777215];
  const read=(values,options=enabled)=>parseCatalog(data(values),limits,"quiet",id,options);
  assert.equal(parse(text).particles,null);
  assert.deepEqual(read(min,{}).particles,min);
  assert.deepEqual(read(max,{...enabled,sprites:true}),{...parse(text,"quiet"),speed:3,particles:max});
  assert.throws(()=>parseCatalog(data(min),limits),/BPK4/);
  assert.throws(()=>read(max,{}),/support/);
  assert.throws(()=>read(min,{...enabled,sprites:true}),/Canvas/);
  for (const values of [min.slice(1),[...max,0]]) assert.throws(()=>read(values),/header/);
  for (let i=0;i<10;i++) {
    for (const bad of [min[i]-1,max[i]+1,"-0","01","-01","1e0"," 1","+1","1.0","", "4294967297"])
      assert.throws(()=>read(min.with(i,bad)),/particle field/);
  }
});

test("strict header, ASCII only and no optional whitespace or BOM", () => {
  for (const h of ["BPK2:0001:main","BPK2:10001:main","BPK2:-1:main","BPK2:1e3:main","BPK2:10:",
    "BPK2:0:main:","BPK2:1:main\r","BPK2:0:base","BPK2:9999:tint","BPK2:2:absent","BPK3:1:main"])
    assert.throws(() => parse(text.replace(header,h),"quiet"),h);
  for (const bad of ["\ufeff"+text,text+"\n",text.replace("\n","\n\n"),text.replaceAll("\n","\r\n"),text+" "])
    assert.throws(() => parse(bad));
  assert.equal(parse(text.replace("10000","0")).rollout,0);
});

test("validate even unreachable components, chunk lists, kind conflicts and all names", () => {
  for (const row of [
    "A:quiet:BE1:3:"+hash(1), "P:scene:base", "P:main:base", "P:empty:", "P:x:x", "P:x:base,base",
    "P:x:unknown", "P:x:main:extra", "P:x:main,", "P:x:next\nP:next:quiet", "P:x:quiet\nP:y:x,y",
    "A:x:BE1:3:"+hash(1)+"\nP:ambiguous:x,quiet", "A:x:BE4:3:"+hash(1), "B:x:quiet",
    "A:x:BE1:03:"+hash(1), "A:x:BE1:4:"+hash(1), "A:x:BE2:217:"+hash(2), "A:x:BE2:84:"+hash(2),
    "A:x:BE3:15:"+hash(3), "A:x:BE5:20:"+hash(5), "A:x:BE5:25:"+hash(5),
    "A:x:BE3:16:"+hash(1), "A:x:BE2:216:"+hash(2)+",", "A:x:BE3:16:"+hash(3)+":extra",
    "A:x:BE1:3:"+"F".repeat(64), "A:x:BE1:3:../../../bad",
    ...["","00","-a","A","_a","a.z","é","a".repeat(33)].map(id => "P:"+id+":quiet"),
  ]) assert.throws(() => parse(text+"\n"+row,"quiet"),row);
  for (const i of [1,2,3]) {
    const size = limits[i] + (i === 1 ? 132 : 4);
    const chunks = Array(Math.ceil(size/262144)).fill(hash(9));
    assert.throws(() => parse(text+"\nA:x:BE"+[1,2,3,5][i]+":"+size+":"+chunks.join(",")),/dependency/);
  }
  const shared = "A:x:BE3:524288:"+hash(9)+","+hash(9);
  assert.deepEqual(deps(text+"\n"+shared),[3,216,16,24]);
  assert.throws(() => parse(text+"\n"+shared.replace("524288","524284")),/lengths/);
});

test("no recursive expansion at 512 nodes; edges limited to 32", () => {
  const extras = Array.from({length:512-rows.length},(_,i) =>
    "P:p"+i+":"+(i < 2 ? "main" : "p"+(i-1)+",p"+(i-2)));
  const full = [text,...extras].join("\n");
  assert.deepEqual(deps(full,"p503"),[3,216,16,24]);
  assert.throws(() => parse(full+"\nP:extra:main"));
  const join = n => [text,...extras.slice(0,33),"P:joined:"+Array.from({length:n},(_,i)=>"p"+i).join(",")].join("\n");
  assert.deepEqual(deps(join(32),"joined"),[3,216,16,24]);
  assert.throws(() => parse(join(33)),/references/);
});

test("exact byte ceiling without spreading a large array into the JS call stack", () => {
  const maxRow = ":BE3:16777216:"+Array(64).fill(hash(11)).join(",");
  let body = text;
  for (let i=0; 262144-body.length > 4400; ++i) body += "\nA:unused"+i+maxRow;
  for (let i=0; 262144-body.length > 41; ++i) body += "\nP:q"+i+":quiet";
  body += "\nP:"+"z".repeat(262144-body.length-9)+":quiet";
  assert.equal(body.length,262144);
  assert.deepEqual(deps(body), [3,216,16,24]);
  assert.throws(() => parse(body+"a"),/catalog size/);
});
