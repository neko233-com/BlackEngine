import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { cook } from './audio-import.mjs';

const mono = Buffer.from('524946462600000057415645666D7420100000000100010080BB0000007701000200100064617461020000000080','hex');
const stereo = Buffer.from('524946462800000057415645666D7420100000000100020080BB000000EE02000400100064617461040000000080FF7F','hex');
function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), 'be-sound-'));
  t.after(() => rmSync(dir, {recursive:true,force:true}));
  const json = join(dir,'bank.json');
  const wav = join(dir,'cue.wav');
  const bank = (clips, props = {}) => {
    writeFileSync(json, JSON.stringify({format:'be.audio/1', clips, ...props}));
    return cook(json);
  };
  return {dir,wav,bank};
}
test('signed extrema survive; mono duplicates, stereo retains channels', t => {
  const {wav,bank} = fixture(t);
  writeFileSync(wav,mono);
  assert.equal(cook(wav).toString('hex'),'42414b3180bb000001000000010000000100000000800080');
  writeFileSync(wav,stereo);
  assert.equal(cook(wav).toString('hex'),'42414b3180bb00000100000001000000010000000080ff7f');
  assert.deepEqual(cook(wav),bank([{id:1,wav:'cue.wav'}]));
});
test('stable ids, tone envelope, bounded volume, deterministic frames', t => {
  const {bank} = fixture(t);
  const clips = [{id:1,tones:[[1000,10,4000]]},{id:65535,tones:[[800,1,0]]}];
  const b = bank(clips);
  assert.deepEqual(b,bank(clips));
  assert.equal(b.length,28+4*528);
  assert.equal(b.readUInt32LE(16),480);
  assert.equal(b.readUInt32LE(20+480*4),65535);
  assert.equal(b.readInt16LE(20),0);
  assert.equal(b.readInt16LE(20+479*4),0);
  const samples = Array.from({length:480}, (_,i) => b.readInt16LE(20+4*i));
  assert.ok(Math.max(...samples) > 3500 && Math.max(...samples) <= 4000);
  assert.ok(Math.min(...samples) < -3500 && Math.min(...samples) >= -4000);
});
test('reject malformed WAV headers, chunks and data', t => {
  const {wav} = fixture(t);
  for (const i of [0,4,8,12,16,20,22,24,28,32,34,36,40]) {
    const b = Buffer.from(mono);
    b[i] ^= 0x80;
    writeFileSync(wav,b);
    assert.throws(() => cook(wav));
  }
  for (const b of [mono.subarray(0,45),Buffer.concat([mono,mono.subarray(36)])]) {
    b.writeUInt32LE(b.length-8,4);
    writeFileSync(wav,b);
    assert.throws(() => cook(wav));
  }
});
test('reject invalid authoring and oversized banks', t => {
  const {bank,wav} = fixture(t);
  writeFileSync(wav,mono);
  const c = {id:1,tones:[[400,10,1024]]};
  for (const clips of [[], [c,c], [{...c,id:2}], [c,{...c,id:65536}], [{...c,unknown:1}],
    [{...c,wav:'cue.wav'}], [{id:1}], [{id:1,wav:'../cue.wav'}], [{id:1,wav:'C:/cue.wav'}],
    [{id:1,wav:'cue.wav:stream'}], [{id:1,wav:'sub/../cue.wav'}],
    Array.from({length:65},(_,i)=>({...c,id:i+1})),
    Array.from({length:4},(_,i)=>({id:i+1,tones:[[1000,10000,100]]}))]) {
    assert.throws(() => bank(clips));
  }
  for (const tone of [[0,1,1],[300,0,1],[300,1,32768],[300,10001,1],[300,1.5,1]]) {
    assert.throws(() => bank([{id:1,tones:[tone]}]));
  }
  assert.throws(() => bank([c],{format:'wrong'}));
});
test('reject linked WAV directory', t => {
  const {bank,dir} = fixture(t);
  mkdirSync(join(dir,'pcm'));
  writeFileSync(join(dir,'pcm','tap.wav'),mono);
  symlinkSync(join(dir,'pcm'),join(dir,'link'),process.platform==='win32'?'junction':'dir');
  assert.throws(() => bank([{id:1,wav:'link/tap.wav'}]),/links/);
});
