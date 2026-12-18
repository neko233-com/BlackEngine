// Build host only (Node 22+). Never evaluate or import the generated game.
import {lstatSync, readdirSync, readFileSync, mkdirSync, writeFileSync, existsSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {Script} from 'node:vm';
import {crc32, deflateSync} from 'node:zlib';
import {createHash} from 'node:crypto';
import {fromPng} from '../tools/texture-import.mjs';
import {decodeBank} from '../web/audio.mjs';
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
function options({platform,appid,title,width,height}) {
  check(platform==='wechat' || platform==='douyin', 'Unknown mini-game platform');
  const wx=platform==='wechat';
  check(!appid || (typeof appid==='string' && (wx ? /^wx[0-9a-f]{16}$/ : /^tt[A-Za-z0-9]{16,32}$/).test(appid)), 'Invalid platform ID');
  check(typeof title==='string' && title.trim() && title.length<=80 && !/\p{Cc}/u.test(title), 'Invalid title');
  for (const side of [width,height]) check(Number.isInteger(side) && side>=240 && side<=8192, 'Invalid design size');
  const project={projectname:title,setting:{es6:false}};
  if (wx) project.compileType='game';
  if (appid) project.appid=appid;
  return {project,game:{deviceOrientation:width>height?'landscape':'portrait'}};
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

function gameConfig({platform,width,height,post=null,backend=platform==='wechat'?'auto':'webgpu'},audio={}) {
  check(backend==='webgpu' || (platform==='wechat' && ['auto','webgl2'].includes(backend)),
    'Unsupported mini-game host backend');
  return {width,height,backend,atlas:'assets/sprites.png',atlasBytes:'assets/sprites.bin',audio,
    post:post===null ? null : postFX.validatePost(post)};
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
  const {width,height,post,audio,backend}=JSON.parse(line[1]);
  const config=gameConfig({platform,width,height,post,backend},audio);
  check(entry===boot(platform,config),'Entry does not match host or resource references');
  const gl=config.backend!=='webgpu';
  exactFiles(dir,['assets','project.config.json','game.json','game.js','gameplay.js',...hosts,...(gl?['webgl2.js']:[])]);
  if (gl) check(script('webgl2.js')===glModule(),'Unexpected runtime: webgl2.js');
  const metadata=utf8.decode(load('project.config.json'));
  const {projectname:title,appid}=JSON.parse(metadata);
  const {game,project}=options({platform,title,appid,width,height});
  check(metadata===json(project) && utf8.decode(load('game.json'))===json(game),'Invalid project/game configuration');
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
  exactFiles(join(dir,'assets'),assets);
  const scene=JSON.parse(utf8.decode(load('assets/main.scene.json')));
  check(scene?.format==='be.scene/1' && scene.nodes?.length>0, 'Missing main scene');
  const atlas=fromPng(load(config.atlas));
  check(atlas.readUInt32LE(4)===512 && atlas.readUInt32LE(8)===512,'Invalid atlas dimensions');
  check(load(config.atlasBytes).equals(atlas.subarray(12)),'RGBA atlas mismatch');
  return {platform,backend:config.backend,post,localOnly:!appid,files,bytes,sha256:hash.digest('hex')};
}

function assemble(stage,dir) {
  exactFiles(dir,[]);
  const opts=JSON.parse(utf8.decode(read(join(stage,'export.json'),4096)));
  const {project,game}=options(opts);
  const {platform}=opts;
  const config=gameConfig(opts);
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
