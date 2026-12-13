import {readFileSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {strict as assert} from 'node:assert';
import {fromPng} from '../texture-import.mjs';

const read = name => readFileSync(join(process.argv[2],name));
const check = JSON.parse(read('icons.json'));
const hash = data => createHash('sha256').update(data).digest('hex');
assert.equal(check.format,'be.icons/1');
const sizes = [16,24,32,48,64,72,96,128,144,192,256,512,1024];
for(const size of sizes.concat('apple')){
  const apple=size==='apple';
  const name=apple?'apple-1024.png':'icon-'+size+'.png';
  const bytes=read(name);
  assert.equal(check.files[name],hash(bytes));
  const img=fromPng(bytes);
  if(apple) assert.equal(bytes[25],2);
  for(const offset of [4,8])assert.equal(img.readUInt32LE(offset),apple?1024:size);
  assert(img.subarray(12).some((v,i)=> i%4===3 && v));
}
const ico=read('app.ico');
assert.equal(check.files['app.ico'],hash(ico));
assert.equal(ico.readUInt32LE(),65536);
const layers=sizes.filter(size=>size<=256);
assert.equal(ico.readUInt16LE(4),layers.length);
let offset=6+16*layers.length;
for(const [i,size] of layers.entries()){
  const header=6+i*16;
  const png=read('icon-'+size+'.png');
  assert.equal(ico[header],size&255);
  assert.equal(ico[header+1],size&255);
  assert.equal(ico.readUInt16LE(header+4),1);
  assert.equal(ico.readUInt16LE(header+6),32);
  assert.equal(ico.readUInt32LE(header+8),png.length);
  assert.equal(ico.readUInt32LE(header+12),offset);
  assert(ico.subarray(offset,offset+png.length).equals(png));
  offset+=png.length;
}
assert.equal(ico.length,offset);
console.log('Verified 13 PNG sizes + Apple RGB and 11 ICO layers:', hash(ico));
