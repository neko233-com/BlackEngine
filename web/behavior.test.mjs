import test from "node:test";
import assert from "node:assert/strict";
import {Behavior, MAGIC, readBehavior, step} from "./behavior.mjs";
import {decodeScene} from "./geometry.mjs";

const cursor = (id,age=0,phase=0) => (id*65536+age)*360+phase;
const row = [10,20,30,0,0,1,-1,0];
const standard = [row,[20,10,30,0,0,0,0x34d399,350],[30,10,20,120,10,-3,0xfbbf24,1000]];
function scene(rows=standard,key=27,initial=10) {
  const data = new Float32Array(120+33);
  data.set([MAGIC,key,initial,...rows.flat()],21);
  return data;
}
function machine(rows) {
  const m = new Behavior();
  m.activate(readBehavior(scene(rows)));
  return m;
}

test("strict BE2 behavior table and ranges", () => {
  for (const [index,bad] of [[22,0],[22,65536],[23,0],[23,99],[24,-1],[25,31],[26,1],[27,1],[28,20],
    [29,-31],[29,31],[29,NaN],[30,Infinity],[30,-2],[30,16777216],[31,-10001],[31,10001],
    [32,10],[32,9],[32,65536],[43,65536],[43,-1],[44,99],[47,0.5],[49,10],[56,40],[119,-1]]) {
    const data = scene();
    data[index] = bad;
    assert.throws(()=>decodeScene(new Uint8Array(data.buffer)),/behavior/);
  }
  const raw = new Uint8Array(scene().buffer);
  for (const n of [216,480,484,raw.length-1]) assert.throws(()=>decodeScene(raw.slice(0,n)));
  assert.throws(()=>decodeScene(new Uint8Array(scene([]).buffer)), /initial/);
  const max = new Uint8Array(8650836);
  max.set(raw);
  assert.equal(decodeScene(max).length,120+33*65533);
  assert.throws(()=>decodeScene(new Uint8Array(max.length+132)), /length/);
  const full = Array.from({length:12},(_,i)=>[65524+i,65535,65524,65535,65535,-30,16777215,-10000]);
  assert.equal(readBehavior(scene(full,65535,65535)).rows.size,12);
});

test("events preserve phase, zero target is inert, self transitions restart the timeout", () => {
  const m = machine([[10,10,0,0,0,-30,-1,0]]);
  m.advance(50);
  assert.equal(m.cursor,cursor(10,3,270));
  m.input(2);
  assert.equal(m.cursor,cursor(10,3,270));
  m.input(1);
  assert.equal(m.cursor,cursor(10,0,270));
  const spin = machine();
  spin.advance(1000);
  spin.input(1);
  assert.equal(spin.cursor,cursor(20,0,60));
  spin.input(2);
  spin.advance(1999);
  assert.equal(spin.cursor,cursor(30,119,63));
  spin.advance(1);
  assert.equal(spin.cursor,cursor(10,0,60));
});

test("packed high state, first timeout, saturating age and 240 tick foreground cap", () => {
  const packed = step(cursor(65535,65534,359),240,0,{after:65535,next:1,speed:30});
  assert.equal(packed,cursor(1,0,29)*256+239);
  assert.equal(step(cursor(65535,65534,359),240,0,{after:0,next:0,speed:30}),cursor(65535,65535,359)*256);
  const m = machine();
  m.advance(1);
  m.advance(10016);
  assert.equal(m.cursor,cursor(10,240,240));
  assert.equal(m.carry,60);
  m.advance(-1);
  m.advance(15);
  assert.equal(m.cursor,cursor(10,240,240));
  m.advance(1);
  assert.equal(m.cursor,cursor(10,241,241));
});

test("successive deadlines agree with a one-tick reference", () => {
  const rows = [[10,0,0,7,20,-13,-1,0],[20,0,0,4,30,30,-1,0],[30,0,0,1,10,1,-1,0]];
  const m = machine(rows);
  let id=10,age=0,phase=0;
  for (let i=0;i<240;i++) {
    const r = rows.find(([state])=>state===id);
    phase = (phase+r[5]+360)%360;
    if (++age===r[3]) { age=0; id=r[4]; }
  }
  m.advance(4000);
  assert.equal(m.cursor,cursor(id,age,phase));
});

test("same packed vectors as tests/player_behavior.test.wang", () => {
  const timed = {after:120,next:10,speed:-3};
  const a = cursor(30,0,37);
  assert.equal(step(a,119,0,timed),cursor(30,119,40)*256);
  assert.equal(step(a,120,0,timed),cursor(10,0,37)*256);
  assert.equal(step(a,137,0,timed),cursor(10,0,37)*256+17);
  const late = cursor(30,121,1);
  const short = {...timed,after:70};
  assert.equal(step(late,0,0,short),late*256);
  assert.equal(step(late,240,0,short),cursor(10,0,358)*256+239);
  const high = cursor(65535,65535,359);
  assert.equal(step(high,240,0,{after:0,speed:30}),395824185999104);
  assert.equal(step(high,240,0,{after:65535,next:1,speed:-30}),cursor(1,0,329)*256+239);
  const m = new Behavior();
  m.activate(readBehavior(scene([[8,0,0,7,9,17,-1,0],[9,0,0,3,8,-9,-1,0]],27,8)));
  m.cursor = cursor(8,0,59);
  m.advance(4000);
  assert.equal(m.cursor,cursor(8,0,107));
});

test("migration preserves cursor until next tick; missing, cold and different keys reset", () => {
  const m = machine();
  m.advance(100);
  m.input(2);
  m.advance(500);
  const saved = cursor(30,30,276);
  assert.equal(m.cursor,saved);
  const short = scene(standard,27,20);
  short[43] = 10;
  assert(m.activate(readBehavior(short)));
  assert.equal(m.cursor,saved);
  m.advance(17);
  assert.equal(m.cursor,cursor(10,0,273));
  assert(!m.activate(readBehavior(short),true));
  assert.equal(m.cursor,cursor(20));
  assert(!m.activate(readBehavior(scene([[10,0,0,0,0,0,-1,0]]))));
  assert.equal(m.cursor,cursor(10));
  assert(!m.activate(readBehavior(scene(standard,28,30))));
  assert.equal(m.cursor,cursor(30));
  m.activate(null);
  assert.equal(m.cursor,0);
});
