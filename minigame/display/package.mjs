// Package a pre-cooked, trusted display-list project. Never run project build hooks.
import {readFileSync, readdirSync, lstatSync, mkdirSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {brotliCompressSync, brotliDecompressSync, constants} from 'node:zlib';
import {buildPlatformFiles, subpackagePlanLimits, platformHardLimits} from '../settings.mjs';

const root = fileURLToPath(new URL('.',import.meta.url));
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const json = data => Buffer.from(JSON.stringify(data));
const check = (ok, what) => { if (!ok) throw Error('WeChat display pack: '+what); };
const namePattern = /^[a-zA-Z0-9_-]+(?:\.[a-zA-Z0-9_-]+)?$/;
function directory(path) {
  check(lstatSync(path).isDirectory(), 'expected directory '+path);
  return readdirSync(path).sort();
}
function read(path, limit=64*1024*1024) {
  const stat=lstatSync(path);
  check(stat.isFile() && stat.nlink===1 && stat.size<=limit, 'invalid file '+path);
  return readFileSync(path);
}
const host = () => Buffer.concat(['webgl.js','runtime.js'].map(key=>read(join(root,key))));
const header=Buffer.from('// BlackEngine resource package\n');
const compress = b => brotliCompressSync(b,{params:{[constants.BROTLI_PARAM_QUALITY]:7}});
function validateCode(files) {
  check(files['player.bin'].subarray(0,8).toString()==='WANGWBC1','expected compiled Wang image');
  for(const [key,methods] of [['game.wasm',['memory','reserve','boot','input','present','frame']],
    ['display.wasm',['memory','receive','render','warm','_initialize']]]) {
    const m=new WebAssembly.Module(files[key]);
    const exports=WebAssembly.Module.exports(m).map(v=>v.name);
    check(methods.every(k=>exports.includes(k)),key+' exports');
  }
}
function checkPolicy(p) {
  check(['auto','webgl2'].includes(p.backend) && !p.remote && !p.devServer && !p.ui && p.hd!==false,
    'requires WebGL2, local resources and Wang UI');
  const policy=subpackagePlanLimits(p.subpackages,'wechat');
  check(!policy.independent && policy.mode==='auto','requires automatic non-independent packages');
  return policy;
}
function config(p,names) {
  const {game,project}=buildPlatformFiles({...p,platform:'wechat',packages:names});
  return {'game.json':json(game),'project.config.json':json(project)};
}
export function assemble(stage, dest, p) {
  const policy=checkPolicy(p);
  check(!directory(dest).length,'expected empty destination');
  const pack=join(stage,'pack');
  const entries=directory(pack);
  const files={'game.js':host()};
  for(const key of ['game.wasm','display.wasm','player.bin']) files[key]=read(join(stage,key),policy.mainBytes);
  validateCode(files);
  const code=JSON.parse(read(join(stage,'player.pack.json'),16384));
  check(code.execution.wbc_complete===true && !code.stats.aot_only && !code.stats.skipped &&
        code.image.sha256===sha(files['player.bin']), 'Wang image incomplete or changed');
  const index={format:'be.display/1',profile:p,assets:{},shaders:{},groups:[]};
  const raw=key=>read(join(pack,key));
  for (const key of ['textures','audio','worlds','shaders/uniforms']) index[key]=raw(key).toString().trim();
  for (const key of directory(join(pack,'shaders'))) {
    if(key==='uniforms') continue;
    check(/^[a-z0-9_]+\.(vert|frag)$/.test(key),'invalid shader');
    index.shaders[key]=raw('shaders/'+key).toString();
  }
  const required=[...index.textures.split(/\s+/), ...index.audio.split(/\s+/).map(k=>k+'.wav')];
  for (const key of required) check(entries.includes(key),'missing '+key);
  const chunks=[];
  const add=(key,bytes,br)=>{
    const data=br?compress(bytes):bytes;
    if(data.length+header.length>policy.packageBytes) {
      check(br && bytes.length>1,'asset exceeds subpackage limit: '+key);
      const mid=bytes.length>>>1;
      add(key,bytes.subarray(0,mid),br);
      add(key,bytes.subarray(mid),br);
      return;
    }
    const part={path:'',length:bytes.length};
    index.assets[key].parts.push(part);
    const ext=br?'br':key.split('.').pop();
    chunks.push({data,part,file:'res'+chunks.length+'.'+ext});
  };
  for (const key of entries) {
    if (!required.includes(key) && !/^(?:[a-z0-9_-]+\.(?:bin|tbl|cloud)|meadow|elevation|Wang-LICENSE|NOTICE\.txt|SOURCES\.md)$/.test(key)) continue;
    check(namePattern.test(key),'invalid asset path');
    const bytes=raw(key);
    index.assets[key]={length:bytes.length,sha256:sha(bytes),parts:[]};
    add(key,bytes,!required.includes(key));
  }
  // First-fit decreasing, with deterministic ties. Each compressed slice
  // decodes independently, including meshes larger than a single package.
  const bins=[];
  for (const {data,part,file} of chunks.sort((a,b)=>b.data.length-a.data.length)) {
    let bin=bins.find(group=>group.used+data.length<=policy.packageBytes);
    if (!bin) {
      check(bins.length<policy.maxPackages,'too many packages');
      bin={name:'pkg'+(bins.length+1),used:header.length};
      bins.push(bin);
      index.groups.push(bin.name);
      mkdirSync(join(dest,bin.name));
      files[bin.name+'/game.js']=header;
    }
    part.path=bin.name+'/'+file;
    bin.used+=data.length;
    files[part.path]=data;
  }
  Object.assign(files,config(p,index.groups),{'display.bin':json(index)});
  for(const [key,data] of Object.entries(files)) writeFileSync(join(dest,key),data,{flag:'wx'});
  return inspect(dest);
}

export function inspect(dest) {
  const hard=platformHardLimits('wechat');
  const files={}, sizes={main:0};
  const hash=createHash('sha256');
  function walk(dir,prefix,group) {
    for (const key of directory(dir)) {
      if (!prefix && /^pkg[1-9][0-9]?$/.test(key)) {
        sizes[key]=0;
        walk(join(dir,key),key+'/',key);
        continue;
      }
      check(key==='project.config.json' || namePattern.test(key),'invalid entry '+key);
      const bytes=read(join(dir,key),group==='main'?hard.mainBytes:hard.packageBytes);
      sizes[group]+=bytes.length;
      check(Object.values(sizes).reduce((a,b)=>a+b,0)<=hard.totalBytes,'total size limit');
      files[prefix+key]=bytes;
      hash.update(prefix+key+'\0'+bytes.length+'\0').update(bytes);
    }
  }
  walk(dest,'','main');
  check(files['game.js'].equals(host()),'host mismatch');
  validateCode(files);
  const index=JSON.parse(files['display.bin']);
  const p=index.profile, policy=checkPolicy(p);
  check(index.format==='be.display/1' && index.groups.length<=policy.maxPackages,'format');
  const expected=config(p,index.groups);
  for (const [key,data] of Object.entries(expected)) check(files[key].equals(data),'unexpected '+key);
  const allowed=new Set([...Object.keys(expected),'game.js','game.wasm','display.wasm','player.bin','display.bin']);
  for (const name of index.groups) {
    const key=name+'/game.js';
    check(files[key].equals(header) && sizes[name]<=policy.packageBytes,'subpackage '+name);
    allowed.add(key);
  }
  for (const [name,asset] of Object.entries(index.assets)) {
    const digest=createHash('sha256');
    let length=0;
    for (const part of asset.parts) {
      check(/^pkg[1-9][0-9]?\/res\d+\.(br|png|jpg|wav)$/.test(part.path) &&
        index.groups.includes(part.path.split('/')[0]) && !allowed.has(part.path),'bad asset reference');
      const packed=files[part.path];
      const data=part.path.endsWith('.br')?brotliDecompressSync(packed,{maxOutputLength:64*1024*1024}):packed;
      check(data.length===part.length,'corrupt slice '+name);
      length+=data.length;
      digest.update(data);
      allowed.add(part.path);
    }
    check(length===asset.length && digest.digest('hex')===asset.sha256,'corrupt '+name);
  }
  check(allowed.size===Object.keys(files).length && Object.keys(files).every(k=>allowed.has(k)), 'extra files');
  const bytes=Object.values(sizes).reduce((a,b)=>a+b,0);
  check(sizes.main<=policy.mainBytes && bytes<=policy.totalBytes,'project size limit');
  return {platform:'wechat',backend:'webgl2',localOnly:!p.appid,appid:p.appid,title:p.title,
    sha256:hash.digest('hex'),mainBytes:sizes.main,bytes,packages:index.groups.length,assets:Object.keys(index.assets).length};
}
if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  const [a,b,c]=process.argv.slice(2);
  console.log(JSON.stringify(a==='--inspect'?inspect(b):assemble(a,b,JSON.parse(c))));
}
