'use strict';
const {createRenderer,fit}=require('./webgpu.js');
const {validatePost}=require('./post.js');
const {sha256Hex,toBytes}=require('./sha256.js');
const {createManager}=require('./asset-manager.js');
const {openAssetBundle}=require('./asset-bundle.js');
const {selectBackend,probeWeChatHostAsync}=require('./backend_policy.js');

// The package entry supplies wx or tt and a ready, local Wang module.
// No browser globals, downloaded code, hidden canvas or synthetic gameplay.
function pkgOf(path) {
  const match=typeof path==='string' ? /^(pkg[1-9][0-9]?)\//.exec(path) : null;
  return match ? match[1] : null;
}
function isRemote(path) {
  return typeof path==='string' && path.startsWith('remote/');
}
function validateRemote(remote) {
  if (remote===undefined || remote===null) return null;
  const keys=remote && typeof remote==='object' && !Array.isArray(remote) ? Object.keys(remote) : [];
  if (keys.length<3 || keys.length>5 || !keys.every(k=>k==='baseUrl'||k==='cache'||k==='assets'||k==='manifest'||k==='bundle') ||
      typeof remote.baseUrl!=='string' || remote.baseUrl.length>512 ||
      !(/^https:\/\/[^/]+(?:\/[A-Za-z0-9._~-]+)*$/.test(remote.baseUrl) ||
        /^http:\/\/(?:127\.0\.0\.1|localhost|\[::1\])(?::[0-9]{1,5})?(?:\/[A-Za-z0-9._~-]+)*$/.test(remote.baseUrl)) ||
      typeof remote.cache!=='boolean' || !Array.isArray(remote.assets) || remote.assets.length<1 ||
      remote.assets.length>3 || !remote.assets.every(a=>a==='atlas'||a==='audio'||a==='hd') ||
      new Set(remote.assets).size!==remote.assets.length ||
      (remote.manifest!==undefined && typeof remote.manifest!=='boolean') ||
      (remote.bundle!==undefined && typeof remote.bundle!=='boolean'))
    throw Error('Invalid remote configuration');
  return remote;
}
function utf8Decode(bytes) {
  if (typeof TextDecoder==='function') return new TextDecoder('utf-8').decode(bytes);
  let out='';
  for (let i=0;i<bytes.length;i++) out+=String.fromCharCode(bytes[i]);
  return out;
}
function parseRemoteManifest(text) {
  let data;
  try { data=JSON.parse(text); } catch (error) { throw Error('Invalid remote manifest JSON'); }
  if (!data || data.format!=='be.remote-manifest/1' || typeof data.version!=='string' ||
      !/^[0-9a-f]{64}$/.test(data.version) || !data.files || typeof data.files!=='object' || Array.isArray(data.files))
    throw Error('Invalid remote manifest');
  const files={};
  for (const [name,entry] of Object.entries(data.files)) {
    if (!name || name.startsWith('/') || name.includes('\\') || name.split('/').includes('..') ||
        !entry || typeof entry!=='object' || !Number.isInteger(entry.size) || entry.size<0 ||
        typeof entry.sha256!=='string' || !/^[0-9a-f]{64}$/.test(entry.sha256))
      throw Error('Invalid remote manifest entry: '+name);
    files[name]={size:entry.size,sha256:entry.sha256};
  }
  const bundles=[], bundleByFile=new Map();
  if (data.bundles!==undefined) {
    if (!Array.isArray(data.bundles) || data.bundles.length<1 || data.bundles.length>64)
      throw Error('Invalid remote manifest bundles');
    const names=new Set();
    for (const row of data.bundles) {
      if (!row || typeof row!=='object' || Array.isArray(row) ||
          typeof row.name!=='string' || !/^[A-Za-z0-9_.-]{1,80}$/.test(row.name) || names.has(row.name) ||
          typeof row.path!=='string' || !/^bundles\/[A-Za-z0-9_.-]{1,80}\.assetbundle$/.test(row.path) ||
          !Number.isInteger(row.size) || row.size<=0 ||
          typeof row.sha256!=='string' || !/^[0-9a-f]{64}$/.test(row.sha256) ||
          !Array.isArray(row.files) || row.files.length<1 || row.files.length>4096)
        throw Error('Invalid remote manifest bundle');
      names.add(row.name);
      const listed=[];
      for (const rel of row.files) {
        if (typeof rel!=='string' || !Object.prototype.hasOwnProperty.call(files,rel) || bundleByFile.has(rel))
          throw Error('Invalid remote manifest bundle file: '+String(rel));
        listed.push(rel);
      }
      const bundle={name:row.name,path:row.path,size:row.size,sha256:row.sha256,files:listed};
      bundles.push(bundle);
      for (const rel of listed) bundleByFile.set(rel,bundle);
    }
  }
  return {format:data.format, version:data.version, files, bundles, bundleByFile};
}
function createRemote(api,remote) {
  const pending=new Map(), bundleTasks=new Map();
  let downloads=0,errors=0,cacheHits=0,updated=0,manifestOffline=false;
  let manifest=null,manifestTask=null;
  const manifestEnabled=!!(remote && remote.manifest);
  const playMode=remote ? 'HostPlay' : 'OfflinePlay';
  const manager=createManager(playMode);
  let managerReady=false;
  function initManager(parsed) {
    if (!managerReady && manager.Initialize(null,null,parsed)) managerReady=true;
  }
  const userData=api.env && typeof api.env.USER_DATA_PATH==='string' ? api.env.USER_DATA_PATH : '';
  function cachePath(path) {
    if (!userData) return null;
    return userData+'/be_remote_'+path.slice(7).replace(/[^A-Za-z0-9._-]/g,'_');
  }
  // Offline authority belongs to the entire configured normalized endpoint,
  // not its hostname alone. Encode exact code units explicitly (no host
  // TextEncoder/crypto dependency). Never trust the old unscoped manifest.
  function manifestCachePath() {
    if (!userData) return null;
    const endpoint=remote.baseUrl;
    const bytes=new Uint8Array(endpoint.length*2);
    for (let i=0;i<endpoint.length;i++) {
      const unit=endpoint.charCodeAt(i);bytes[i*2]=unit&255;bytes[i*2+1]=unit>>>8;
    }
    return userData+'/be_remote_manifest_'+sha256Hex(bytes)+'.json';
  }
  function fsManager() {
    return typeof api.getFileSystemManager==='function' ? api.getFileSystemManager() : null;
  }
  function exists(path) {
    if (!path) return false;
    const fs=fsManager();
    if (!fs || typeof fs.accessSync!=='function') return false;
    try { fs.accessSync(path); return true; } catch (error) { return false; }
  }
  function readFileBytes(path) {
    return new Promise((resolve,reject)=>{
      const fs=fsManager();
      if (!fs) { reject(Error('File system unavailable: '+path)); return; }
      if (typeof fs.readFileSync==='function') {
        try { resolve(toBytes(fs.readFileSync(path))); return; } catch (error) {}
      }
      if (typeof fs.readFile==='function') {
        let called=false;
        try {
          fs.readFile({
            filePath:path,
            success(res){
              if (called) return; called=true;
              try { resolve(toBytes(res && res.data)); } catch (error) { reject(error); }
            },
            fail(error){ if (called) return; called=true; reject(error); }
          });
        } catch (error) { reject(error); }
        return;
      }
      reject(Error('File reading unavailable: '+path));
    });
  }
  function persist(temp,dest) {
    if (!dest) return temp;
    const fs=fsManager();
    if (!fs || typeof fs.copyFileSync!=='function') return temp;
    try {
      if (exists(dest) && typeof fs.unlinkSync==='function') { try { fs.unlinkSync(dest); } catch (error) {} }
      fs.copyFileSync(temp,dest);
      if (exists(dest)) return dest;
    } catch (error) {}
    return temp;
  }
  function download(rel,query,soft) {
    const path='remote/'+rel;
    const url=remote.baseUrl+'/'+rel+(query||'');
    return new Promise((resolve,reject)=>{
      let attempts=0,settled=false;
      function attempt() {
        attempts++;
        let called=false;
        const fail=error=>{
          if (considered() || settled) return;
          called=true;
          if (attempts<2) { attempt(); return; }
          settled=true; if (!soft) errors++;
          reject(Error('Cannot download '+path+': '+String(error&&(error.errMsg||error.message||error)||'failed')));
        };
        const considered=()=>called;
        try {
          api.downloadFile({
            url,timeout:15000,
            success(res){
              if (considered() || settled) return;
              called=true;
              if (!res || (res.statusCode!==undefined && res.statusCode!==200) || typeof res.tempFilePath!=='string' || !res.tempFilePath) {
                if (attempts<2) { attempt(); return; }
                settled=true; if (!soft) errors++;
                reject(Error('Cannot download '+path+': HTTP '+String(res&&res.statusCode)));
                return;
              }
              settled=true; downloads++;
              resolve(res.tempFilePath);
            },
            fail(error){ fail(error); }
          });
        } catch (error) { fail(error); }
      }
      attempt();
    });
  }
  async function ensureManifest() {
    if (manifest) return manifest;
    if (manifestTask) return manifestTask;
    manifestTask=(async()=>{
      const dest=remote.cache ? manifestCachePath() : null;
      let fetchError=null,temp=null;
      try { temp=await download('manifest.json','',true); } catch (error) { fetchError=error; }
      if (temp!==null) {
        try {
          const bytes=await readFileBytes(temp);
          const parsed=parseRemoteManifest(utf8Decode(bytes));
          persist(temp,dest);
          manifest=parsed;
          initManager(parsed);
          return parsed;
        } catch (error) { fetchError=error; }
      }
      if (dest && exists(dest)) {
        try {
          const bytes=await readFileBytes(dest);
          const parsed=parseRemoteManifest(utf8Decode(bytes));
          manifest=parsed;
          initManager(parsed);
          manifestOffline=true;
          return parsed;
        } catch (error) { if (!fetchError) fetchError=error; }
      }
      throw fetchError || Error('Cannot download remote/manifest.json');
    })().catch(error=>{ manifestTask=null; throw error; });
    return manifestTask;
  }
  async function cachedMatches(dest,entry) {
    if (!exists(dest)) return false;
    try {
      const bytes=await readFileBytes(dest);
      return bytes.length===entry.size && sha256Hex(bytes)===entry.sha256;
    } catch (error) { return false; }
  }
  async function downloadVerified(rel,entry) {
    let lastError=null;
    for (let attempt=0;attempt<2;attempt++) {
      let temp;
      try { temp=await download(rel,'?v='+entry.sha256.slice(0,12)); } catch (error) { throw error; }
      try {
        const bytes=await readFileBytes(temp);
        if (bytes.length!==entry.size) { lastError=Error('Remote size mismatch: '+rel); continue; }
        if (sha256Hex(bytes)!==entry.sha256) { lastError=Error('Remote checksum mismatch: '+rel); continue; }
        return temp;
      } catch (error) { lastError=Error('Cannot verify remote asset '+rel+': '+String(error&&error.message||error)); }
    }
    errors++;
    throw lastError;
  }
  function writeBytes(dest,bytes) {
    return new Promise((resolve,reject)=>{
      const fs=fsManager();
      if (!fs) { reject(Error('File system unavailable: '+dest)); return; }
      const data=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength);
      if (typeof fs.writeFileSync==='function') {
        try { fs.writeFileSync(dest,data); resolve(dest); return; } catch (error) {}
      }
      if (typeof fs.writeFile==='function') {
        let called=false;
        try {
          fs.writeFile({filePath:dest,data,
            success(){ if (called) return; called=true; resolve(dest); },
            fail(error){ if (called) return; called=true; reject(error); }});
        } catch (error) { reject(error); }
        return;
      }
      reject(Error('File writing unavailable: '+dest));
    });
  }
  async function ensureBundleArchive(bundle) {
    const key='remote/'+bundle.path;
    if (bundleTasks.has(bundle.name)) return bundleTasks.get(bundle.name);
    const task=(async()=>{
      const dest=remote.cache ? cachePath(key) : null;
      if (dest && exists(dest)) {
        try {
          const bytes=await readFileBytes(dest);
          if (bytes.length===bundle.size && sha256Hex(bytes)===bundle.sha256) return dest;
        } catch (error) {}
      }
      let temp;
      try { temp=await downloadVerified(bundle.path,bundle); }
      catch (error) { throw Error('Cannot download assetbundle '+key+': '+String(error&&(error.errMsg||error.message||error)||'failed')); }
      if (!dest) return temp;
      const saved=persist(temp,dest);
      if (saved!==dest) throw Error('Cannot cache assetbundle '+key);
      return dest;
    })().then(value=>{ bundleTasks.delete(bundle.name); return value; },
      error=>{ bundleTasks.delete(bundle.name); throw error; });
    bundleTasks.set(bundle.name,task);
    return task;
  }
  async function materializeBundled(path,rel,entry,bundle,m) {
    const dest=remote.cache ? cachePath(path) : null;
    const hadCache=!!(dest && exists(dest));
    if (hadCache && await cachedMatches(dest,entry)) {
      if (managerReady) manager.MarkFileReady(rel);
      cacheHits++; return dest;
    }
    if (hadCache && managerReady) manager.MarkFileInvalid(rel);
    let archivePath;
    try { archivePath=await ensureBundleArchive(bundle); }
    catch (error) { if (managerReady) manager.MarkFileInvalid(rel); throw error; }
    let member;
    try {
      const archive=openAssetBundle(await readFileBytes(archivePath));
      if (archive.name!==bundle.name) throw Error('Remote bundle name mismatch: '+bundle.path);
      member=archive.read(rel);
    } catch (error) {
      errors++;
      if (managerReady) manager.MarkFileInvalid(rel);
      throw Error('Cannot decode assetbundle '+bundle.path+': '+String(error&&error.message||error));
    }
    if (member.length!==entry.size || sha256Hex(member)!==entry.sha256) {
      errors++;
      if (managerReady) manager.MarkFileInvalid(rel);
      throw Error('Remote checksum mismatch: '+rel);
    }
    let target=dest;
    if (!target) {
      if (!userData) { errors++; throw Error('No writable path for assetbundle member: '+rel); }
      target=userData+'/be_tmp_'+rel.replace(/[^A-Za-z0-9._-]/g,'_');
    }
    try { await writeBytes(target,member); }
    catch (error) {
      errors++;
      if (managerReady) manager.MarkFileInvalid(rel);
      throw Error('Cannot extract assetbundle member '+rel+': '+String(error&&error.message||error));
    }
    if (managerReady) manager.MarkFileReady(rel);
    if (hadCache) updated++;
    return target;
  }
  async function materializeManifest(path,m) {
    const rel=path.slice(7);
    const entry=m.files[rel];
    if (!entry) throw Error('Remote manifest missing '+rel);
    const dest=remote.cache ? cachePath(path) : null;
    const hadCache=!!(dest && exists(dest));
    if (hadCache) {
      if (await cachedMatches(dest,entry)) {
        if (managerReady) manager.MarkFileReady(rel);
        cacheHits++; return dest;
      }
      if (managerReady) manager.MarkFileInvalid(rel);
    }
    let temp;
    try { temp=await downloadVerified(rel,entry); }
    catch (error) { if (managerReady) manager.MarkFileInvalid(rel); throw error; }
    if (!dest) { if (managerReady) manager.MarkFileReady(rel); return temp; }
    const saved=persist(temp,dest);
    if (managerReady && saved===dest) manager.MarkFileReady(rel);
    if (hadCache) updated++;
    return saved;
  }
  function materializeLegacy(path) {
    const dest=remote.cache ? cachePath(path) : null;
    if (dest && exists(dest)) return Promise.resolve(dest);
    return download(path.slice(7),'').then(temp=>dest ? persist(temp,dest) : temp);
  }
  function materialize(path) {
    if (!isRemote(path)) return Promise.resolve(path);
    if (!remote) return Promise.reject(Error('Remote asset without remote configuration: '+path));
    if (typeof api.downloadFile!=='function') return Promise.reject(Error('Mini-game downloadFile unavailable'));
    if (pending.has(path)) return pending.get(path);
    const task=(manifestEnabled ? ensureManifest().then(m=>{
      const rel=path.slice(7), bundle=m.bundleByFile.get(rel);
      return bundle ? materializeBundled(path,rel,m.files[rel],bundle,m) : materializeManifest(path,m);
    }) : materializeLegacy(path))
      .then(value=>{ pending.delete(path); return value; },error=>{ pending.delete(path); throw error; });
    pending.set(path,task);
    return task;
  }
  function stats() {
    if (!manifestEnabled) return {downloads,errors};
    return {downloads,errors,manifestVersion:manifest?manifest.version:null,manifestOffline,cacheHits,updated};
  }
  return {materialize,stats,manager};
}
function loadImage(api,path,width,height,label) {
  return new Promise((resolve,reject)=>{
    const image=api.createImage();
    const loaded=()=>{
      if (image.width!==width || image.height!==height) reject(Error('Expected a '+width+'x'+height+' '+label+': '+path));
      else resolve(image);
    };
    const failed=()=>reject(Error('Cannot load '+label+': '+path));
    if (image.addEventListener) {
      image.addEventListener('load',loaded);
      image.addEventListener('error',failed);
    } else {
      image.onload=loaded;
      image.onerror=failed;
    }
    image.src=path;
  });
}
function decodeImagePixels(api,image,width,height) {
  let canvas;
  if (typeof api.createOffscreenCanvas==='function')
    canvas=api.createOffscreenCanvas({type:'2d',width,height});
  else if (typeof api.createCanvas==='function')
    canvas=api.createCanvas();
  if (!canvas || typeof canvas.getContext!=='function') throw Error('Mini-game 2D canvas unavailable');
  canvas.width=width; canvas.height=height;
  const ctx=canvas.getContext('2d');
  if (!ctx || typeof ctx.drawImage!=='function' || typeof ctx.getImageData!=='function')
    throw Error('Mini-game 2D canvas context unavailable');
  if (typeof ctx.clearRect==='function') ctx.clearRect(0,0,width,height);
  ctx.drawImage(image,0,0,width,height);
  const data=ctx.getImageData(0,0,width,height).data;
  if (!data || data.length!==width*height*4) throw Error('Invalid 2D image readback');
  return new Uint8Array(data.buffer.slice(data.byteOffset,data.byteOffset+data.byteLength));
}

function loadAtlas(api,path) {
  return loadImage(api,path,512,512,'sprite atlas');
}

function validateHd(hd) {
  if (hd===undefined || hd===null) return null;
  if (typeof hd!=='object' || Array.isArray(hd) || Object.keys(hd).some(k=>!['width','height','files','residentLayers'].includes(k)) ||
      !Object.prototype.hasOwnProperty.call(hd,'width') || !Object.prototype.hasOwnProperty.call(hd,'height') ||
      !Object.prototype.hasOwnProperty.call(hd,'files') || !Array.isArray(hd.files) ||
      ![hd.width,hd.height].every(n=>Number.isInteger(n) && n>=8 && n<=4096) ||
      hd.files.length<1 || hd.files.length>64)
    throw Error('Invalid HD layer table');
  hd.files.forEach((file,index)=>{
    const match=typeof file==='string' ? /^(?:(?:pkg[1-9][0-9]?|remote|indep)\/)?assets\/hd\/([0-9]+)\.(png|jpg)$/.exec(file) : null;
    if (!match || match[1]!==String(index))
      throw Error('Invalid HD layer path: '+file);
  });
  if (Object.prototype.hasOwnProperty.call(hd,'residentLayers')) {
    if (!Number.isInteger(hd.residentLayers) || hd.residentLayers<1 || hd.residentLayers>hd.files.length)
      throw Error('Invalid HD resident layer capacity');
    return {...hd,files:hd.files.slice()};
  }
  return hd;
}

async function loadHd(api,hd) {
  const images=[];
  for (let i=0;i<hd.files.length;i++)
    images.push(await loadImage(api,hd.files[i],hd.width,hd.height,'HD layer'));
  return {width:hd.width,height:hd.height,layers:images.length,images};
}

async function readAtlas(api,config,resolvePath) {
  if (!config.atlasBytes || typeof api.getFileSystemManager!=='function') {
    const path=resolvePath ? await resolvePath(config.atlas) : config.atlas;
    return loadAtlas(api,path);
  }
  const filePath=resolvePath ? await resolvePath(config.atlasBytes) : config.atlasBytes;
  return new Promise((resolve,reject)=>{
    api.getFileSystemManager().readFile({
      filePath,
      success({data}) {
        // WeChat hosts may return ArrayBuffer or an ArrayBufferView (Uint8Array).
        // Accept both, but reject any other type or wrong byte length explicitly.
        let bytes = null;
        if (data instanceof ArrayBuffer) bytes = new Uint8Array(data);
        else if (ArrayBuffer.isView(data)) bytes = new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
        if (!bytes || bytes.byteLength !== 512*512*4)
          return reject(Error('Invalid RGBA atlas: '+config.atlasBytes));
        resolve(bytes);
      },
      fail:()=>reject(Error('Cannot read sprite atlas: '+config.atlasBytes))
    });
  });
}

function sounds(api,bank,loader,materialize) {
  const voices=new Map();
  let played=0,failed=0,disposed=false,playbackGeneration={};
  function report(error) {
    failed++;
    console.warn('Mini-game audio:',error && (error.errMsg || error.message || error));
  }
  function playNow(id,path) {
    if (disposed) return;
    try {
      let voice=voices.get(id);
      if (!voice) {
        voice=api.createInnerAudioContext();
        voices.set(id,voice);
        if (voice.onError) voice.onError(report);
        voice.src=path;
      } else voice.stop();
      voice.play(); played++;
    } catch (error) { report(error); }
  }
  return {
    play(id) {
      if (disposed || !bank || !bank[id]) return;
      const generation=playbackGeneration;
      const current=()=>!disposed && generation===playbackGeneration;
      const path=bank[id], pkg=pkgOf(path);
      if (isRemote(path)) {
        let pending;
        try { pending=materialize ? materialize(path) : Promise.reject(Error('Remote asset without resolver')); }
        catch (error) { report(error); return; }
        Promise.resolve(pending).then(local=>{if(current())playNow(id,local);},error=>{if(current())report(error);});
        return;
      }
      if (!pkg || !loader || typeof loader.load!=='function' ||
          (typeof loader.isLoaded==='function' && loader.isLoaded(pkg))) {
        playNow(id,path);
        return;
      }
      let pending;
      try { pending=loader.load(pkg); } catch (error) { report(error); return; }
      Promise.resolve(pending).then(()=>{if(current())playNow(id,path);},error=>{if(current())report(error);});
    },
    stop() {
      playbackGeneration={}; // expire pending play intents, never shared asset loads
      voices.forEach(voice=>{try {voice.stop();} catch(error) {report(error);}});
    },
    close() {
      disposed=true;playbackGeneration={};
      voices.forEach(voice=>{try {voice.destroy();} catch(error) {report(error);}});
      voices.clear();
    },
    stats(){return {requested:played,errors:failed};}
  };
}

// The shared browser renderer owns all GL objects. Keep only a reusable
// descriptor here, never a view of a Wang heap between frames.
async function spriteGL(createWebGL2,canvas,image,width,height,stop,volume,hd,decodePixels) {
  let lost=false,draws=0,uploads=0;
  const gl=createWebGL2(canvas,true,error=>{lost=true;stop(error);},volume);
  try {
    let detail;
    try {
      const atlas={width:512,height:512,layers:1};
      if (ArrayBuffer.isView(image)) atlas.pixels=image;
      else atlas.image=image;
      detail=gl.uploadTexture(atlas);
    } catch (error) {
      if (ArrayBuffer.isView(image) || typeof decodePixels!=='function') throw error;
      let pixels;
      try { pixels=decodePixels(image,512,512); }
      catch (decodeError) { throw Error(String(error)+'; decode fallback failed: '+String(decodeError)); }
      detail=gl.uploadTexture({width:512,height:512,layers:1,pixels});
    }
    const layers=hd ? gl.createArrayTexture({width:hd.width,height:hd.height,layers:hd.residentLayers??hd.files.length}) : null;
    const frame={width,height,detail,hd:layers,view:null,batch:null,start:0,count:0};
    return {
      resize(info) {
        const v=fit(info,width,height,Math.min(4096,gl.limit));
        if (canvas.width!==v.bw) canvas.width=v.bw;
        if (canvas.height!==v.bh) canvas.height=v.bh;
        frame.view=v;
        return v;
      },
      draw(src,start,count,refresh) {
        frame.batch=refresh ? src : null;
        frame.start=start;
        frame.count=count;
        try { gl.draw(frame); }
        finally { frame.batch=null; }
        if (refresh) uploads++;
        draws++;
      },
      setHdLayer(index,source) {
        if (!layers) throw Error('No HD layer table');
        layers.setLayer(index,source);
      },
      close(){gl.destroy();},
      stats(){return {backend:'webgl2',source:'canvas.getContext',draws,uploads,lost,
        postDraws:volume && volume.enabled ? draws : 0,
        hdLayers:hd ? hd.files.length : 0,hdLoaded:layers ? layers.loaded() : 0};}
    };
  } catch (error) { gl.destroy(); throw error; }
}

const TOUCH_BITS=Object.freeze({J:16,K:32,L:64,G:128,U:256,left:1,right:2,up:4,down:8});
function validateUi(ui) {
  const defaults={tap:true,drag:true,menu:true,choice:'thirds',zones:Object.freeze([])};
  if (ui===undefined || ui===null) return defaults;
  if (typeof ui!=='object' || Array.isArray(ui) || !Object.keys(ui).length) throw Error('Invalid ui policy');
  for (const key of Object.keys(ui)) if (key!=='input' && key!=='touch') throw Error('Invalid ui policy');
  if (ui.input!==undefined && ui.input!=='touch') throw Error('Unsupported ui.input');
  const touch=ui.touch;
  if (touch===undefined || touch===null) return defaults;
  if (typeof touch!=='object' || Array.isArray(touch) || !Object.keys(touch).length)
    throw Error('Invalid ui.touch policy');
  for (const key of Object.keys(touch))
    if (!['tap','drag','menu','choice','zones'].includes(key)) throw Error('Invalid ui.touch policy');
  const out={...defaults};
  for (const key of ['tap','drag','menu']) {
    if (touch[key]===undefined) continue;
    if (typeof touch[key]!=='boolean') throw Error('Invalid ui.touch.'+key);
    out[key]=touch[key];
  }
  if (touch.choice!==undefined) {
    if (touch.choice!=='thirds' && touch.choice!=='off') throw Error('Invalid ui.touch.choice');
    out.choice=touch.choice;
  }
  if (touch.zones!==undefined) {
    if (!Array.isArray(touch.zones) || touch.zones.length<1 || touch.zones.length>8)
      throw Error('Invalid ui.touch.zones');
    out.zones=Object.freeze(touch.zones.map(zone=>{
      if (!zone || typeof zone!=='object' || Array.isArray(zone)) throw Error('Invalid touch zone');
      for (const key of Object.keys(zone))
        if (!['key','x','y','w','h','label'].includes(key)) throw Error('Invalid touch zone');
      const {key,x,y,w,h}=zone;
      if (typeof key!=='string' || !Object.prototype.hasOwnProperty.call(TOUCH_BITS,key) ||
          ![x,y,w,h].every(n=>typeof n==='number' && Number.isFinite(n) && n>=0 && n<=1) ||
          w<=0 || h<=0 || x+w>1+1e-9 || y+h>1+1e-9) throw Error('Invalid touch zone');
      return Object.freeze({key,bit:TOUCH_BITS[key],x,y,w,h});
    }));
  }
  return Object.freeze(out);
}

async function start(api,game,config,createWebGL2,loader) {
  const {width,height}=config;
  const removals=[];
  let canvas=null, selection=null, caps=null;
  const miniPlatform=(api && api.platform==='douyin') || (typeof tt!=='undefined') ? 'douyin' : 'wechat';
  let os='unknown';
  try {
    const info=typeof api.getSystemInfoSync==='function' ? api.getSystemInfoSync() : null;
    if (info && typeof info.platform==='string') os=info.platform;
  } catch (error) {}
  const want=config.backend===undefined ? (miniPlatform==='wechat' ? 'auto' : 'webgpu') : config.backend;
  if (want===null || want==='') throw Error('Invalid backend or package requires WebGPU');
  const volume=config.post==null ? null : validatePost(config.post);
  const hdTable=validateHd(config.hd);
  const boundedHd=hdTable && hdTable.residentLayers!==undefined;
  if (boundedHd && want!=='webgpu' && want!=='webgl2')
    throw Error('Bounded HD residency requires explicit WebGPU or WebGL2 backend');
  // Exporter option wiring is separate. The helper is shipped for static
  // dependency completeness, but the ordinary default never creates its owner.
  const hdResidency=boundedHd ? require('./hd-residency.js').createHdResidency(hdTable.files.length,hdTable.residentLayers) : null;
  const residentStaging=hdResidency ? new Float32Array(1024*8) : null;
  let residentWork=null;
  const policy=validateUi(config.ui);
  const subMeta=config.subpackages===undefined || config.subpackages===null ? null : config.subpackages;
  if (subMeta!==null) {
    if (typeof subMeta!=='object' || Array.isArray(subMeta) || Object.keys(subMeta).length!==3 ||
        !Array.isArray(subMeta.core) || subMeta.core.length>64 ||
        !subMeta.core.every(name=>typeof name==='string' && /^pkg[1-9][0-9]?$/.test(name)) ||
        (subMeta.loading!=='lazy' && subMeta.loading!=='eager') ||
        typeof subMeta.prefetch!=='boolean') throw Error('Invalid subpackage metadata');
  }
  if (loader!==undefined && loader!==null &&
      (typeof loader.load!=='function' || !Array.isArray(loader.packages)))
    throw Error('Invalid subpackage loader');
  if (![width,height].every(n=>Number.isInteger(n) && n>0 && n<=65536))
    throw Error('Invalid game design resolution');
  if (game._BEParticlesMode!==undefined) throw Error('Mini-game particle rendering is unavailable');
  for (const method of ['_BEGameInit','_BEGameCreate','_BEGameFrame','_BEGameSprites','_BEGameDestroy','_malloc','_free'])
    if (typeof game[method]!=='function') throw Error('Missing Wang sprite ABI: '+method);

  const remoteConfig=validateRemote(config.remote);
  const remoteIO=createRemote(api,remoteConfig);
  const materializeRemote=remoteIO.materialize;
  const audio=sounds(api,config.audio,loader,materializeRemote), pose=new Float32Array(68);
  let hidden=false,closed=false,ready=false,instance=0,ptr=0,renderer,view;
  let request=null,last,carry=0,frames=0,count=0,buttons=0,drag,held=0,pending=0;
  let zoneTouches=new Map(),zoneHeld=0,firstDrawn=false;
  let failure='',overlayShown=false;
  const hdLoaded=new Set();
  const hdState=hdTable ? {width:hdTable.width,height:hdTable.height,files:hdTable.files,
    pending:new Map(),warm:new Set()} : null;
  let hdUploadChain=Promise.resolve();
  // All synchronous validation passed: register lifecycle/input synchronously
  // before the first await so immediately emitted events cannot be lost.
  try {
    listen('Hide',pause); listen('Show',resume);
    listen('TouchStart',e=>touch(e,'start')); listen('TouchMove',e=>touch(e,'move'));
    listen('TouchEnd',e=>touch(e,'end')); listen('TouchCancel',e=>touch(e,'cancel'));
    if (api.onWindowResize && api.offWindowResize) listen('WindowResize',resize);
  } catch (error) { close(); throw error; }
  canvas=typeof api.createCanvas==='function' ? api.createCanvas() : null;
  try {
    caps=await probeWeChatHostAsync(api,canvas,want);
    selection=selectBackend({platform:miniPlatform,os,requested:want,capabilities:caps});
  } catch (error) {
    close();
    throw Error('Invalid backend or package requires WebGPU: '+error.message);
  }
  let backend=selection.backend;
  if (boundedHd && backend!==want) {close();throw Error('Bounded HD residency backend unavailable: '+want);}
  const requested=selection.requested;
  const directMetal=selection.directMetal;
  let fallbackReason=selection.fallbackReason;
  if (backend!=='metal' && backend!=='webgpu' && backend!=='webgl2' ||
      backend==='webgl2' && typeof createWebGL2!=='function') {
    close();
    throw Error('Invalid backend or package requires WebGPU');
  }
  function showLoading() {
    if (loader || overlayShown || typeof api.showLoading!=='function') return;
    try { api.showLoading({title:'加载中',mask:true}); overlayShown=true; } catch (error) {}
  }
  function hideLoading() {
    if (loader && typeof loader.hide==='function') { try { loader.hide(); } catch (error) {} return; }
    if (overlayShown) {
      overlayShown=false;
      if (typeof api.hideLoading==='function') { try { api.hideLoading(); } catch (error) {} }
    }
  }
  function ensurePackage(path) {
    const name=pkgOf(path);
    if (!name || !loader) return Promise.resolve();
    return loader.load(name);
  }
  async function materializeHdImage(index) {
    const path=hdState.files[index];
    await ensurePackage(path);
    const source=await materializeRemote(path);
    return loadImage(api,source,hdState.width,hdState.height,'HD layer');
  }
  function ensureHdLayer(index) {
    if (!hdState) return Promise.reject(Error('No HD layer table'));
    if (hdLoaded.has(index)) return Promise.resolve();
    if (hdState.pending.has(index)) return hdState.pending.get(index);
    const task=(async()=>{
      const image=await materializeHdImage(index);
      await uploadHdLayer(index,image);
      hdLoaded.add(index);
    })().then(value=>{
      hdState.pending.delete(index);
      return value;
    },error=>{
      hdState.pending.delete(index);
      throw error;
    });
    hdState.pending.set(index,task);
    return task;
  }
  function uploadHdLayer(index,image) {
    const run=hdUploadChain.then(async()=>{
      if (closed) throw Error('Mini-game closed');
      try {
        await renderer.setHdLayer(index,{image});
      } catch (error) {
        let pixels;
        try { pixels=decodeImagePixels(api,image,hdState.width,hdState.height); }
        catch (decodeError) {
          throw Error('HD layer upload failed: '+String(error)+'; '+String(decodeError));
        }
        await renderer.setHdLayer(index,{pixels});
      }
    });
    hdUploadChain=run.then(()=>{},()=>{});
    return run;
  }
  function hdLayerId(tile) {
    if (!Number.isFinite(tile) || tile<0 || tile>4096+63) throw Error('Invalid Wang sprite tile');
    if (tile<4096) return -1;
    const layer=tile-4096;
    if (!Number.isInteger(layer) || layer>=hdState.files.length) throw Error('Invalid Wang HD layer');
    return layer;
  }
  function missingHdLayers(heap,base,count) {
    const missing=[];
    for (let i=0;i<count;i++) {
      const layer=hdLayerId(heap[base+i*8+4]);
      if (layer>=0 && !hdLoaded.has(layer) && !missing.includes(layer)) missing.push(layer);
    }
    return missing;
  }
  async function uploadResidency(plan) {
    try {
      for (const {logical,slot} of plan.uploads) {
        if (closed) throw Error('Mini-game closed');
        const image=await materializeHdImage(logical);
        if (closed) throw Error('Mini-game closed');
        if (!hdResidency.startUpload(plan.ticket,logical,slot)) throw Error('HD residency upload reservation lost');
        let ok=false;
        try { await uploadHdLayer(slot,image);ok=true; }
        finally {
          if (!hdResidency.finishUpload(plan.ticket,logical,slot,ok))
            throw Error('HD residency upload terminal mismatch');
        }
      }
      if (!hdResidency.commit(plan.ticket)) throw Error('HD residency commit failed');
    } catch (error) {
      // Each issued write above has completed or failed before we reach abort.
      // A failed transaction never publishes a partial reassignment.
      if (!hdResidency.abort(plan.ticket)) throw Error('HD residency transaction not drained');
      throw error;
    }
  }
  function prepareResidentBatch(heap,base,count) {
    if (!(heap instanceof Float32Array)) throw Error('Invalid Wang HD sprite buffer');
    const required=[];
    for (let i=0;i<count;i++) {
      const layer=hdLayerId(heap[base+i*8+4]);
      if (layer>=0) required.push(layer);
    }
    const mapping=hdResidency.resolve(required);
    if (mapping===null) {
      const plan=hdResidency.begin(required);
      if (!plan) throw Error('HD resident layer capacity exceeded');
      last=undefined;carry=0;
      residentWork=uploadResidency(plan).then(()=>{
        residentWork=null;
        if (!closed && !hidden) schedule();
      },error=>{
        residentWork=null;frameFailed(error);
      });
      return false;
    }
    residentStaging.set(heap.subarray(base,base+count*8),0);
    let next=0;
    for (let i=0;i<count;i++) if (residentStaging[i*8+4]>=4096)
      residentStaging[i*8+4]=4096+mapping[next++];
    return true;
  }
  function warmNextHd() {
    if (!hdState || hdResidency || (subMeta && subMeta.prefetch===false)) return;
    for (let i=0;i<hdState.files.length;i++) {
      if (hdLoaded.has(i) || hdState.pending.has(i) || hdState.warm.has(i)) continue;
      hdState.warm.add(i);
      ensureHdLayer(i).catch(()=>{});
      return;
    }
  }
  function listen(name,fn) {
    const off='off'+name,on='on'+name;
    if (typeof api[on]!=='function' || typeof api[off]!=='function')
      throw Error('Missing mini-game lifecycle/input: '+name);
    api[on](fn);
    removals.push(()=>api[off](fn));
  }
  function resetInput() { drag=null; held=pending=buttons=0; zoneTouches.clear(); zoneHeld=0; }
  function zoneMask() { let mask=0; for (const zone of zoneTouches.values()) mask|=zone.bit; return mask; }
  function windowInfo() {
    if (typeof api.getWindowInfo==='function') {
      try { const info=api.getWindowInfo(); if (info) return info; } catch (error) {}
    }
    return api.getSystemInfoSync();
  }
  function resize() {
    if (!renderer || closed) return;
    try {
      view=renderer.resize(windowInfo());
      resetInput();
    } catch (error) {
      failure=String(error); close(); throw error;
    }
  }
  function schedule() {
    if (ready && !hidden && !closed && !residentWork && request===null) request=requestAnimationFrame(frame);
  }
  function pause() {
    hidden=true;
    if (request!==null) cancelAnimationFrame(request);
    request=null; last=undefined; carry=0;
    resetInput();
    audio.stop();
  }
  function resume() {
    if (!hidden || closed) return;
    hidden=false;resize();schedule();
  }
  function close() {
    if (closed) return;
    closed=true;
    hideLoading();
    pause();
    while (removals.length) removals.pop()();
    audio.close();
    if (renderer) renderer.close();
    try { if (instance) game._BEGameDestroy(instance); }
    finally { if (ptr) game._free(ptr); }
  }
  function stats() {
    const gpu=renderer?renderer.stats():null;
    if (gpu && hdResidency) {
      const resident=hdResidency.snapshot();
      gpu.hdLayers=hdTable.files.length;
      gpu.hdLoaded=resident.slots.filter(id=>id>=0).length;
      gpu.hdResidentCapacity=hdTable.residentLayers;
      gpu.hdResidencyPending=resident.pending;
    }
    return {backend,requested,fallbackReason,gpu,
      frames,buttons,hidden,closed,failure,sprites:count,pose:Array.from(pose.subarray(0,19)),
      viewport:Object.assign({},view),audio:audio.stats(),
      packages:loader?{loaded:(typeof loader.loaded==='function'?loader.loaded():[]),total:loader.packages.slice()}:null,
      remote:remoteConfig?remoteIO.stats():null};
  }
  function touch(event,phase) {
    if (hidden || !ready || closed || !firstDrawn) return;
    if (game.debugConsole && phase==='start' && event.touches && event.touches.length>=3) {
      resetInput();
      game.debugConsole.show(api);
      return;
    }
    const changed=event.changedTouches || event.touches || [];
    if (!changed.length && (phase==='cancel' || phase==='end')) { resetInput(); return; }
    for (let i=0;i<changed.length;i++) {
      const point=changed[i];
      const zoneTouch=zoneTouches.get(point.identifier);
      if (phase==='end' || phase==='cancel') {
        if (zoneTouch) {
          zoneTouches.delete(point.identifier);
          zoneHeld=zoneMask();
          continue;
        }
        if (drag && drag.id===point.identifier) {
          drag=null; held=0;
          if (phase==='cancel') pending&=~15;
          else if (policy.tap && pending===0) pending=16; // tap = confirm (J key)
        }
        continue;
      }
      const x=point.clientX===undefined ? point.pageX : point.clientX;
      const y=point.clientY===undefined ? point.pageY : point.clientY;
      if (!Number.isFinite(x) || !Number.isFinite(y)) continue;
      if (phase==='move') {
        if (zoneTouch || !drag || drag.id!==point.identifier || !policy.drag) continue;
        const dx=x-drag.x,dy=y-drag.y;
        held=(dx<-8 ? 1 : dx>8 ? 2 : 0) | (dy<-8 ? 4 : dy>8 ? 8 : 0);
        pending=held | (pending&~15);
        continue;
      }
      if (!view) continue;
      const u=(x-view.x)/view.width,v=(y-view.y)/view.height;
      if (u<0 || u>1 || v<0 || v>1) continue;
      if (policy.menu && u>=0.86 && v<=0.14) {
        resetInput(); pending=128; audio.play(2);
        continue;
      }
      if (policy.zones.length) {
        const zone=policy.zones.find(z=>u>=z.x && u<=z.x+z.w && v>=z.y && v<=z.y+z.h);
        if (zone) {
          zoneTouches.set(point.identifier,zone);
          zoneHeld=zoneMask();
          pending|=zone.bit;
          continue;
        }
      }
      if (pose[2]===1 && policy.choice==='thirds') {
        if (!pending) { pending=u<1/3 ? 16 : u<2/3 ? 32 : 64; audio.play(1); }
        continue;
      }
      if (!drag && (policy.drag || policy.tap)) drag={id:point.identifier,x,y};
    }
  }
  function advance(ticks,bits) {
    if (game._BEGameFrame(instance,ticks,bits,ptr)!==1) throw Error('Wang game frame failed');
    // Re-read after each ABI call: the module can grow its heap.
    const heap=game.HEAPF32;
    if (!heap || ptr/4+68>heap.length) throw Error('Invalid Wang pose buffer');
    pose.set(heap.subarray(ptr/4,ptr/4+68));
  }
  function frameFailed(error) {
    if (closed) return;
    failure=String(error);
    try { close(); } catch (cleanupError) {}
    if (game.debugConsole) game.debugConsole.write('error','BlackEngine frame stopped: '+failure);
    else console.error('BlackEngine frame stopped:',failure);
  }
  function frame(now) {
    request=null;
    if (closed || hidden || residentWork) return;
    try {
      if (!Number.isFinite(now)) now=Date.now();
      if (last!==undefined) carry+=Math.min(8000,Math.max(0,now-last)*60);
      last=now;
      const ticks=Math.floor(carry/1000);
      carry-=ticks*1000;
      const continuous=held|zoneHeld;
      buttons=continuous|pending;
      const split=ticks>1 && buttons!==continuous;
      advance(split ? 1 : ticks,buttons);
      if (split) advance(ticks-1,continuous);
      if (ticks) pending=0;
      const refresh=!count || ticks>0;
      if (refresh) {
        count=game._BEGameSprites(instance,width,height,ptr);
        if (!Number.isInteger(count) || count<1 || count>1024 || ptr/4+count*8>game.HEAPF32.length)
          throw Error('Invalid Wang sprite batch');
      }
      if (hdResidency && refresh) {
        if (!prepareResidentBatch(game.HEAPF32,ptr/4,count)) {count=0;return;}
      } else if (hdState && refresh) {
        const missing=missingHdLayers(game.HEAPF32,ptr/4,count);
        if (missing.length) {
          last=undefined; carry=0; count=0;
          Promise.all(missing.map(ensureHdLayer)).then(()=>{
            if (!closed && !hidden) schedule();
          },error=>frameFailed(error));
          return;
        }
      }
      if (hdResidency && refresh) renderer.draw(residentStaging,0,count,true);
      else renderer.draw(game.HEAPF32,ptr/4,count,refresh);
      if (!frames && game.debugConsole) game.debugConsole.write('info','BlackEngine '+backend);
      frames++;
      if (!firstDrawn) {
        firstDrawn=true;
        hideLoading();
        if (loader && (!subMeta || subMeta.prefetch!==false) && typeof loader.prefetch==='function') {
          try { loader.prefetch(2); } catch (error) {}
        }
      }
      warmNextHd();
      schedule();
    } catch (error) {
      failure=String(error); close(); throw error;
    }
  }

  try {
    if (!canvas) throw Error('Invalid backend or package requires WebGPU');
    if (remoteConfig) showLoading();
    await ensurePackage(config.atlasBytes || config.atlas);
    if (config.atlasBytes && config.atlas !== config.atlasBytes) await ensurePackage(config.atlas);
    const image=await readAtlas(api,config,materializeRemote);
    function stop(error) {
      if (closed) return;
      failure=String(error);
      close();
      console.error('BlackEngine '+backend+' stopped:',failure);
    }
    const decodePixels=(img,w,h)=>decodeImagePixels(api,img,w,h);
    const hdMeta=hdTable ? {width:hdTable.width,height:hdTable.height,layers:hdTable.residentLayers??hdTable.files.length} : null;
    // Tuanjie fallback chain: metal -> webgpu -> webgl2. Only advance to the
    // next candidate when the selected backend actually fails to start.
    const label=c=>({metal:'Metal',webgpu:'WebGPU',webgl2:'WebGL2'})[c]||c;
    const reasons=[];
    if (caps.webgpuError && (requested==='auto' || requested==='webgpu'))
      reasons.push('WebGPU: '+caps.webgpuError);
    else if (requested==='auto' && !caps.webgpuAdapter && !caps.webgpuError)
      reasons.push('WebGPU adapter unavailable');
    const chain=boundedHd?[want]:selection.chain;
    const startIndex=Math.max(0,chain.indexOf(backend));
    for (let i=startIndex; i<chain.length; ++i) {
      const candidate=chain[i];
      try {
        renderer=null;
        if (candidate==='metal' && directMetal) {
          const {createMetalRenderer}=require('./metal.js');
          renderer=await createMetalRenderer(api,canvas,image,width,height,stop,volume,hdMeta,caps.metalContext);
        } else if (candidate==='webgpu') {
          api.__beGpuSource=caps.gpuSource;
          renderer=await createRenderer(api,canvas,image,width,height,stop,volume,hdMeta,caps.gpu,caps.adapter);
        } else if (candidate==='webgl2') {
          renderer=await spriteGL(createWebGL2,canvas,image,width,height,stop,volume,hdTable,decodePixels);
        }
        if (!renderer) throw Error('no renderer produced');
        if (closed) throw Error(failure || 'Mini-game closed during '+candidate+' startup');
        backend=candidate;
        view=renderer.resize(windowInfo());
        break;
      } catch (error) {
        if (renderer) renderer.close();
        renderer=null;
        if (closed) throw error;
        reasons.push(label(candidate)+': '+String(error));
      }
    }
    if (!renderer) {
      fallbackReason=reasons.join('; ');
      throw Error('No usable graphics backend: '+fallbackReason);
    }
    if (reasons.length) fallbackReason=reasons.join('; ');
    game._BEGameInit();
    instance=game._BEGameCreate();
    if (!instance) throw Error('Wang game creation failed');
    ptr=game._malloc(8192*4);
    if (!ptr || ptr%4) throw Error('Wang sprite allocation failed');
    ready=true;
    schedule();
    return {close,stats,manager:remoteIO.manager};
  } catch (error) { close(); throw error; }
}

module.exports={start,createRemote};
