// Build host only (Node 22+). Never evaluate or import the generated game.
import {lstatSync, readdirSync, readFileSync, mkdirSync, writeFileSync, existsSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {Script} from 'node:vm';
import {crc32, deflateSync} from 'node:zlib';
import {createHash} from 'node:crypto';
import {fromPng} from '../tools/texture-import.mjs';
import {decodeBank} from '../web/audio.mjs';
import {buildPlatformFiles, normalizeUi} from './settings.mjs';
import postFX from './runtime/post.js';

const budget = 16 * 1024 * 1024; // Engine policy, conservative raw size before IDE processing.
const runtime = fileURLToPath(new URL('./runtime/', import.meta.url));
const hosts = ['runtime.js', 'webgpu.js', 'post.js'];
const utf8 = new TextDecoder('utf-8', {fatal:true});
function check(ok, message) {
  if (!ok) throw Error(message);
}
function read(file, limit=budget) {
  const info = lstatSync(file);
  check(info.isFile() && info.nlink===1 && info.size>0 && info.size<=limit, 'Invalid, linked or oversized file: '+file);
  const data=readFileSync(file);
  check(data.length===info.size, 'File changed: '+file);
  return data;
}
function options(opts) {
  const {platform} = opts;
  check(platform === 'wechat' || platform === 'douyin', 'Unknown mini-game platform');
  if (opts.hd !== undefined && opts.hd !== null && typeof opts.hd !== 'boolean') throw Error('Invalid hd setting');
  const {project, game} = buildPlatformFiles(opts);
  return {project, game};
}

function chunk(name,bytes) {
  const output=Buffer.alloc(12+bytes.length);
  output.writeUInt32BE(bytes.length);
  output.write(name,4);
  bytes.copy(output,8);
  output.writeUInt32BE(crc32(output.subarray(4,-4)),output.length-4);
  return output;
}
function encodeAtlas(raw) {
  check(raw.length===12+512*2048 && raw.toString('latin1',0,4)==='BTX1' &&
    raw.readUInt32LE(4)===512 && raw.readUInt32LE(8)===512,'Expected 512x512 RGBA sprite texture');
  const header=Buffer.alloc(13);
  header.writeUInt32BE(512,0);
  header.writeUInt32BE(512,4);
  header[8]=8;
  header[9]=6;
  const rows=Buffer.alloc(512*2049);
  for (let y=0;y<512;y++) raw.copy(rows,y*2049+1,12+y*2048,12+(y+1)*2048);
  const png=Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',header),
    chunk('IDAT',deflateSync(rows,{level:9})),chunk('IEND',Buffer.alloc(0))]);
  check(fromPng(png).equals(raw),'Atlas round trip failed');
  return png;
}
function waveHeader(length) {
  const header=Buffer.alloc(44);
  header.write('RIFF');
  header.writeUInt32LE(36+length,4);
  header.write('WAVEfmt ',8);
  header.writeUInt32LE(16,16);
  header.writeUInt16LE(1,20);
  header.writeUInt16LE(2,22);
  header.writeUInt32LE(48000,24);
  header.writeUInt32LE(192000,28);
  header.writeUInt16LE(4,32);
  header.writeUInt16LE(16,34);
  header.write('data',36);
  header.writeUInt32LE(length,40);
  return header;
}

function jpegSize(data) {
  check(data.length>=20 && data[0]===0xff && data[1]===0xd8,'Invalid JPEG layer');
  for (let p=2;p+4<=data.length;) {
    check(data[p]===0xff,'Invalid JPEG layer');
    while (p<data.length && data[p]===0xff) p++;
    const marker=data[p++];
    if (marker===0xd9 || marker===0xda) break;
    check(p+2<=data.length,'Truncated JPEG layer');
    const length=data.readUInt16BE(p);
    check(length>=2 && p+length<=data.length,'Invalid JPEG layer');
    if ([0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf].includes(marker)) {
      check(length>=7,'Truncated JPEG layer');
      const height=data.readUInt16BE(p+3),width=data.readUInt16BE(p+5);
      check(width>0 && height>0,'Invalid JPEG layer size');
      return {width,height};
    }
    p+=length;
  }
  throw Error('Missing JPEG layer frame header');
}
function hdFile(path) {
  check(typeof path==='string' && /^assets\/hd\/[0-9]+\.(png|jpg)$/.test(path),'Invalid HD layer path');
  return path;
}
function hdConfig(hd) {
  check(hd && typeof hd==='object' && !Array.isArray(hd) && Object.keys(hd).length===3 &&
    Object.prototype.hasOwnProperty.call(hd,'width') && Object.prototype.hasOwnProperty.call(hd,'height') &&
    Object.prototype.hasOwnProperty.call(hd,'files'),'Invalid HD layer table');
  for (const side of [hd.width,hd.height]) check(Number.isInteger(side) && side>=8 && side<=4096,'Invalid HD layer size');
  check(Array.isArray(hd.files) && hd.files.length>=1 && hd.files.length<=64,'Invalid HD layer count');
  const files=hd.files.map((path,index)=>{
    check(hdFile(path) && path.split('/')[2].split('.')[0]===String(index),'Invalid HD layer path');
    return path;
  });
  return {width:hd.width,height:hd.height,files};
}
function gameConfig({platform,width,height,post=null,backend=platform==='wechat'?'auto':'webgpu',ui=null},audio={},hd=null) {
  const actualBackend=backend===null||backend===undefined ? (platform==='wechat'?'auto':'webgpu') : backend;
  check(actualBackend==='webgpu' || (platform==='wechat' && ['auto','webgl2'].includes(actualBackend)),
    'Unsupported mini-game host backend');
  const config={width,height,backend:actualBackend,atlas:'assets/sprites.png',atlasBytes:'assets/sprites.bin',audio,
    post:post===null ? null : postFX.validatePost(post)};
  const uiPolicy=normalizeUi(ui);
  if (uiPolicy !== null) config.ui=uiPolicy;
  if (hd!==null) config.hd=hdConfig(hd);
  return config;
}

function glModule() {
  const source=utf8.decode(read(fileURLToPath(new URL('../web/webgl2.mjs',import.meta.url))));
  const signature='export function createWebGL2(';
  check(source.includes(signature),'Missing shared WebGL2 renderer');
  return "'use strict';\n"+source.replace(signature,'function createWebGL2(')+'\nmodule.exports={createWebGL2};\n';
}

function boot(platform,config) {
  const api=platform==='wechat'?'wx':'tt';
  const fallback=config.backend==='webgpu'?'':",require('./webgl2.js').createWebGL2";
  return [
    "'use strict';",
    'const config='+JSON.stringify(config)+';',
    "Promise.resolve().then(()=>require('./gameplay.js')())",
    "  .then(game=>require('./runtime.js').start("+api+",game,config"+fallback+"))",
    "  .then(session=>{GameGlobal.BlackEngine=session;})",
    "  .catch(error=>{",
    "    const message=String(error);",
    "    GameGlobal.BlackEngineError=message;",
    "    console.error('BlackEngine startup failed',message);",
    "    if (typeof "+api+".showModal==='function') "+api+".showModal({title:'BlackEngine',content:message,showCancel:false});",
    "    throw error;",
    "  });",
    ''
  ].join('\n');
}
function factory(generated) {
  // The IDE may expose GameGlobal without globalThis or a browser performance API.
  return '(function(globalThis,performance){\n'+generated+
    '\nmodule.exports=createBlackEngineGame;\n})(typeof GameGlobal==="object"?GameGlobal:globalThis,'+
    'typeof performance==="object"&&typeof performance.now==="function"?performance:{now:()=>Date.now()});\n';
}
function exactFiles(dir,expected) {
  check(lstatSync(dir).isDirectory(),'Expected plain directory: '+dir);
  const names=readdirSync(dir);
  check(names.length===expected.length && names.every(n=>expected.includes(n)), 'Missing or unexpected package files: '+dir);
}
const json = obj=>JSON.stringify(obj,null,2)+'\n';

// Check a pristine export before IDE import (the IDE may then add its own private files).
export function inspect(dir,platform) {
  check(lstatSync(dir).isDirectory(),'Expected plain directory: '+dir);
  let bytes=0,files=0;
  const hash=createHash('sha256');
  function load(name) {
    const data=read(join(dir,name));
    bytes+=data.length;
    check(bytes<=budget,'Mini-game export exceeds 16 MiB raw budget');
    files++;
    hash.update(name+':'+data.length+':').update(data);
    return data;
  }
  function script(name) {
    const source=utf8.decode(load(name));
    new Script(source,{filename:name}); // syntax only
    return source;
  }
  const entry=script('game.js');
  const line=entry.match(/^const config=(.+);$/m);
  check(line,'Missing entry config');
  const parsed=JSON.parse(line[1]);
  const {width,height,post,audio,backend,hd}=parsed;
  const config=gameConfig({platform,width,height,post,backend,ui:parsed.ui},audio,hd===undefined ? null : hd);
  check(entry===boot(platform,config),'Entry does not match host or resource references');
  const gl=config.backend!=='webgpu';
  exactFiles(dir,['assets','project.config.json','game.json','game.js','gameplay.js',...hosts,
    ...(gl?['webgl2.js']:[])]);
  if (gl) check(script('webgl2.js')===glModule(),'Unexpected runtime: webgl2.js');
  const metadata=utf8.decode(load('project.config.json'));
  const projectMeta=JSON.parse(metadata);
  const gameMetadata=utf8.decode(load('game.json'));
  const gameMeta=JSON.parse(gameMetadata);
  check(projectMeta && typeof projectMeta==='object' && !Array.isArray(projectMeta),'Invalid project configuration');
  check(gameMeta && typeof gameMeta==='object' && !Array.isArray(gameMeta),'Invalid game configuration');
  const projectConfig=(projectMeta.libVersion!==undefined || projectMeta.setting!==undefined)
    ? {...(projectMeta.libVersion!==undefined ? {libVersion:projectMeta.libVersion} : {}),
       ...(projectMeta.setting!==undefined ? {setting:projectMeta.setting} : {})}
    : undefined;
  const {game,project}=options({platform,title:projectMeta.projectname,appid:projectMeta.appid,
    width,height,orientation:gameMeta.deviceOrientation,showStatusBar:gameMeta.showStatusBar,
    resizable:gameMeta.resizable,networkTimeout:gameMeta.networkTimeout,projectConfig});
  check(metadata===json(project) && gameMetadata===json(game),'Invalid project/game configuration');
  for (const name of hosts) {
    check(script(name)===utf8.decode(read(join(runtime,name))), 'Unexpected runtime: '+name);
  }
  const code=script('gameplay.js');
  for (const symbol of ['createBlackEngineGame','_BEGameInit','_BEGameCreate','_BEGameFrame','_BEGameSprites','_BEGameDestroy','HEAPF32']) {
    check(code.includes(symbol),'Missing gameplay symbol: '+symbol);
  }
  check(!/\b(?:require|eval|import)\s*\(|\bnew\s+Function\s*\(/.test(code),'External or dynamic loader in generated gameplay');
  check(audio && typeof audio==='object' && !Array.isArray(audio) && Object.keys(audio).length<=64, 'Invalid audio table');
  check(lstatSync(join(dir,'assets')).isDirectory(), 'Expected plain assets directory');
  const assets=['main.scene.json','sprites.png','sprites.bin'];
  for (const [id,path] of Object.entries(audio)) {
    check(/^[1-9][0-9]{0,4}$/.test(id) && Number(id)<=65535 && path==='assets/'+id+'.wav','Invalid cue reference');
    assets.push(id+'.wav');
    const clip=load(path);
    check(clip.length>=48 && clip.length%4===0 && waveHeader(clip.length-44).equals(clip.subarray(0,44)), 'Invalid WAV cue: '+id);
  }
  if (config.hd) {
    assets.push('hd');
    const hdAssets=[];
    for (const file of config.hd.files) {
      const data=load(file);
      const name=file.split('/')[2];
      const dims=name.endsWith('.png')
        ? (()=>{const png=fromPng(data);return {width:png.readUInt32LE(4),height:png.readUInt32LE(8)};})()
        : jpegSize(data);
      check(dims.width===config.hd.width && dims.height===config.hd.height,'HD layer dimensions mismatch: '+file);
      hdAssets.push(name);
    }
    exactFiles(join(dir,'assets/hd'),hdAssets);
  }
  exactFiles(join(dir,'assets'),assets);
  const scene=JSON.parse(utf8.decode(load('assets/main.scene.json')));
  check(scene?.format==='be.scene/1' && scene.nodes?.length>0, 'Missing main scene');
  const atlas=fromPng(load(config.atlas));
  check(atlas.readUInt32LE(4)===512 && atlas.readUInt32LE(8)===512,'Invalid atlas dimensions');
  check(load(config.atlasBytes).equals(atlas.subarray(12)),'RGBA atlas mismatch');
  return {platform,backend:config.backend,post,localOnly:!projectMeta.appid,files,bytes,sha256:hash.digest('hex'),
    hdLayers:config.hd?config.hd.files.length:0};
}

export function assemble(stage,dir) {
  exactFiles(dir,[]);
  const opts=JSON.parse(utf8.decode(read(join(stage,'export.json'),16384)));
  const {project,game}=options(opts);
  const {platform}=opts;
  let hd=null;
  const hdStage=join(stage,'hd');
  if (existsSync(hdStage) && opts.hd === false) throw Error('HD layer pack conflicts with disabled hd setting');
  if (existsSync(hdStage)) {
    const manifest=JSON.parse(utf8.decode(read(join(hdStage,'manifest.json'),4096)));
    check(manifest && manifest.format==='be.hdmini/1' && Object.keys(manifest).length===5 &&
      Number.isInteger(manifest.layers) && manifest.layers>=1 && manifest.layers<=64 &&
      Number.isInteger(manifest.width) && Number.isInteger(manifest.height) &&
      manifest.width>=8 && manifest.height>=8 && manifest.width<=4096 && manifest.height<=4096 &&
      Array.isArray(manifest.files) && manifest.files.length===manifest.layers,'Invalid HD layer manifest');
    const files=[];
    for (let i=0;i<manifest.layers;i++) {
      const name=manifest.files[i];
      check(typeof name==='string' && /^[0-9]+\.(png|jpg)$/.test(name) &&
        name.split('.')[0]===String(i),'Invalid HD layer file name');
      files.push('assets/hd/'+i+name.slice(name.indexOf('.')));
    }
    hd={width:manifest.width,height:manifest.height,files};
  }
  const config=gameConfig(opts,{},hd);
  const put=(name,data)=>writeFileSync(join(dir,name),data,{flag:'wx'});
  mkdirSync(join(dir,'assets'));
  const atlas=read(join(stage,'atlas.betex'));
  put(config.atlas,encodeAtlas(atlas));
  put(config.atlasBytes,atlas.subarray(12));
  put('assets/main.scene.json',read(join(stage,'main.scene')));
  const bank=join(stage,'audio.beaudio');
  if (existsSync(bank)) {
    const raw=read(bank);
    let offset=12;
    for (const clip of decodeBank(raw)) {
      const length=clip.left.length*4;
      const path='assets/'+clip.id+'.wav';
      config.audio[clip.id]=path;
      offset+=8;
      put(path,Buffer.concat([waveHeader(length),raw.subarray(offset,offset+length)]));
      offset+=length;
    }
  }
  if (hd) {
    mkdirSync(join(dir,'assets','hd'));
    const manifest=JSON.parse(utf8.decode(read(join(hdStage,'manifest.json'),4096)));
    for (let i=0;i<hd.files.length;i++) {
      const name=manifest.files[i];
      const bytes=read(join(hdStage,name));
      if (name.endsWith('.png')) fromPng(bytes);
      else {
        const dims=jpegSize(bytes);
        check(dims.width===hd.width && dims.height===hd.height,'HD layer dimensions mismatch: '+name);
      }
      put(hd.files[i],bytes);
    }
    exactFiles(hdStage,[...manifest.files,'manifest.json']);
  }
  put('game.json',json(game));
  put('project.config.json',json(project));
  put('game.js',boot(platform,config));
  for (const name of hosts) put(name,read(join(runtime,name)));
  if (config.backend!=='webgpu') put('webgl2.js',glModule());
  put('gameplay.js',factory(utf8.decode(read(join(stage,'gameplay.js')))));
  return inspect(dir,platform);
}

if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  const [first,second,third]=process.argv.slice(2);
  console.log(JSON.stringify(first==='--inspect' ? inspect(second,third) : assemble(first,second)));
}
