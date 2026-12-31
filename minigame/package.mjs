// Build host only (Node 22+). Never evaluate or import the generated game.
import {lstatSync, readdirSync, readFileSync, mkdirSync, writeFileSync, existsSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {Script} from 'node:vm';
import {crc32, deflateSync} from 'node:zlib';
import {createHash} from 'node:crypto';
import {createRequire} from 'node:module';
import {encodeAssetBundle} from './asset-bundle.mjs';
import {fromPng} from '../tools/texture-import.mjs';
import {decodeBank} from '../web/audio.mjs';
import {buildPlatformFiles, normalizeUi, normalizeRemote, normalizeDevServer, subpackagePlanLimits, platformHardLimits, normalizeHdResidentLayers} from './settings.mjs';
import {buildAssetPlan, buildSmartPlan, placementFor, parseAssetPlan, addressForKey, validateExactExportPlan, defaultAssetGroup} from './asset-plan.mjs';
const requireRuntime = createRequire(import.meta.url);
const {openAssetBundle} = requireRuntime('./runtime/asset-bundle.js');
import postFX from './runtime/post.js';

const budget = 16 * 1024 * 1024; // Engine policy, conservative raw size before IDE processing.
const runtime = fileURLToPath(new URL('./runtime/', import.meta.url));
const hosts = ['runtime.js', 'hd-residency.js', 'sha256.js', 'asset-manager.js', 'asset-bundle.js', 'webgpu.js', 'post.js', 'backend_policy.js', 'metal.js'];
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
  if (opts.remote !== undefined && opts.remote !== null) normalizeRemote(opts.remote);
  if (opts.devServer !== undefined && opts.devServer !== null) normalizeDevServer(opts.devServer);
  const {project, game} = buildPlatformFiles({...opts, independent: opts.independent === true});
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
const packageOf = path => {
  const match=/^(pkg[1-9][0-9]?)\//.exec(path);
  return match ? match[1] : null;
};
const isRemotePath = path => typeof path==='string' && path.startsWith('remote/');
const isIndepPath = path => typeof path==='string' && path.startsWith('indep/');
const stripPackagePath = path => path.replace(/^pkg[1-9][0-9]?\//,'');
const relocalize = path => isRemotePath(path) ? path : 'indep/'+stripPackagePath(path);
function hdConfig(hd) {
  check(hd && typeof hd==='object' && !Array.isArray(hd) && Object.keys(hd).every(k=>['width','height','files','residentLayers'].includes(k)) &&
    Object.prototype.hasOwnProperty.call(hd,'width') && Object.prototype.hasOwnProperty.call(hd,'height') &&
    Object.prototype.hasOwnProperty.call(hd,'files'),'Invalid HD layer table');
  for (const side of [hd.width,hd.height]) check(Number.isInteger(side) && side>=8 && side<=4096,'Invalid HD layer size');
  check(Array.isArray(hd.files) && hd.files.length>=1 && hd.files.length<=64,'Invalid HD layer count');
  const files=hd.files.map((path,index)=>{
    const match=typeof path==='string' ? /^(?:(?:pkg[1-9][0-9]?|remote|indep)\/)?assets\/hd\/([0-9]+)\.(png|jpg)$/.exec(path) : null;
    check(match && match[1]===String(index),'Invalid HD layer path');
    return path;
  });
  const out={width:hd.width,height:hd.height,files};
  if (Object.prototype.hasOwnProperty.call(hd,'residentLayers')) {
    check(Number.isInteger(hd.residentLayers) && hd.residentLayers>=1 && hd.residentLayers<=files.length,'Invalid HD resident layer capacity');
    out.residentLayers=hd.residentLayers;
  }
  return out;
}
function normalizeSubpackageMeta(meta) {
  check(meta && typeof meta==='object' && !Array.isArray(meta) &&
    Object.keys(meta).length===3 &&
    Object.prototype.hasOwnProperty.call(meta,'core') &&
    Object.prototype.hasOwnProperty.call(meta,'loading') &&
    Object.prototype.hasOwnProperty.call(meta,'prefetch'),'Invalid subpackage metadata');
  check(Array.isArray(meta.core) && meta.core.length<=64 &&
    meta.core.every((name,index)=>typeof name==='string' && /^pkg[1-9][0-9]?$/.test(name) &&
      meta.core.indexOf(name)===index),'Invalid subpackage metadata');
  check(meta.loading==='lazy' || meta.loading==='eager','Invalid subpackage metadata');
  check(typeof meta.prefetch==='boolean','Invalid subpackage metadata');
  return {core:[...meta.core],loading:meta.loading,prefetch:meta.prefetch};
}
function gameConfig({platform,width,height,post=null,backend=platform==='wechat'?'auto':'webgpu',ui=null,devServer=null},audio={},hd=null,paths={},subpackages=null,remote=null) {
  const actualBackend=backend===null||backend===undefined ? (platform==='wechat'?'auto':'webgpu') : backend;
  check(actualBackend==='webgpu' || (platform==='wechat' && ['auto','webgl2','metal'].includes(actualBackend)),
    'Unsupported mini-game host backend');
  const atlas=paths.atlas===undefined ? 'assets/sprites.png' : paths.atlas;
  const atlasBytes=paths.atlasBytes===undefined ? 'assets/sprites.bin' : paths.atlasBytes;
  check(typeof atlas==='string' && /^(?:(?:pkg[1-9][0-9]?|remote|indep)\/)?assets\/sprites\.png$/.test(atlas),
    'Invalid atlas resource references');
  check(typeof atlasBytes==='string' && /^(?:(?:pkg[1-9][0-9]?|remote|indep)\/)?assets\/sprites\.bin$/.test(atlasBytes),
    'Invalid atlas resource references');
  const config={width,height,backend:actualBackend,atlas,atlasBytes,audio,
    post:post===null ? null : postFX.validatePost(post)};
  const uiPolicy=normalizeUi(ui);
  if (uiPolicy !== null) config.ui=uiPolicy;
  if (hd!==null) {
    config.hd=hdConfig(hd);
    normalizeHdResidentLayers(config.hd.residentLayers,backend,true);
  }
  let effectiveRemote=remote!==null && remote!==undefined ? normalizeRemote(remote) : null;
  const dev=devServer===null || devServer===undefined ? null : normalizeDevServer(devServer);
  if (dev && dev.enabled) {
    check(effectiveRemote,'devServer requires remote assets configuration');
    effectiveRemote={...effectiveRemote,baseUrl:'http://127.0.0.1:'+dev.port,cache:false};
  }
  if (effectiveRemote!==null) config.remote=effectiveRemote;
  if (subpackages!==null && subpackages!==undefined) config.subpackages=normalizeSubpackageMeta(subpackages);
  return config;
}

function glModule() {
  const source=utf8.decode(read(fileURLToPath(new URL('../web/webgl2.mjs',import.meta.url))));
  const signature='export function createWebGL2(';
  check(source.includes(signature),'Missing shared WebGL2 renderer');
  return "'use strict';\n"+source.replace(signature,'function createWebGL2(')+'\nmodule.exports={createWebGL2};\n';
}

function boot(platform,config,layout={}) {
  const api=platform==='wechat'?'wx':'tt';
  const fallback=config.backend==='webgpu'?'':",require('./webgl2.js').createWebGL2";
  const packages=layout.packages || [];
  const gameplay=layout.gameplay || 'gameplay.js';
  check(/^(?:pkg[1-9][0-9]?\/)?gameplay\.js$/.test(gameplay),'Invalid gameplay path');
  const lines=[
    "'use strict';",
    'const config='+JSON.stringify(config)+';',
  ];
  if (!packages.length) {
    check(config.subpackages===undefined,'Unexpected subpackage metadata');
    lines.push("Promise.resolve().then(()=>require('./gameplay.js')())");
  } else {
    check(config.subpackages,'Missing subpackage metadata');
    for (const name of packages) check(typeof name==='string' && /^pkg[1-9][0-9]?$/.test(name),'Invalid subpackage name');
    const meta=normalizeSubpackageMeta(config.subpackages);
    for (const name of meta.core) check(packages.includes(name),'Core subpackage is not declared');
    const initial=meta.loading==='eager' ? packages : meta.core;
    lines.push('function createLoader(names){');
    lines.push('  const state=Object.create(null),done=Object.create(null);');
    lines.push('  if (names.length && typeof '+api+".showLoading==='function') { try {"+api+".showLoading({title:'加载中',mask:true});} catch(error){} }");
    lines.push('  let hidden=false;');
    lines.push('  function hide(){ if (hidden) return; hidden=true; if (typeof '+api+".hideLoading==='function') { try {"+api+'.hideLoading();} catch(error){} } }');
    lines.push('  function load(name){');
    lines.push("    if (names.indexOf(name)<0) return Promise.reject(Error('Unknown subpackage: '+name));");
    lines.push('    if (state[name]) return state[name];');
    lines.push('    state[name]=new Promise(function(resolve,reject){');
    lines.push("      if (typeof "+api+".loadSubpackage!=='function') { done[name]=true; resolve(); return; }");
    lines.push('      let attempts=0,settled=false;');
    lines.push('      function attempt(){');
    lines.push('        attempts++; let pending=true;');
    lines.push('        try {');
    lines.push('          '+api+'.loadSubpackage({name:name,success:function(){ if (settled) return; settled=true; done[name]=true; resolve(); },fail:function(error){ if (!pending||settled) return; pending=false; if (attempts<2) { attempt(); return; } settled=true; reject(Error(\'Cannot load subpackage \'+name+\': \'+String(error&&(error.errMsg||error)||\'failed\'))); }});');
    lines.push('        } catch(error) {');
    lines.push('          if (!pending||settled) return; pending=false; if (attempts<2) { attempt(); return; } settled=true; reject(error);');
    lines.push('        }');
    lines.push('      }');
    lines.push('      attempt();');
    lines.push('    });');
    lines.push('    state[name].catch(function(){ delete state[name]; });');
    lines.push('    return state[name];');
    lines.push('  }');
    lines.push('  load.load=load;');
    lines.push('  load.packages=names.slice();');
    lines.push('  load.loaded=function(){ return names.filter(function(name){ return !!done[name]; }); };');
    lines.push('  load.isLoaded=function(name){ return !!done[name]; };');
    lines.push('  load.hide=hide;');
    lines.push('  load.prefetch=function(concurrency){');
    lines.push('    const queue=names.filter(function(name){ return !state[name]; });');
    lines.push('    const count=Math.max(1,Math.min(concurrency||2,queue.length));');
    lines.push('    function worker(){ const name=queue.shift(); if (!name) return Promise.resolve();');
    lines.push('      return load(name).catch(function(){ return undefined; }).then(worker); }');
    lines.push('    const workers=[]; for (let i=0;i<count;i++) workers.push(worker());');
    lines.push('    return Promise.all(workers);');
    lines.push('  };');
    lines.push('  return load;');
    lines.push('}');
    lines.push('const loader=createLoader('+JSON.stringify(packages)+');');
    lines.push('Promise.all('+JSON.stringify(initial)+'.map(function(name){ return loader.load(name); }))');
    lines.push("  .then(()=>Promise.resolve().then(()=>require('./"+gameplay+"')()))");
    lines.push("  .then(game=>require('./runtime.js').start("+api+",game,config"+fallback+",loader))");
    lines.push("  .then(session=>{GameGlobal.BlackEngine=session;})");
    lines.push("  .catch(error=>{");
    lines.push("    loader.hide();");
    lines.push("    const message=String(error);");
    lines.push("    GameGlobal.BlackEngineError=message;");
    lines.push("    console.error('BlackEngine startup failed',message);");
    lines.push("    if (typeof "+api+".showModal==='function') "+api+".showModal({title:'BlackEngine',content:message,showCancel:false});");
    lines.push("    throw error;");
    lines.push("  });");
    lines.push('');
    return lines.join('\n');
  }
  lines.push(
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
  );
  return lines.join('\n');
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
function walkFiles(dir) {
  const out=[];
  function walk(abs,rel) {
    const info=lstatSync(abs);
    check(!info.isSymbolicLink() && (info.isDirectory() || (info.isFile() && info.nlink===1)),
      'Invalid or linked package path: '+(rel || dir));
    if (info.isDirectory()) {
      for (const name of readdirSync(abs)) {
        check(name && name!=='.' && name!=='..' && !name.includes('\\'),'Invalid package path: '+name);
        walk(join(abs,name),rel ? rel+'/'+name : name);
      }
    } else out.push(rel);
  }
  walk(dir,'');
  return out.sort();
}
const json = obj=>JSON.stringify(obj,null,2)+'\n';
// Deterministic manifest for remote assets. Keys are relative to remote/ and
// sorted; version is the SHA-256 of all path/size/hash lines plus any BEAB
// bundle archive rows, so publishing a new bundle invalidates the old manifest.
export function buildRemoteManifest(files, bundleRows=[]) {
  const entries=[...files.entries()]
    .filter(([path])=>isRemotePath(path) && path!=='remote/manifest.json')
    .map(([path,data])=>[path.slice(7),Buffer.isBuffer(data)?data:Buffer.from(data)])
    .sort((a,b)=>a[0]<b[0]?-1:a[0]>b[0]?1:0);
  const out={};
  const version=createHash('sha256');
  for (const [rel,data] of entries) {
    check(rel && !rel.startsWith('/') && !rel.includes('\\') && !rel.split('/').includes('..'),'Invalid remote file path: '+rel);
    const sha256=createHash('sha256').update(data).digest('hex');
    out[rel]={size:data.length,sha256};
    version.update(rel+'\0'+data.length+'\0'+sha256+'\n');
  }
  const bundles=(bundleRows||[]).map(row=>({
    name:row.name,path:row.path,size:row.size,sha256:row.sha256,files:[...row.files].sort()
  })).sort((a,b)=>a.name<b.name?-1:a.name>b.name?1:0);
  const seen=new Set();
  for (const row of bundles) {
    check(/^[A-Za-z0-9_.-]{1,80}$/.test(row.name) && !seen.has(row.name) &&
      /^bundles\/[A-Za-z0-9_.-]{1,80}\.assetbundle$/.test(row.path) &&
      Number.isInteger(row.size) && row.size>0 &&
      typeof row.sha256==='string' && /^[0-9a-f]{64}$/.test(row.sha256) &&
      Array.isArray(row.files) && row.files.length>=1,'Invalid remote bundle metadata');
    seen.add(row.name);
    for (const rel of row.files) check(Object.prototype.hasOwnProperty.call(out,rel),'Remote bundle unknown file: '+rel);
    version.update('bundle\0'+row.name+'\0'+row.path+'\0'+row.size+'\0'+row.sha256+'\0'+row.files.join('\0')+'\n');
  }
  const manifest={format:'be.remote-manifest/1',version:version.digest('hex'),files:out};
  if (bundles.length) manifest.bundles=bundles;
  return manifest;
}

// Pack remote logical files into WeChat-compatible BEAB AssetBundle archives.
// Runtime keeps the logical remote paths in config; manifest.bundles maps each
// path to its downloadable archive, which is verified and extracted once.
function applyRemoteBundles(files, entries, remoteKeys, activePlan) {
  const logical=new Map();
  for (const [path,data] of files) {
    if (isRemotePath(path) && path!=='remote/manifest.json') logical.set(path,Buffer.isBuffer(data)?data:Buffer.from(data));
  }
  if (!logical.size) return files;
  const groups=new Map(), assigned=new Set();
  const entryByAddress=new Map();
  for (const entry of entries) {
    if (!remoteKeys.has(entry.key)) continue;
    const address=addressForKey(entry.key);
    if (address) entryByAddress.set(address,entry);
  }
  if (activePlan) {
    for (const bundle of activePlan.bundles.values()) {
      if (bundle.package!=='remote') continue;
      const members=[];
      for (const address of bundle.assets) {
        const entry=entryByAddress.get(address);
        if (!entry) continue;
        const path='remote/'+entry.path;
        if (logical.has(path) && !assigned.has(path)) { members.push(path); assigned.add(path); }
      }
      if (members.length) {
        const base=bundle.name.replace(/[^A-Za-z0-9_.-]/g,'_').slice(0,64) || 'remote';
        let name=base;
        for (let i=2;groups.has(name);i++) name=base.slice(0,60)+'_'+i;
        groups.set(name,members.sort());
      }
    }
  }
  // No authoritative plan: separate boot from deferred audio/HD. Use the
  // same default classification as SmartPack, on the actual exporter keys.
  if (!activePlan) {
    for (const [address,entry] of entryByAddress) {
      const group=defaultAssetGroup(address);
      if (!['boot','audio','hd'].includes(group)) continue;
      const path='remote/'+entry.path;
      if (!logical.has(path) || assigned.has(path)) continue;
      const name='remote_'+group;
      if (!groups.has(name)) groups.set(name,[]);
      groups.get(name).push(path); assigned.add(path);
    }
  }
  const extra=[...logical.keys()].filter(path=>!assigned.has(path)).sort();
  if (extra.length) {
    let name='remote_bundle';
    for (let i=2;groups.has(name);i++) name='remote_bundle_'+i;
    groups.set(name,extra);
  }
  const out=new Map(files);
  const rows=[];
  for (const [name,paths] of [...groups.entries()].sort((a,b)=>a[0]<b[0]?-1:a[0]>b[0]?1:0)) {
    const members=new Map();
    for (const path of paths) { members.set(path.slice(7),logical.get(path)); out.delete(path); }
    const archive=encodeAssetBundle(name,members);
    const localPath='remote/bundles/'+name+'.assetbundle';
    out.set(localPath,archive);
    rows.push({name,path:'bundles/'+name+'.assetbundle',size:archive.length,
      sha256:createHash('sha256').update(archive).digest('hex'),files:[...members.keys()].sort()});
  }
  const manifest=buildRemoteManifest(logical,rows);
  out.set('remote/manifest.json',Buffer.from(json(manifest)));
  return out;
}
const mib = bytes => (bytes/1048576).toFixed(2)+' MiB';

// Check a pristine export before IDE import (the IDE may then add its own private files).
export function inspect(dir,platform) {
  check(platform==='wechat' || platform==='douyin','Unknown mini-game platform');
  const root=lstatSync(dir);
  check(root.isDirectory() && !root.isSymbolicLink(),'Expected plain directory: '+dir);
  let bytes=0,files=0,indepBytes=0,remoteBytes=0;
  const hash=createHash('sha256');
  const loaded=new Map(), logicalRemote=new Map();
  function load(name) {
    check(typeof name==='string' && name && !name.startsWith('/') && !name.includes('\\') &&
      !name.split('/').includes('..'),'Invalid package path: '+name);
    if (logicalRemote.has(name)) return logicalRemote.get(name);
    check(!loaded.has(name),'Duplicate package file: '+name);
    const data=read(join(dir,name));
    loaded.set(name,data);
    if (isRemotePath(name)) {
      remoteBytes+=data.length;
    } else {
      bytes+=data.length;
      check(bytes<=budget,'Mini-game export exceeds 16 MiB raw budget');
      if (isIndepPath(name)) indepBytes+=data.length;
    }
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
  const metadata=utf8.decode(load('project.config.json'));
  const projectMeta=JSON.parse(metadata);
  const gameMetadata=utf8.decode(load('game.json'));
  const gameMeta=JSON.parse(gameMetadata);
  check(projectMeta && typeof projectMeta==='object' && !Array.isArray(projectMeta),'Invalid project configuration');
  check(gameMeta && typeof gameMeta==='object' && !Array.isArray(gameMeta),'Invalid game configuration');
  const packages=[];
  let independent=false;
  if (gameMeta.subpackages!==undefined) {
    check(Array.isArray(gameMeta.subpackages) && gameMeta.subpackages.length>=1 && gameMeta.subpackages.length<=64,
      'Invalid game configuration');
    gameMeta.subpackages.forEach((p,index)=>{
      check(p && typeof p==='object' && !Array.isArray(p),'Invalid game configuration');
      if (p.independent===true) {
        check(!independent && p.name==='indep' && p.root==='indep/' && Object.keys(p).length===3 &&
          index===gameMeta.subpackages.length-1,'Invalid game configuration');
        independent=true;
        return;
      }
      check(!independent && Object.keys(p).length===2 &&
        typeof p.name==='string' && /^pkg[1-9][0-9]?$/.test(p.name) && p.root===p.name+'/','Invalid game configuration');
      packages.push(p.name);
    });
    check(new Set(packages).size===packages.length,'Invalid game configuration');
  }
  let gameplayPath='gameplay.js';
  if (!existsSync(join(dir,'gameplay.js'))) {
    gameplayPath=null;
    for (const name of packages) {
      if (existsSync(join(dir,name,'gameplay.js'))) { gameplayPath=name+'/gameplay.js'; break; }
    }
    check(gameplayPath,'Missing gameplay.js');
  }
  const config=gameConfig({platform,width,height,post,backend,ui:parsed.ui},audio,
    hd===undefined ? null : hd,
    {atlas:parsed.atlas===undefined ? 'assets/sprites.png' : parsed.atlas,
     atlasBytes:parsed.atlasBytes===undefined ? 'assets/sprites.bin' : parsed.atlasBytes},
    parsed.subpackages,parsed.remote);
  if (!packages.length) {
    check(parsed.subpackages===undefined,'Unexpected subpackage metadata');
  } else {
    check(config.subpackages,'Missing subpackage metadata');
    const corePaths=[config.atlas,config.atlasBytes,gameplayPath];
    const coreDerived=packages.filter(name=>corePaths.some(path=>packageOf(path)===name));
    check(config.subpackages.core.length===coreDerived.length &&
      config.subpackages.core.every((name,index)=>name===coreDerived[index]),
      'Invalid subpackage core list');
  }
  check(entry===boot(platform,config,{packages,gameplay:gameplayPath}),
    'Entry does not match host or resource references');
  const projectConfig=(projectMeta.libVersion!==undefined || projectMeta.setting!==undefined)
    ? {...(projectMeta.libVersion!==undefined ? {libVersion:projectMeta.libVersion} : {}),
       ...(projectMeta.setting!==undefined ? {setting:projectMeta.setting} : {})}
    : undefined;
  const {game,project}=options({platform,title:projectMeta.projectname,appid:projectMeta.appid,
    width,height,orientation:gameMeta.deviceOrientation,showStatusBar:gameMeta.showStatusBar,
    resizable:gameMeta.resizable,networkTimeout:gameMeta.networkTimeout,projectConfig:platform==='wechat'?projectConfig:undefined,packages,independent,
    remote:parsed.remote});
  check(metadata===json(project) && gameMetadata===json(game),'Invalid project/game configuration');
  let remoteManifest=null, remoteBundlePaths=new Set();
  if (config.remote && existsSync(join(dir,'remote','manifest.json'))) {
    const raw=load('remote/manifest.json');
    try { remoteManifest=JSON.parse(utf8.decode(raw)); } catch (error) { check(false,'Invalid remote manifest JSON'); }
    check(remoteManifest && remoteManifest.format==='be.remote-manifest/1' &&
      typeof remoteManifest.version==='string' && /^[0-9a-f]{64}$/.test(remoteManifest.version) &&
      remoteManifest.files && typeof remoteManifest.files==='object' && !Array.isArray(remoteManifest.files),
      'Invalid remote manifest');
    if (remoteManifest.bundles!==undefined) {
      check(Array.isArray(remoteManifest.bundles) && remoteManifest.bundles.length>=1 &&
        remoteManifest.bundles.length<=64,'Invalid remote bundle metadata');
      const seenNames=new Set(), seenFiles=new Set();
      for (const row of remoteManifest.bundles) {
        check(row && typeof row==='object' && !Array.isArray(row) &&
          /^[A-Za-z0-9_.-]{1,80}$/.test(String(row.name||'')) && !seenNames.has(row.name) &&
          /^bundles\/[A-Za-z0-9_.-]{1,80}\.assetbundle$/.test(String(row.path||'')) &&
          Number.isInteger(row.size) && row.size>0 &&
          typeof row.sha256==='string' && /^[0-9a-f]{64}$/.test(row.sha256) &&
          Array.isArray(row.files) && row.files.length>=1,'Invalid remote bundle metadata');
        seenNames.add(row.name);
        const local='remote/'+row.path;
        check(!remoteBundlePaths.has(local),'Duplicate remote bundle path: '+local);
        remoteBundlePaths.add(local);
        const archive=load(local);
        check(archive.length===row.size,'Remote bundle size mismatch: '+row.path);
        check(createHash('sha256').update(archive).digest('hex')===row.sha256,'Remote bundle checksum mismatch: '+row.path);
        const bundle=openAssetBundle(archive);
        check(bundle.name===row.name && bundle.files.length===row.files.length,'Remote bundle metadata mismatch: '+row.name);
        const byPath=new Map(bundle.files.map(f=>[f.path,f]));
        for (const rel of row.files) {
          check(!seenFiles.has(rel) && byPath.has(rel),'Remote bundle file membership mismatch: '+rel);
          seenFiles.add(rel);
          const meta=remoteManifest.files[rel], entry=byPath.get(rel);
          check(meta && meta.size===entry.size && meta.sha256===entry.sha256,
            'Remote bundle file manifest mismatch: '+rel);
          logicalRemote.set('remote/'+rel,bundle.read(rel));
        }
      }
    }
  }
  const gl=config.backend!=='webgpu';
  if (gl) check(script('webgl2.js')===glModule(),'Unexpected runtime: webgl2.js');
  for (const name of hosts) {
    check(script(name)===utf8.decode(read(join(runtime,name))), 'Unexpected runtime: '+name);
  }
  const code=script(gameplayPath);
  const gameplayData=loaded.get(gameplayPath);
  for (const symbol of ['createBlackEngineGame','_BEGameInit','_BEGameCreate','_BEGameFrame','_BEGameSprites','_BEGameDestroy','HEAPF32']) {
    check(code.includes(symbol),'Missing gameplay symbol: '+symbol);
  }
  check(!/\b(?:require|eval|import)\s*\(|\bnew\s+Function\s*\(/.test(code),'External or dynamic loader in generated gameplay');
  const expected=new Set(['project.config.json','game.json','game.js',...hosts,gameplayPath]);
  for (const p of gameMeta.subpackages||[]) { if (p.independent) continue; const entry=p.root.replace(/\/$/,'')+'/game.js'; expected.add(entry); script(entry); }
  if (gl) expected.add('webgl2.js');
  const expectedRemotePhysical=new Set(remoteBundlePaths);
  const remoteFiles=new Set();
  function register(path,label) {
    check(typeof path==='string' && path && !path.startsWith('/') && !path.includes('\\') &&
      !path.split('/').includes('..'),label);
    if (isRemotePath(path)) {
      check(config.remote,label);
      check(/^remote\/assets\/(?:sprites\.(?:png|bin)|[1-9][0-9]{0,4}\.wav|hd\/[0-9]+\.(?:png|jpg))$/.test(path),label);
      remoteFiles.add(path);
      return;
    }
    check(!isIndepPath(path),label);
    const pkg=packageOf(path);
    check(!pkg || packages.includes(pkg),label);
    expected.add(path);
  }
  check(audio && typeof audio==='object' && !Array.isArray(audio) && Object.keys(audio).length<=64, 'Invalid audio table');
  for (const [id,path] of Object.entries(audio)) {
    check(/^[1-9][0-9]{0,4}$/.test(id) && Number(id)<=65535 && typeof path==='string' &&
      new RegExp('^(?:(?:pkg[1-9][0-9]?|remote|indep)\\/)?assets/'+id+'\\.wav$').test(path),'Invalid cue reference');
    register(path,'Invalid cue reference');
    const clip=load(path);
    check(clip.length>=48 && clip.length%4===0 && waveHeader(clip.length-44).equals(clip.subarray(0,44)), 'Invalid WAV cue: '+id);
  }
  const scenePath='assets/main.scene.json';
  register(scenePath,'Invalid scene reference');
  const scene=JSON.parse(utf8.decode(load(scenePath)));
  check(scene?.format==='be.scene/1' && scene.nodes?.length>0, 'Missing main scene');
  if (config.hd) {
    for (const file of config.hd.files) {
      register(file,'Invalid HD layer path');
      const data=load(file);
      const name=file.split('/').pop();
      const dims=name.endsWith('.png')
        ? (()=>{const png=fromPng(data);return {width:png.readUInt32LE(4),height:png.readUInt32LE(8)};})()
        : jpegSize(data);
      check(dims.width===config.hd.width && dims.height===config.hd.height,'HD layer dimensions mismatch: '+file);
    }
  }
  register(config.atlas,'Invalid atlas resource references');
  register(config.atlasBytes,'Invalid atlas resource references');
  const atlas=fromPng(load(config.atlas));
  check(atlas.readUInt32LE(4)===512 && atlas.readUInt32LE(8)===512,'Invalid atlas dimensions');
  check(load(config.atlasBytes).equals(atlas.subarray(12)),'RGBA atlas mismatch');
  if (config.remote && remoteFiles.size>0) {
    const manifestPath='remote/manifest.json';
    expected.add(manifestPath);
    check(remoteManifest,'Missing remote manifest');
    const localRemote=new Map();
    for (const path of remoteFiles) {
      const data=logicalRemote.has(path) ? logicalRemote.get(path) : loaded.get(path);
      check(data && data.length>0,'Missing remote asset for manifest: '+path);
      localRemote.set(path,data);
    }
    const bundles=remoteManifest.bundles!==undefined ? remoteManifest.bundles : [];
    if (bundles.length) {
      for (const local of expectedRemotePhysical) expected.add(local);
      const expectedManifest=buildRemoteManifest(localRemote,bundles);
      check(remoteManifest.format===expectedManifest.format && remoteManifest.version===expectedManifest.version &&
        JSON.stringify(remoteManifest.files)===JSON.stringify(expectedManifest.files) &&
        JSON.stringify(remoteManifest.bundles)===JSON.stringify(expectedManifest.bundles),
        'Remote manifest does not match remote assets');
    } else {
      const expectedManifest=buildRemoteManifest(localRemote);
      const files=remoteManifest.files;
      check(remoteManifest.format===expectedManifest.format && remoteManifest.version===expectedManifest.version &&
        files && typeof files==='object' && !Array.isArray(files) &&
        Object.keys(files).length===Object.keys(expectedManifest.files).length &&
        Object.keys(expectedManifest.files).every(name=>files[name] &&
          files[name].size===expectedManifest.files[name].size &&
          files[name].sha256===expectedManifest.files[name].sha256),
        'Remote manifest does not match remote assets');
    }
  }
  const usedPackages=new Set();
  for (const path of expected) {
    const pkg=packageOf(path);
    if (pkg) usedPackages.add(pkg);
  }
  for (const name of packages) check(usedPackages.has(name),'Empty subpackage: '+name);
  const indExpected=new Set();
  if (independent) {
    const indEntry=script('indep/game.js');
    const indLine=indEntry.match(/^const config=(.+);$/m);
    check(indLine,'Missing independent entry config');
    const indAudio={};
    for (const [id,path] of Object.entries(config.audio)) indAudio[id]=relocalize(path);
    const indHd=config.hd ? {...config.hd,files:config.hd.files.map(relocalize)} : null;
    const indConfig=gameConfig({platform,width,height,post,backend,ui:config.ui},indAudio,indHd,
      {atlas:relocalize(config.atlas),atlasBytes:relocalize(config.atlasBytes)},null,config.remote);
    check(indEntry===boot(platform,indConfig,{packages:[],gameplay:'gameplay.js'}),
      'Independent entry does not match host or resource references');
    indExpected.add('indep/game.js');
    for (const name of [...hosts,...(gl?['webgl2.js']:[])]) indExpected.add('indep/'+name);
    indExpected.add('indep/gameplay.js');
    indExpected.add('indep/assets/main.scene.json');
    function registerInd(path) {
      check(typeof path==='string' && path,'Invalid independent resource reference');
      if (isRemotePath(path)) { check(config.remote,'Invalid independent resource reference'); return; }
      check(isIndepPath(path),'Invalid independent resource reference');
      indExpected.add(path);
    }
    registerInd(indConfig.atlas);
    registerInd(indConfig.atlasBytes);
    for (const path of Object.values(indConfig.audio)) registerInd(path);
    if (indConfig.hd) for (const path of indConfig.hd.files) registerInd(path);
    for (const path of indExpected) if (path!=='indep/game.js') load(path);
    const localByRel=new Map();
    for (const path of expected) {
      if (path==='project.config.json' || path==='game.json' || path==='game.js') continue;
      const rel=stripPackagePath(path);
      check(!localByRel.has(rel),'Ambiguous local package resource: '+rel);
      localByRel.set(rel,loaded.get(path));
    }
    for (const path of indExpected) {
      if (path==='indep/game.js') continue;
      const rel=path.slice('indep/'.length);
      const original=localByRel.get(rel);
      check(original && loaded.get(path).equals(original),'Independent resource drift: '+path);
    }
    const indCode=utf8.decode(loaded.get('indep/gameplay.js'));
    check(loaded.get('indep/gameplay.js').equals(gameplayData),'Independent gameplay drift');
    for (const symbol of ['createBlackEngineGame','_BEGameInit','_BEGameCreate','_BEGameFrame','_BEGameSprites','_BEGameDestroy','HEAPF32']) {
      check(indCode.includes(symbol),'Missing independent gameplay symbol: '+symbol);
    }
    check(!/\b(?:require|eval|import)\s*\(|\bnew\s+Function\s*\(/.test(indCode),'External or dynamic loader in independent gameplay');
  }
  const expectedAll=new Set([...expected,...(remoteManifest && remoteManifest.bundles ? [] : remoteFiles),...indExpected]);
  const actual=walkFiles(dir);
  const expectedList=[...expectedAll].sort();
  check(actual.length===expectedList.length && actual.every((name,index)=>name===expectedList[index]),
    'Missing or unexpected package files: '+dir);
  check(expectedList.length===loaded.size && expectedList.every(name=>loaded.has(name)),
    'Incomplete package inspection');
  const hard=platformHardLimits(platform);
  const packageSizes=new Map();
  let subBytes=0;
  for (const [name,data] of loaded) {
    if (isRemotePath(name) || isIndepPath(name)) continue;
    const pkg=packageOf(name);
    if (pkg) { packageSizes.set(pkg,(packageSizes.get(pkg)||0)+data.length); subBytes+=data.length; }
  }
  const mainBytes=bytes-subBytes-indepBytes;
  check(bytes<=hard.totalBytes, `Mini-game total package ${mib(bytes)} exceeds ${platform} limit ${mib(hard.totalBytes)}`);
  check(mainBytes<=hard.mainBytes, `Mini-game main package ${mib(mainBytes)} exceeds ${platform} limit ${mib(hard.mainBytes)}`);
  check(packages.length+(independent?1:0)<=hard.maxPackages,
    `Mini-game subpackage count ${packages.length+(independent?1:0)} exceeds ${platform} limit ${hard.maxPackages}`);
  for (const [name,size] of packageSizes) {
    check(size<=hard.packageBytes, `Mini-game subpackage ${name} ${mib(size)} exceeds ${platform} limit ${mib(hard.packageBytes)}`);
  }
  if (independent) check(indepBytes<=hard.independentBytes,
    `Mini-game independent package ${mib(indepBytes)} exceeds ${platform} limit ${mib(hard.independentBytes)}; enable remote assets to shrink the local game`);
  return {platform,backend:config.backend,post,localOnly:!projectMeta.appid,files,bytes,sha256:hash.digest('hex'),
    hdLayers:config.hd?config.hd.files.length:0,subpackages:packages.length,independent,mainBytes,remoteBytes};
}

function measureFiles(files) {
  const packageSizes=new Map();
  let bytes=0,subBytes=0,indepBytes=0,remoteBytes=0;
  for (const [path,data] of files) {
    if (isRemotePath(path)) { remoteBytes+=data.length; continue; }
    bytes+=data.length;
    if (isIndepPath(path)) { indepBytes+=data.length; continue; }
    const pkg=packageOf(path);
    if (pkg) { packageSizes.set(pkg,(packageSizes.get(pkg)||0)+data.length); subBytes+=data.length; }
  }
  return {bytes,mainBytes:bytes-subBytes-indepBytes,packageSizes,indepBytes,remoteBytes};
}
function planSubpackages(entries,limits,fixedBytes) {
  const movable=entries.filter(entry=>entry.movable);
  if (!movable.length) throw Error('No movable files for subpackages');
  const mainLimit=limits.mainBytes-4096; // reserve room for package metadata and boot code growth
  const totalMovable=movable.reduce((sum,entry)=>sum+entry.data.length,0);
  const moved=[];
  let mainBytes=fixedBytes+totalMovable;
  // Optional assets leave the main package first: core gameplay/atlas stay local
  // until their own size makes that impossible.
  for (const entry of movable.filter(entry=>entry.kind==='optional')) {
    moved.push(entry);
    mainBytes-=entry.data.length;
  }
  if (mainBytes>mainLimit) {
    const core=movable.filter(entry=>entry.kind==='core')
      .sort((a,b)=>b.data.length-a.data.length || a.path.localeCompare(b.path));
    for (const entry of core) {
      if (mainBytes<=mainLimit) break;
      moved.push(entry);
      mainBytes-=entry.data.length;
    }
  }
  check(mainBytes<=mainLimit,
    `Mini-game main package ${mib(mainBytes)} exceeds limit ${mib(limits.mainBytes)} even after moving all movable resources`);
  const sorted=[...moved].sort((a,b)=>b.data.length-a.data.length || a.path.localeCompare(b.path));
  const binned=[];
  const placement={};
  const corePackages=new Set();
  for (const item of sorted) {
    check(item.data.length<=limits.packageBytes,
      `Mini-game file ${item.path} (${mib(item.data.length)}) exceeds subpackage limit ${mib(limits.packageBytes)}`);
    let bin=binned.find(candidate=>candidate.load+item.data.length<=limits.packageBytes);
    if (!bin) {
      check(binned.length<limits.maxPackages,
        `Mini-game subpackage count ${binned.length+1} exceeds limit ${limits.maxPackages}`);
      bin={name:'pkg'+(binned.length+1),load:0};
      binned.push(bin);
    }
    bin.load+=item.data.length;
    placement[item.key]=bin.name+'/'+item.path;
    if (item.kind==='core') corePackages.add(bin.name);
  }
  return {placement,packages:binned.map(bin=>bin.name),
    corePackages:binned.map(bin=>bin.name).filter(name=>corePackages.has(name))};
}
function checkPackageLimits(measured,limits,platform) {
  check(measured.bytes<=limits.totalBytes,
    `Mini-game total package ${mib(measured.bytes)} exceeds ${platform} limit ${mib(limits.totalBytes)}`);
  check(measured.mainBytes<=limits.mainBytes,
    `Mini-game main package ${mib(measured.mainBytes)} exceeds limit ${mib(limits.mainBytes)}`);
  const count=measured.packageSizes.size+(measured.indepBytes>0?1:0);
  check(count<=limits.maxPackages,
    `Mini-game subpackage count ${count} exceeds limit ${limits.maxPackages}`);
  for (const [name,size] of measured.packageSizes) {
    check(size<=limits.packageBytes, `Mini-game subpackage ${name} ${mib(size)} exceeds limit ${mib(limits.packageBytes)}`);
  }
  if (measured.indepBytes>0) check(measured.indepBytes<=limits.independentBytes,
    `Mini-game independent package ${mib(measured.indepBytes)} exceeds ${platform} limit ${mib(limits.independentBytes)}; enable remote assets to shrink the local game`);
}

export function assemble(stage,dir,outputOptions={}) {
  exactFiles(dir,[]);
  const opts=JSON.parse(utf8.decode(read(join(stage,'export.json'),16384)));
  const {platform}=opts;
  check(platform==='wechat' || platform==='douyin','Unknown mini-game platform');
  options(opts);
  const remote=opts.remote===undefined || opts.remote===null ? null : normalizeRemote(opts.remote);
  const baseConfig=gameConfig(opts,{},null,{},null,remote);
  const residentLayers=normalizeHdResidentLayers(opts.hdResidentLayers,opts.backend,opts.hd!==false);
  const plan=subpackagePlanLimits(opts.subpackages,platform);
  let hdBase=null;
  const hdStage=join(stage,'hd');
  if (existsSync(hdStage) && opts.hd===false) throw Error('HD layer pack conflicts with disabled hd setting');
  const entries=[];
  const atlas=read(join(stage,'atlas.betex'));
  entries.push({key:'atlas',path:'assets/sprites.png',data:encodeAtlas(atlas),movable:true,kind:'core'});
  entries.push({key:'atlasBytes',path:'assets/sprites.bin',data:Buffer.from(atlas.subarray(12)),movable:true,kind:'core'});
  if (!outputOptions.assetsOnly) {
    entries.push({key:'scene',path:'assets/main.scene.json',data:read(join(stage,'main.scene')),movable:false});
    entries.push({key:'gameplay',path:'gameplay.js',
      data:Buffer.from(factory(utf8.decode(read(join(stage,'gameplay.js'))))),movable:true,kind:'core'});
  }
  const audioKeys=[];
  const bank=join(stage,'audio.beaudio');
  if (existsSync(bank)) {
    const raw=read(bank);
    let offset=12;
    for (const clip of decodeBank(raw)) {
      const length=clip.left.length*4;
      const key='audio:'+clip.id;
      entries.push({key,path:'assets/'+clip.id+'.wav',
        data:Buffer.concat([waveHeader(length),raw.subarray(offset+8,offset+8+length)]),movable:true,kind:'optional'});
      audioKeys.push({id:clip.id,key});
      offset+=8+length;
    }
  }
  if (existsSync(hdStage)) {
    const manifest=JSON.parse(utf8.decode(read(join(hdStage,'manifest.json'),4096)));
    check(manifest && manifest.format==='be.hdmini/1' && Object.keys(manifest).length===5 &&
      Number.isInteger(manifest.layers) && manifest.layers>=1 && manifest.layers<=64 &&
      Number.isInteger(manifest.width) && Number.isInteger(manifest.height) &&
      manifest.width>=8 && manifest.height>=8 && manifest.width<=4096 && manifest.height<=4096 &&
      Array.isArray(manifest.files) && manifest.files.length===manifest.layers,'Invalid HD layer manifest');
    exactFiles(hdStage,[...manifest.files,'manifest.json']);
    const keys=[];
    for (let i=0;i<manifest.layers;i++) {
      const name=manifest.files[i];
      check(typeof name==='string' && /^[0-9]+\.(png|jpg)$/.test(name) &&
        name.split('.')[0]===String(i),'Invalid HD layer file name');
      const bytes=read(join(hdStage,name));
      if (name.endsWith('.png')) fromPng(bytes);
      else {
        const dims=jpegSize(bytes);
        check(dims.width===manifest.width && dims.height===manifest.height,'HD layer dimensions mismatch: '+name);
      }
      const key='hd:'+i;
      entries.push({key,path:'assets/hd/'+i+name.slice(name.indexOf('.')),data:bytes,movable:true,kind:'optional'});
      keys.push(key);
    }
    hdBase={width:manifest.width,height:manifest.height,keys};
  }
  if (residentLayers!==undefined) {
    check(hdBase && residentLayers<=hdBase.keys.length,'hdResidentLayers requires cooked HD layers and cannot exceed their count');
    hdBase.residentLayers=residentLayers;
  }
  if (!outputOptions.assetsOnly) {
    for (const name of hosts) entries.push({key:'host:'+name,path:name,data:read(join(runtime,name)),movable:false});
    if (baseConfig.backend!=='webgpu') entries.push({key:'gl',path:'webgl2.js',data:Buffer.from(glModule()),movable:false});
  }
  const keys=new Set(),entryPaths=new Set();
  for (const entry of entries) {
    check(!keys.has(entry.key),'Duplicate resource key: '+entry.key);
    check(!entryPaths.has(entry.path),'Duplicate resource path: '+entry.path);
    keys.add(entry.key);
    entryPaths.add(entry.path);
  }
  const byKey=new Map(entries.map(entry=>[entry.key,entry]));
  const remoteKeys=new Set();
  if (remote) {
    for (const entry of entries) {
      if ((entry.key==='atlas' || entry.key==='atlasBytes') && remote.assets.includes('atlas')) remoteKeys.add(entry.key);
      else if (entry.key.startsWith('audio:') && remote.assets.includes('audio')) remoteKeys.add(entry.key);
      else if (entry.key.startsWith('hd:') && remote.assets.includes('hd')) remoteKeys.add(entry.key);
    }
  }
  // Hot updates reuse the same encoders and group names without reading
  // gameplay or assembling a first package, bootstrap or IDE project.
  if (outputOptions.assetsOnly) {
    check(remote?.bundle && remoteKeys.size,'No remote AB assets selected');
    const input=new Map([...remoteKeys].map(key=>['remote/'+byKey.get(key).path,byKey.get(key).data]));
    const files=applyRemoteBundles(input,entries,remoteKeys,opts.assetPlan ? parseAssetPlan(opts.assetPlan) : null);
    const {remoteBytes}=measureFiles(files);
    check(remoteBytes<=budget,'Remote assets exceed the export budget');
    for (const [path,data] of files) {
      const target=join(dir,path);
      mkdirSync(dirname(target),{recursive:true});
      writeFileSync(target,data,{flag:'wx'});
    }
    return {platform,backend:opts.backend,remoteBytes};
  }
  function realize(placement,packages,corePackages,independent) {
    const pathOf=key=>placement[key] || (remoteKeys.has(key)?'remote/'+byKey.get(key).path:byKey.get(key).path);
    const audio={};
    for (const item of audioKeys) audio[item.id]=pathOf(item.key);
    const hd=hdBase ? {width:hdBase.width,height:hdBase.height,files:hdBase.keys.map(pathOf),
      ...(hdBase.residentLayers!==undefined?{residentLayers:hdBase.residentLayers}:{})} : null;
    const subMeta=packages.length ? {core:corePackages,loading:plan.loading,prefetch:plan.prefetch} : null;
    const config=gameConfig(opts,audio,hd,{atlas:pathOf('atlas'),atlasBytes:pathOf('atlasBytes')},subMeta,remote);
    const {project,game}=options({...opts,packages,independent,remote});
    const files=new Map();
    const add=(path,data)=>{
      check(!files.has(path),'Duplicate package path: '+path);
      files.set(path,data);
    };
    for (const entry of entries) add(pathOf(entry.key),entry.data);
    add('project.config.json',Buffer.from(json(project)));
    add('game.json',Buffer.from(json(game)));
    add('game.js',Buffer.from(boot(platform,config,{packages,gameplay:pathOf('gameplay')})));
    for (const name of packages) {
      const entry=name+'/game.js';
      if (!files.has(entry)) files.set(entry,Buffer.from("'use strict';\n"));
    }
    if (independent) {
      const indAudio={};
      for (const [id,path] of Object.entries(audio)) indAudio[id]=relocalize(path);
      const indHd=hd ? {...hd,files:hd.files.map(relocalize)} : null;
      const indConfig=gameConfig(opts,indAudio,indHd,
        {atlas:relocalize(config.atlas),atlasBytes:relocalize(config.atlasBytes)},null,remote);
      for (const entry of entries) if (!remoteKeys.has(entry.key)) add('indep/'+entry.path,entry.data);
      add('indep/game.js',Buffer.from(boot(platform,indConfig,{packages:[],gameplay:'gameplay.js'})));
    }
    if (config.remote && [...files.keys()].some(isRemotePath)) {
      add('remote/manifest.json',Buffer.from(json(buildRemoteManifest(files))));
    }
    return files;
  }
  const localEntries=entries.filter(entry=>!remoteKeys.has(entry.key));
  let placement={},packages=[],corePackages=[];
  let files=realize(placement,packages,corePackages,false);
  let measured=measureFiles(files);
  check(measured.bytes<=budget,'Mini-game export exceeds 16 MiB raw budget');
  check(measured.bytes<=plan.totalBytes,
    `Mini-game total package ${mib(measured.bytes)} exceeds ${platform} limit ${mib(plan.totalBytes)}`);
  const explicitPlan=opts.assetPlan!==undefined && opts.assetPlan!==null ? parseAssetPlan(opts.assetPlan) : null;
  // When no handwritten plan is present, generate a SmartPack plan directly
  // from the export asset list and optional dependency graph, then use it as
  // the authoritative placement before writing anything.
  const generatedSmartPlan=!explicitPlan && outputOptions.writePlan!==undefined && outputOptions.writePlan!==null
    ? buildSmartPlan(entries,remoteKeys,{
        graph:opts.assetPlanGraph,independent:plan.independent===true,
        mainBytes:plan.mainBytes,packageBytes:plan.packageBytes,maxPackages:plan.maxPackages
      })
    : null;
  const activePlan=explicitPlan || (generatedSmartPlan ? parseAssetPlan(generatedSmartPlan) : null);
  if (activePlan) {
    // Explicit blackengine.assetplan/1 overrides auto FFD placement and is
    // validated against remote config and every movable export resource.
    const exactPlan=validateExactExportPlan(activePlan, entries, remoteKeys, plan.independent===true);
    const forced=placementFor(exactPlan, entries, remoteKeys);
    placement=forced.placement;
    packages=forced.packages;
    corePackages=forced.corePackages;
    files=realize(placement,packages,corePackages,false);
    measured=measureFiles(files);
    check(measured.bytes<=budget,'Mini-game export exceeds 16 MiB raw budget');
  } else if (measured.mainBytes>plan.mainBytes) {
    if (plan.mode==='off' || !localEntries.some(entry=>entry.movable)) {
      throw Error(`Mini-game main package ${mib(measured.mainBytes)} exceeds limit ${mib(plan.mainBytes)}; enable subpackages or raise mainLimitMB`);
    }
    // Non-movable local entries (scene, runtime hosts, gl) also stay in main.
    const movableBytes=localEntries.filter(entry=>entry.movable).reduce((sum,entry)=>sum+entry.data.length,0);
    const fixedBytes=measured.mainBytes-movableBytes;
    const planned=planSubpackages(localEntries,plan,fixedBytes);
    placement=planned.placement;
    packages=planned.packages;
    corePackages=planned.corePackages;
    files=realize(placement,packages,corePackages,false);
    measured=measureFiles(files);
    check(measured.bytes<=budget,'Mini-game export exceeds 16 MiB raw budget');
  }
  if (plan.independent) {
    files=realize(placement,packages,corePackages,true);
    measured=measureFiles(files);
    check(measured.bytes<=budget,'Mini-game export exceeds 16 MiB raw budget');
  }
  if (remote && remote.bundle===true) {
    files=applyRemoteBundles(files,entries,remoteKeys,activePlan);
    measured=measureFiles(files);
    check(measured.bytes<=budget,'Mini-game export exceeds 16 MiB raw budget');
  }
  checkPackageLimits(measured,plan,platform);
  if (outputOptions.writePlan!==undefined && outputOptions.writePlan!==null) {
    const generated=generatedSmartPlan || buildAssetPlan(entries,remoteKeys,placement,{independent:plan.independent===true});
    const roundtrip=placementFor(parseAssetPlan(generated),entries,remoteKeys);
    const expectedPlacement={};
    for (const entry of entries) {
      if (!entry.movable || remoteKeys.has(entry.key)) continue;
      expectedPlacement[entry.key]=placement[entry.key] || entry.path;
    }
    const placementKeys=Object.keys(roundtrip.placement);
    check(placementKeys.length===Object.keys(expectedPlacement).length &&
      placementKeys.every(key=>roundtrip.placement[key]===expectedPlacement[key]) &&
      JSON.stringify(roundtrip.packages)===JSON.stringify(packages) &&
      JSON.stringify(roundtrip.corePackages)===JSON.stringify(corePackages),
      'Generated asset plan does not match export placement');
    writeFileSync(outputOptions.writePlan,json(generated),{flag:'wx'});
  }
  for (const [path,data] of files) {
    const target=join(dir,path);
    mkdirSync(dirname(target),{recursive:true});
    writeFileSync(target,data,{flag:'wx'});
  }
  return inspect(dir,platform);
}

if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  const [first,second,third,fourth]=process.argv.slice(2);
  console.log(JSON.stringify(first==='--inspect' ? inspect(second,third)
    : first==='--assets-only' ? assemble(second,third,{assetsOnly:true})
    : first==='--write-plan' ? assemble(second,third,{writePlan:fourth}) : assemble(first,second)));
}
