// Offline mesh-space GLB importer. No source JSON, indices or file names reach the player.
import {readFileSync, writeFileSync, lstatSync} from 'node:fs';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';

const be2Limit = 8650836;
function check(ok, msg) { if (!ok) throw Error('GLB: '+msg); }
function uint(n, max = 33554432) {
  check(Number.isSafeInteger(n) && n>=0 && n<=max, 'invalid integer');
  return n;
}
function list(a, max=65536) {
  check(Array.isArray(a) && a.length>0 && a.length<=max, 'invalid array');
  return a;
}
function item(a, id) {
  const value=list(a)[uint(id,a.length-1)];
  check(value && typeof value==='object' && !Array.isArray(value),'invalid object');
  return value;
}
function json(bytes) {
  check(bytes.length<=2097152,'oversize metadata');
  const text=new TextDecoder('utf8',{fatal:true}).decode(bytes);
  const doc=JSON.parse(text);
  // JSON.parse establishes syntax, then detect even escape-equivalent duplicate keys.
  const stack=[];
  for(const m of text.matchAll(/"(?:[^"\\]|\\.)*"(\s*:)?|[{}\[\]]/g)){
    if(m[1]){
      const field=JSON.parse(m[0].slice(0,-m[1].length));
      const keys=stack.at(-1);
      check(!keys.has(field),'duplicate field');
      keys.add(field);
    }else if(m[0]==='{' || m[0]==='[') {
      check(stack.length<48,'excess nesting');
      stack.push(new Set());
    }else if(m[0][0]!=='"') stack.pop();
  }
  return doc;
}
function decode(bytes) {
  check(bytes.length>=32 && bytes.length<=33554432 && bytes.readUInt32LE()===0x46546c67 &&
    bytes.readUInt32LE(4)===2 && bytes.readUInt32LE(8)===bytes.length,'invalid header');
  let p=12;
  function chunk(type){
    check(p+8<=bytes.length && bytes.readUInt32LE(p+4)===type,'expected JSON followed by BIN');
    const length=bytes.readUInt32LE(p);
    p+=8;
    check(length>0 && length%4===0 && length<=bytes.length-p,'invalid chunk length');
    const start=p;
    p+=length;
    return bytes.subarray(start,p);
  }
  const doc=json(chunk(0x4e4f534a));
  const bin=chunk(0x004e4942);
  check(p===bytes.length && doc?.asset?.version==='2.0' &&
    (doc.asset.minVersion===undefined || doc.asset.minVersion==='2.0'),'expected glTF 2.0');
  check(doc.extensionsRequired===undefined && doc.skins===undefined && doc.animations===undefined,'only static core geometry');
  const buffer=item(list(doc.buffers,1),0);
  const size=uint(buffer.byteLength);
  check(!('uri' in buffer) && size>0 && bin.length>=size && bin.length-size<=3 &&
    bin.subarray(size).every(v=>v===0),'external or invalid buffer');
  if(doc.images!==undefined) for(const img of list(doc.images)) check(!('uri' in img),'external image');
  const views=list(doc.bufferViews).map(view=>{
    check(view.buffer===0 && !view.extensions?.EXT_meshopt_compression,'unsupported view');
    const start=uint(view.byteOffset===undefined?0:view.byteOffset);
    const len=uint(view.byteLength);
    check(len>0 && start+len<=size,'view outside BIN');
    return {view,start,len};
  });
  const accessors=list(doc.accessors);
  const meshes=list(doc.meshes,4096);
  const cache=new Map();
  function stream(id,indices) {
    const key=indices+':'+id;
    const a=item(accessors,id);
    if(cache.has(key)) return cache.get(key);
    check(a.normalized===false || a.normalized===undefined,'normalized accessor');
    const count=uint(a.count,3145728);
    const width=indices ? new Map([[5121,1],[5123,2],[5125,4]]).get(a.componentType) : 12;
    check(count && width && (indices ? a.type==='SCALAR' :
      a.componentType===5126 && a.type==='VEC3'),'unsupported layout');
    const sparse='sparse' in a;
    let view=null,start=0,len=0,offset=0,stride=width;
    if(a.bufferView!==undefined || !sparse){
      const v=views[uint(a.bufferView,views.length-1)];
      view=v.view; start=v.start; len=v.len;
      offset=uint(a.byteOffset===undefined?0:a.byteOffset);
      const align=indices?width:4;
      stride=view.byteStride===undefined?width:uint(view.byteStride,252);
      check(stride>=width && stride%align===0 && offset%align===0 && (start+offset)%align===0 &&
        offset+(count-1)*stride+width<=len,'misaligned or truncated accessor');
      check(view.target===undefined || view.target===(indices?34963:34962),'view target mismatch');
    }
    const overrides=new Map();
    if(sparse){
      const sp=item([a.sparse],0);
      const sc=uint(sp.count,count);
      check(sc>0,'empty sparse');
      const si=item([sp.indices],0), sv=item([sp.values],0);
      const iw=new Map([[5121,1],[5123,2],[5125,4]]).get(si.componentType);
      check(iw && (sv.componentType===undefined || sv.componentType===a.componentType),'unsupported sparse layout');
      const iv=views[uint(si.bufferView,views.length-1)];
      const vv=views[uint(sv.bufferView,views.length-1)];
      check(iv.view.byteStride===undefined && vv.view.byteStride===undefined,'strided sparse view');
      const io=uint(si.byteOffset===undefined?0:si.byteOffset);
      const vo=uint(sv.byteOffset===undefined?0:sv.byteOffset);
      check(io%iw===0 && vo%(indices?width:4)===0 && (iv.start+io)%iw===0 &&
        (vv.start+vo)%(indices?width:4)===0,'misaligned sparse');
      check(io+sc*iw<=iv.len && vo+sc*width<=vv.len,'truncated sparse');
      let prev=-1;
      for(let k=0;k<sc;k++){
        const at=bin.readUIntLE(iv.start+io+k*iw,iw);
        check(at>prev && at<count,'invalid sparse index');
        prev=at;
        if(indices) overrides.set(at,bin.readUIntLE(vv.start+vo+k*width,width));
        else {
          const b=vv.start+vo+k*width;
          const v=[bin.readFloatLE(b),bin.readFloatLE(b+4),bin.readFloatLE(b+8)];
          check(v.every(Number.isFinite),'non-finite sparse attribute');
          overrides.set(at,v);
        }
      }
    }
    const baseRead=view ? (indices ? (i=>bin.readUIntLE(start+offset+i*stride,width)) : (i=>{
      const b=start+offset+i*stride;
      const v=[bin.readFloatLE(b),bin.readFloatLE(b+4),bin.readFloatLE(b+8)];
      check(v.every(Number.isFinite),'non-finite attribute');
      return v;
    })) : (indices ? (()=>0) : (()=>[0,0,0]));
    const read=overrides.size ? (i=>overrides.has(i)?overrides.get(i):baseRead(i)) : baseRead;
    const result={count,read,width};
    cache.set(key,result);
    return result;
  }
  const layouts=new Map();
  return id=>{
    if(layouts.has(id)) return layouts.get(id);
    const mesh=item(meshes,id);
    check(!('weights' in mesh),'morph weights');
    const layout=list(mesh.primitives,4096).map(prim=>{
      check((prim.mode===undefined || prim.mode===4) && !('targets' in prim) &&
        !prim.extensions?.KHR_draco_mesh_compression && prim.attributes &&
        !Object.keys(prim.attributes).some(k=>/^(JOINTS|WEIGHTS)_/.test(k)),'unsupported primitive');
      const pos=stream(prim.attributes.POSITION,false);
      const normal='NORMAL' in prim.attributes ? stream(prim.attributes.NORMAL,false) : null;
      const index='indices' in prim ? stream(prim.indices,true) : null;
      const count=index?index.count:pos.count;
      check(count%3===0 && (!normal || normal.count===pos.count),'attribute counts');
      return {pos,normal,index,count};
    });
    layouts.set(id,layout);
    return layout;
  };
}
function unit([x,y,z]){
  const len=Math.hypot(x,y,z);
  check(Number.isFinite(len) && len>0,'invalid normal or degenerate face');
  return [x/len,y/len,z/len];
}
function face(a,b,c){
  const x=b[0]-a[0],y=b[1]-a[1],z=b[2]-a[2];
  const u=c[0]-a[0],v=c[1]-a[1],w=c[2]-a[2];
  return unit([y*w-z*v,z*u-x*w,x*v-y*u]);
}
function writeMesh(out,offset,mesh,node){
  const {position,scale,spin,tint,layer,color}=node;
  const angle=node.yaw??0, c=Math.cos(angle), s=Math.sin(angle);
  const cx=Math.cos(node.pitch??0), sx=Math.sin(node.pitch??0);
  const cz=Math.cos(node.roll??0), sz=Math.sin(node.roll??0);
  function rotate(x,y,z){
    const up=cx*y-sx*z, depth=sx*y+cx*z;
    const side=c*x+s*depth;
    return [cz*side-sz*up,sz*side+cz*up,c*depth-s*x];
  }
  const binding=4*layer+(spin?1:0)+(tint?2:0);
  const actor=uint(node.actor??0,16);
  const code=actor?actor*1024+256+binding:binding===0?0:binding===7?1:256+binding;
  function put(value){
    check(Number.isFinite(value) && Math.abs(value)<=16777215,'attribute out of range');
    out.writeFloatLE(value,offset);
    offset+=4;
  }
  for(const {pos,normal,index,count} of mesh) {
    check(offset+count*44<=out.length,'triangle limit');
    for(let i=0;i<count;i+=3){
      const ids=[i,i+1,i+2].map(j=>index?uint(index.read(j),Math.min(pos.count-1,2**(index.width*8)-2)):j);
      const vertices=ids.map(pos.read);
      let flat=normal?null:face(...vertices);
      for(let k=0;k<3;k++){
        const [x,y,z]=rotate(...vertices[k].map((v,j)=>v*scale[j]));
        put(x+position[0]); put(y+position[1]); put(z+position[2]);
        let sourceNormal=flat??normal.read(ids[k]);
        if(Math.hypot(...sourceNormal)===0){
          if(flat===null) flat=face(...vertices);
          sourceNormal=flat;
        }
        const [nx,ny,nz]=rotate(...unit(sourceNormal.map((v,j)=>v/scale[j])));
        put(nx); put(ny); put(nz);
        put(color); for(const v of position) put(v);
        put(code);
      }
    }
  }
  return offset;
}
export function assemble(doc,primitives,load,paged=false) {
  const header=doc.behavior?480:84;
  const limit=paged ? header+1048576*132 : be2Limit;
  check(primitives.length>=header && primitives.length<=be2Limit,'invalid Wang stream');
  let out=Buffer.allocUnsafe(be2Limit);
  primitives.copy(out,0,0,header);
  let offset=header, source=header;
  const models=new Map();
  let total=0;
  for(const node of doc.nodes){
    const name=node.mesh;
    if(!name.endsWith('.glb')){
      if(node.activeInHierarchy===false) continue;
      const length=({plane:2,cube:12,pyramid:6})[name]*132;
      check(source+length<=primitives.length && offset+length<=limit,'BE2 triangle limit or primitive mismatch');
      primitives.copy(out,offset,source,source+length);
      offset+=length; source+=length;
    }else{
      if(!models.has(name)){
        const bytes=load(name);
        total+=bytes.length;
        check(models.size<64 && total<=67108864,'source budget');
        models.set(name,decode(bytes));
      }
      const mesh=models.get(name)(node.meshIndex??0);
      if(node.activeInHierarchy!==false) {
        const needed=offset+mesh.reduce((bytes,p)=>bytes+p.count*44,0)+(primitives.length-source);
        check(needed<=limit,'triangle limit');
        if(needed>out.length) {
          const larger=Buffer.allocUnsafe(Math.min(limit,Math.max(needed,2*out.length)));
          out.copy(larger,0,0,offset);
          out=larger;
        }
        offset=writeMesh(out,offset,mesh,node);
      }
    }
  }
  check(source===primitives.length && offset>header,'unused Wang vertices or empty scene');
  return out.subarray(0,offset);
}
if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href){
  const [, ,root,file]=process.argv;
  const doc=JSON.parse(readFileSync(0,'utf8'));
  const data=assemble(doc,readFileSync(file),name=>{
    let path=root;
    for(const part of name.split('/')){
      check(/^[\p{L}\p{N}_-][\p{L}\p{N}_. -]*$/u.test(part) && !/[. ]$/.test(part),'invalid path');
      path=join(path,part);
      check(!lstatSync(path).isSymbolicLink(),'linked source');
    }
    const st=lstatSync(path);
    check(st.isFile() && st.size<=33554432,'oversize or missing source');
    const bytes=readFileSync(path);
    check(createHash('sha256').update(bytes).digest('hex')===doc.digests[name],'model changed while cooking');
    return bytes;
  },true);
  writeFileSync(file,data);
}
