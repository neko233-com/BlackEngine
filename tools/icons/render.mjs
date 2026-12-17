import {Resvg} from '@resvg/resvg-js';
import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {crc32,deflateSync} from 'node:zlib';

const [dir] = process.argv.slice(2);
const svg = readFileSync(join(dir,'source.svg'));
const hash = data => createHash('sha256').update(data).digest('hex');
const manifest = {format:'be.icons/1',source:hash(svg),files:{}};
function save(name,data){
  writeFileSync(join(dir,name),data,{flag:'wx'});
  manifest.files[name]=hash(data);
}
function chunk(type,data){
  const out=Buffer.alloc(12+data.length);
  out.writeUInt32BE(data.length);
  out.write(type,4);
  data.copy(out,8);
  out.writeUInt32BE(crc32(out.subarray(4,-4)),out.length-4);
  return out;
}
// Apple App Store icons must not carry an alpha channel, even if fully opaque.
function rgb1024(rgba){
  const header=Buffer.alloc(13);
  header.writeUInt32BE(1024);
  header.writeUInt32BE(1024,4);
  header[8]=8; header[9]=2;
  const rows=Buffer.alloc(1024*3073);
  for(let y=0,p=0;y<1024;y++){
    let i=y*3073+1;
    for(let x=0;x<1024;x++,p+=4){
      rows[i++]=rgba[p];rows[i++]=rgba[p+1];rows[i++]=rgba[p+2];
    }
  }
  return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',header),
    chunk('IDAT',deflateSync(rows)),chunk('IEND',Buffer.alloc(0))]);
}
const images=[];
function render(size,background){
  const resvg=new Resvg(svg,{font:{loadSystemFonts:false},background,fitTo:{mode:'width',value:size}});
  if(resvg.width!==resvg.height || resvg.width<=0) throw Error('Expected a square SVG');
  const img=resvg.render();
  if(img.width!==size || img.height!==size) throw Error('Incorrect icon dimensions');
  return img;
}
for(const size of [16,24,32,48,64,72,96,128,144,192,256,512,1024]){
  const img=render(size);
  if(!img.pixels.some((v,i)=>i%4===3 && v>0))throw Error('Empty icon');
  const data=img.asPng();
  save('icon-'+size+'.png',data);
  if(size<=256) images.push({size,data});
}
save('apple-1024.png',rgb1024(render(1024,'#080918').pixels));
const header=Buffer.alloc(6+16*images.length);
header.writeUInt16LE(1,2);
header.writeUInt16LE(images.length,4);
let offset=header.length;
images.forEach(({size,data},i)=>{
  const p=6+16*i;
  header[p]=header[p+1]=size&255;
  header.writeUInt16LE(1,p+4);
  header.writeUInt16LE(32,p+6);
  header.writeUInt32LE(data.length,p+8);
  header.writeUInt32LE(offset,p+12);
  offset+=data.length;
});
save('app.ico',Buffer.concat([header,...images.map(x=>x.data)]));
writeFileSync(join(dir,'icons.json'),JSON.stringify(manifest,null,2)+'\n',{flag:'wx'});
