import assert from 'node:assert/strict';
import { existsSync, readFileSync, writeFileSync, statSync, mkdirSync, readdirSync, symlinkSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import psd from 'ag-psd';
import pngjs from 'pngjs';
import { importPsd, parsePsd } from './index.mjs';

const dir = process.argv[2];
assert.ok(dir && !existsSync(dir), 'Expected an unused test directory');
mkdirSync(dir,{ recursive:true });
const source = join(dir,'图层 测试.psd'), dest = join(dir,'output');
const manifest = join(dest,'prefab.bepsd');
const png = path => pngjs.PNG.sync.read(readFileSync(join(dest,path)));
const mtime = path => statSync(path,{bigint:true}).mtimeNs;
const makeImage = (width,height,color) => ({
  width,height,data: new Uint8ClampedArray(Array(width*height).fill(color).flat())
});
function fixture(red = 250, overlay = {}, group = {}) {
  return psd.writePsdBuffer({
    width: 64, height: 48,
    children: [
      { id:7, name:'底板', left:-3, top:8, imageData:makeImage(24,20,[25,30,40,255]) },
      { id:21, name:'面板', hidden:true, ...group, children:[
        { id:55, name:'按钮 1', top:12, left:8, opacity:0.5, imageData:makeImage(12,10,[red,60,120,200]), ...overlay }
      ]}
    ]
  },{noBackground:true});
}

// Also exercise an independent uncompressed PSD not produced by ag-psd.
function rawPsd() {
  const joinParts = (...parts) => Buffer.concat(parts.map(p => Buffer.isBuffer(p) ? p : Buffer.from(p,'latin1')));
  const u16 = n => { const v=Buffer.alloc(2); v.writeUInt16BE(n); return v; };
  const u32 = n => { const v=Buffer.alloc(4); v.writeUInt32BE(n); return v; };
  const section = data => joinParts(u32(data.length),data);
  const extra = joinParts(u32(0),u32(0),'\x03RGB');
  const record = joinParts(u32(0),u32(0),u32(1),u32(2),u16(3),
    u16(0),u32(4),u16(1),u32(4),u16(2),u32(4),'8BIMnorm','\xff\0\0\0',section(extra));
  const layer = joinParts(u16(1),record,u16(0),'\xff\0',u16(0),'\0\xff',u16(0),'\0\0');
  return joinParts('8BPS',u16(1),Buffer.alloc(6),u16(3),u32(1),u32(2),u16(8),u16(3),
    u32(0),u32(0),section(joinParts(section(layer),u32(0))),u16(0),'\xff\0\0\xff\0\0');
}

const rawFile = join(dir,'raw.psd');
writeFileSync(rawFile,rawPsd());
const raw = parsePsd(readFileSync(rawFile));
assert.ok(raw.layers[0].id > 4294967295);
assert.equal(parsePsd(rawPsd()).layers[0].id,raw.layers[0].id);
assert.deepEqual([...pngjs.PNG.sync.read([...raw.textures.values()][0]).data],[255,0,0,255,0,255,0,255]);

const base = fixture();
writeFileSync(source,base);
const result = importPsd(source,dest);
const view = parsePsd(base);
assert.deepEqual(view.layers.map(l => [l.name,l.id,l.parent,l.x,l.y,l.width,l.height,l.visible]),[
  ['底板',7,0,-3,8,24,20,true],['面板',21,0,8,12,12,10,false],['按钮 1',55,21,8,12,12,10,true]]);
assert.equal(view.prefab,readFileSync(manifest,'utf8'));
assert.equal(result.written,2);
assert.deepEqual([...png(view.layers[2].asset).data.subarray(0,4)],[250,60,120,100]);
const oldImage = join(dest,view.layers[0].asset);
const before = [mtime(manifest),mtime(oldImage)];
assert.deepEqual(importPsd(source,dest),{ ...result,written:0,reused:2,changed:false });
assert.deepEqual([mtime(manifest),mtime(oldImage)],before);

const next = fixture(72,{name:'按钮 改'});
writeFileSync(source,next);
assert.deepEqual(importPsd(source,dest),{...result,written:1,reused:1});
const updated = parsePsd(next);
assert.equal(updated.layers[2].id,55);
assert.equal(mtime(oldImage),before[1]);
assert.equal(readdirSync(join(dest,'layers')).length,3);
assert.deepEqual([...png(updated.layers[2].asset).data.subarray(0,4)],[72,60,120,100]);
assert.deepEqual([...png(view.layers[2].asset).data.subarray(0,4)],[250,60,120,100]);
const committed = readFileSync(manifest);
let bad = 0;
const mutate = (offset,value) => { const out = Buffer.from(next); out[offset]=value; return out; };
for (const damaged of [
  Buffer.from('not a PSD'), mutate(0,0), mutate(5,2), mutate(23,16), mutate(25,4),
  mutate(18,255), mutate(26,255), next.subarray(0,100), next.subarray(0,-1),
  Buffer.concat([next,Buffer.from([1])]), fixture(2,{blendMode:'multiply'}), fixture(2,{clipping:true}),
  fixture(2,{}, {opacity:0.4}), fixture(2,{name:'bad\tname'})
]) {
  writeFileSync(source,damaged);
  assert.throws(() => importPsd(source,dest),Error,'accepted damaged PSD '+bad);
  assert.deepEqual(readFileSync(manifest),committed);
  bad++;
}
writeFileSync(source,next);
const collision = join(dir,'collision');
mkdirSync(collision);
writeFileSync(join(collision,'prefab.bepsd'),'unrelated');
assert.throws(() => importPsd(source,collision),/unrelated/);
assert.equal(readFileSync(join(collision,'prefab.bepsd'),'utf8'),'unrelated');
writeFileSync(join(collision,'.psd-import.lock'),'busy');
assert.throws(() => importPsd(source,collision),/EEXIST/);
const linked = join(dir,'linked');
symlinkSync('output',linked,process.platform === 'win32' ? 'junction' : 'dir');
try {
  assert.throws(() => importPsd(source,linked),/linked path/);
} finally { unlinkSync(linked); }
const current = join(dest, updated.layers[2].asset);
writeFileSync(current,'corrupt');
assert.deepEqual(importPsd(source,dest),{ ...result,written:1,reused:1,changed:false });
assert.deepEqual(readFileSync(current),updated.textures.get(updated.layers[2].asset));
assert.deepEqual(readFileSync(manifest),committed);
console.log('PSD raw + RLE, cache repair, PNG pixels, hierarchy, incremental 2+0+1, protected destination, lock and '+bad+' rejected revisions passed');
