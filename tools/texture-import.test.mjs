import assert from 'node:assert/strict';
import test from 'node:test';
import { execFileSync } from 'node:child_process';
import { crc32, deflateSync } from 'node:zlib';
import { cookTexture, fromPalette, fromPng } from './texture-import.mjs';
import { mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync, readdirSync, unlinkSync, rmdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), 'be-layers-'));
  t.after(() => {
    for (const file of readdirSync(dir)) unlinkSync(join(dir,file));
    rmdirSync(dir);
  });
  const put = (name, obj) => {
    const path = join(dir, name);
    writeFileSync(path, Buffer.isBuffer(obj) ? obj : JSON.stringify(obj));
    return path;
  };
  const set = layers => put('array.json',{format:'be.layers/1',layers});
  return {put,set};
}

test('BTX2 mixes PNG and palette, preserves RGBA and tracks both dependencies', t => {
  const {put,set} = fixture(t);
  const a = put('a.json',{format:'be.texture/1',palette:{a:'112233ff',b:'ffddee77'},rows:['ab']});
  const b = put('b.png',png(Buffer.from([0,1,2,3,7,4,5,6,9])));
  const deps = new Set();
  const bytes = cookTexture(set([{id:1,source:'a.json'},{id:2,source:'b.png'}]), deps);
  assert.deepEqual([...deps], [a,b]);
  assert.equal(bytes.toString('hex'),'425458320200010002000000112233ffffddee770102030704050609');
  const layers = Array.from({length:64},(_,i)=>({id:i+1,source:'a.json'}));
  const max = cookTexture(set(layers));
  assert.equal(max.length, 12+64*8);
  assert.equal(max.readUInt32LE(8), 64);
  assert.deepEqual(max.subarray(-8),bytes.subarray(12,20));
});

test('reject unsafe paths, nested arrays, mixed sizes, bad slots and over-budget sets', t => {
  const {put,set} = fixture(t);
  const one = {id:1,source:'a.json'}, two = {id:2,source:'a.json'};
  put('a.json',{format:'be.texture/1',palette:{x:'00000000'},rows:['x']});
  put('b.json',{format:'be.texture/1',palette:{x:'00000000'},rows:['xx']});
  put('huge.png',png(Buffer.alloc(2048*(1+2048*4)),{w:2048,h:2048}));
  for (const rows of [[],[one],[two,one],[one,one],[one,{...two,extra:1}],Array(65).fill(one)]) {
    assert.throws(()=>cookTexture(set(rows)));
  }
  for (const source of ['b.json','array.json','../a.json','C:/evil.json','bad\\a.json','a.json:ads','/a.json','guid:not-a-guid']) {
    assert.throws(()=>cookTexture(set([one,{id:2,source}])));
  }
  assert.throws(()=>cookTexture(set([{id:1,source:'huge.png'},two])), /exceeds/);
});

test('GUID layers resolve through sidecars and survive manual moves', t => {
  const dir = mkdtempSync(join(tmpdir(), 'be-guid-layers-'));
  t.after(() => rmSync(dir, {recursive:true, force:true}));
  const write = (rel, value) => {
    const full = join(dir, rel);
    mkdirSync(dirname(full), {recursive:true});
    writeFileSync(full, Buffer.isBuffer(value) ? value : typeof value === 'string' ? value : JSON.stringify(value));
    return full;
  };
  const guidA = '11111111111141118111111111111111';
  const guidB = '22222222222242228222222222222222';
  const a = write('a.json', {format:'be.texture/1', palette:{a:'112233ff', b:'ffddee77'}, rows:['ab']});
  const b = write('b.png', png(Buffer.from([0,1,2,3,7,4,5,6,9])));
  write('a.json.meta', {format:'be.asset/1', guid:guidA});
  write('b.png.meta', {format:'be.asset/1', guid:guidB});
  const layers = write('layers.json', {format:'be.layers/1', layers:[
    {id:1, source:'guid:' + guidA},
    {id:2, source:'guid:' + guidB},
  ]});
  const expected = '425458320200010002000000112233ffffddee770102030704050609';
  const deps = new Set();
  assert.equal(cookTexture(layers, deps).toString('hex'), expected);
  assert.deepEqual([...deps], [a,b]);
  const moved = write('moved/c.png', png(Buffer.from([0,1,2,3,7,4,5,6,9])));
  renameSync(b, moved);
  renameSync(join(dir, 'b.png.meta'), join(dir, 'moved/c.png.meta'));
  const movedDeps = new Set();
  assert.equal(cookTexture(layers, movedDeps).toString('hex'), expected);
  assert.deepEqual([...movedDeps], [a,moved]);
  const bad = (sources, pattern) => {
    const file = write('bad.json', {format:'be.layers/1', layers:sources});
    assert.throws(() => cookTexture(file), pattern);
  };
  bad([{id:1,source:'guid:' + guidA},{id:2,source:'guid:33333333333343338333333333333333'}], /Unknown layer asset GUID/);
  bad([{id:1,source:'guid:' + guidA},{id:2,source:'guid:bad'}], /Invalid layer GUID reference/);
  write('duplicate.json.meta', {format:'be.asset/1', guid:guidB});
  bad([{id:1,source:'guid:' + guidA},{id:2,source:'guid:' + guidB}], /Duplicate asset GUID/);
  unlinkSync(join(dir, 'duplicate.json.meta'));
  write('a.json.meta', {format:'be.asset/2', guid:guidA});
  bad([{id:1,source:'guid:' + guidA},{id:2,source:'guid:' + guidB}], /Invalid asset metadata/);
});

function chunk(name, data) {
  const out = Buffer.alloc(12 + data.length);
  out.writeUInt32BE(data.length);
  out.write(name,4);
  data.copy(out,8);
  out.writeUInt32BE(crc32(out.subarray(4,-4)),out.length-4);
  return out;
}
function png(rows, {w=2, h=1, mode=6, extra=[], compressed=deflateSync(rows)}={}) {
  const ihdr = Buffer.from([0,0,0,0, 0,0,0,0, 8,mode,0,0,0]);
  ihdr.writeUInt32BE(w);
  ihdr.writeUInt32BE(h,4);
  return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',ihdr),...extra,
    chunk('IDAT',compressed.subarray(0,3)),chunk('IDAT',compressed.subarray(3)),chunk('IEND',Buffer.alloc(0))]);
}

test('palette, RGB and RGBA have identical BTX1 layout and channel order', () => {
  const expected = '425458310200000001000000ff0080ff004090ff';
  const pal = {format:'be.texture/1', palette:{a:'ff0080ff', b:'004090FF'},rows:['ab']};
  assert.equal(fromPalette(pal).toString('hex'), expected);
  assert.equal(fromPng(png(Buffer.from([0,255,0,128,0,64,144]),{mode:2})).toString('hex'), expected);
  assert.equal(fromPng(png(Buffer.from([0,255,0,128,255,0,64,144,255]))).toString('hex'), expected);
  for(const rows of [[],['ab','a'], ['a?'], ['a'.repeat(2049)]]) assert.throws(() => fromPalette({...pal,rows}));
  assert.throws(() => fromPalette({...pal, typo:0}));
  assert.throws(() => fromPalette({...pal,palette:{a:'ffffff',b:'004090ff'}}));
});

test('five PNG filters with wrapped deltas, split IDAT, transparent pixels and row order', () => {
  const rows = Buffer.from([
    0, 2,4,6,8,      64,70,80,90,
    1, 3,4,5,6,      255,1,2,3,
    2, 1,2,3,4,      255,1,2,3,
    3, 1,1,1,1,      0,1,2,3,
    4, 0,0,0,0,      255,255,255,255
  ]);
  assert.deepEqual(fromPng(png(rows, {h:5})).subarray(12),Buffer.from([
    2,4,6,8,64,70,80,90,
    3,4,5,6,2,5,7,9,
    4,6,8,10,1,6,9,12,
    3,4,5,6,2,6,9,12,
    3,4,5,6,1,5,8,11
  ]));
});

test('reject malformed dimensions, alpha metadata, animation, invalid stream, CRC and trailing input', () => {
  const data = Buffer.alloc(9);
  const good = png(data);
  const crc = Buffer.from(good);
  crc[30] ^= 0xff;
  for (const input of [crc, good.subarray(0,-1), Buffer.concat([good, Buffer.alloc(1)]),
    png(data,{mode:3}), png(data,{w:0}), png(data,{h:2049}), png(Buffer.alloc(9,5)),
    png(Buffer.alloc(8)), png(Buffer.alloc(10000)), png(data,{extra:[chunk('tRNS', Buffer.alloc(6))]}),
    png(data,{extra:[chunk('acTL',Buffer.alloc(8))]}),
    png(data,{compressed:Buffer.concat([deflateSync(data),Buffer.alloc(3)])})]) {
    assert.throws(() => fromPng(input));
  }
});

test('2048 squared exact maximum and color bytes survive the entire upload payload', () => {
  const size = 2048;
  const data = Buffer.alloc((1+size*4)*size);
  data[1] = 255;
  data[data.length-1] = 101;
  const payload = fromPng(png(data,{w:size,h:size}));
  assert.equal(payload.length, 16777228);
  assert.equal(payload[12], 255);
  assert.equal(payload.at(-1), 101);
});

test('CLI --cache is content addressed, platform independent and invalidates on layer edits', t => {
  const dir = mkdtempSync(join(tmpdir(), 'be-texture-cache-'));
  t.after(() => rmSync(dir, {recursive:true, force:true}));
  const cli = fileURLToPath(new URL('./texture-import.mjs', import.meta.url));
  const put = (name, obj) => {
    const file = join(dir, name);
    writeFileSync(file, JSON.stringify(obj));
    return file;
  };
  const layerA = put('a.json', {format:'be.texture/1', palette:{a:'112233ff'}, rows:['aa']});
  const layerB = put('b.json', {format:'be.texture/1', palette:{b:'ffddee77'}, rows:['bb']});
  const array = put('layers.json', {format:'be.layers/1', layers:[{id:1,source:'a.json'},{id:2,source:'b.json'}]});
  const cache = join(dir, 'cache');
  const run = (out) => execFileSync(process.execPath, [cli, array, join(dir, out), '--deps', '--cache', cache], {encoding:'utf8'});
  assert.deepEqual(JSON.parse(run('one.betex')), [layerA, layerB]);
  const entries = () => readdirSync(cache).filter(n => n.endsWith('.betex'));
  assert.equal(entries().length, 1);
  // Same content from another directory and output path hits the same entry.
  const copy = mkdtempSync(join(tmpdir(), 'be-texture-cache-copy-'));
  t.after(() => rmSync(copy, {recursive:true, force:true}));
  for (const name of ['a.json','b.json','layers.json']) writeFileSync(join(copy, name), readFileSync(join(dir, name)));
  const hit = JSON.parse(execFileSync(process.execPath, [cli, join(copy, 'layers.json'), join(copy, 'out.betex'), '--deps', '--cache', cache], {encoding:'utf8'}));
  assert.deepEqual(hit, [join(copy, 'a.json'), join(copy, 'b.json')]);
  assert.equal(entries().length, 1);
  assert.deepEqual(readFileSync(join(dir, 'one.betex')), readFileSync(join(copy, 'out.betex')));
  // Editing one layer changes the key and cooks fresh bytes.
  writeFileSync(layerB, JSON.stringify({format:'be.texture/1', palette:{b:'00ff0077'}, rows:['bb']}));
  run('two.betex');
  assert.equal(entries().length, 2);
  assert.notDeepEqual(readFileSync(join(dir, 'one.betex')), readFileSync(join(dir, 'two.betex')));
});
