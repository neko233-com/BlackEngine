'use strict';
const {createRenderer,fit}=require('./webgpu.js');
const {validatePost}=require('./post.js');

// The package entry supplies wx or tt and a ready, local Wang module.
// No browser globals, downloaded code, hidden canvas or synthetic gameplay.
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

function loadAtlas(api,path) {
  return loadImage(api,path,512,512,'sprite atlas');
}

function validateHd(hd) {
  if (hd===undefined || hd===null) return null;
  if (typeof hd!=='object' || Array.isArray(hd) || Object.keys(hd).length!==3 ||
      !Object.prototype.hasOwnProperty.call(hd,'width') || !Object.prototype.hasOwnProperty.call(hd,'height') ||
      !Object.prototype.hasOwnProperty.call(hd,'files') || !Array.isArray(hd.files) ||
      ![hd.width,hd.height].every(n=>Number.isInteger(n) && n>=8 && n<=4096) ||
      hd.files.length<1 || hd.files.length>64)
    throw Error('Invalid HD layer table');
  hd.files.forEach((file,index)=>{
    const match=typeof file==='string' ? /^(?:pkg[1-9][0-9]?\/)?assets\/hd\/([0-9]+)\.(png|jpg)$/.exec(file) : null;
    if (!match || match[1]!==String(index))
      throw Error('Invalid HD layer path: '+file);
  });
  return hd;
}

async function loadHd(api,hd) {
  const images=[];
  for (let i=0;i<hd.files.length;i++)
    images.push(await loadImage(api,hd.files[i],hd.width,hd.height,'HD layer'));
  return {width:hd.width,height:hd.height,layers:images.length,images};
}

function readAtlas(api,config) {
  if (!config.atlasBytes || typeof api.getFileSystemManager!=='function')
    return loadAtlas(api,config.atlas);
  return new Promise((resolve,reject)=>{
    const filePath=config.atlasBytes;
    api.getFileSystemManager().readFile({
      filePath,
      success({data}) {
        if (Object.prototype.toString.call(data)!=='[object ArrayBuffer]' || data.byteLength!==512*512*4)
          return reject(Error('Invalid RGBA atlas: '+filePath));
        resolve(new Uint8Array(data));
      },
      fail:()=>reject(Error('Cannot read sprite atlas: '+filePath))
    });
  });
}

function sounds(api,bank) {
  const voices=new Map();
  let played=0,failed=0;
  function report(error) {
    failed++;
    console.warn('Mini-game audio:',error && (error.errMsg || error.message || error));
  }
  return {
    play(id) {
      if (!bank || !bank[id]) return;
      try {
        let voice=voices.get(id);
        if (!voice) {
          voice=api.createInnerAudioContext();
          voices.set(id,voice);
          if (voice.onError) voice.onError(report);
          voice.src=bank[id];
        } else voice.stop();
        voice.play(); played++;
      } catch (error) { report(error); }
    },
    stop() {
      voices.forEach(voice=>{try {voice.stop();} catch(error) {report(error);}});
    },
    close() {
      voices.forEach(voice=>{try {voice.destroy();} catch(error) {report(error);}});
      voices.clear();
    },
    stats(){return {requested:played,errors:failed};}
  };
}

// The shared browser renderer owns all GL objects. Keep only a reusable
// descriptor here, never a view of a Wang heap between frames.
function spriteGL(createWebGL2,canvas,image,width,height,stop,volume,hd) {
  let lost=false,draws=0,uploads=0;
  const gl=createWebGL2(canvas,true,error=>{lost=true;stop(error);},volume);
  try {
    const atlas={width:512,height:512,layers:1};
    if (ArrayBuffer.isView(image)) atlas.pixels=image;
    else atlas.image=image;
    const detail=gl.uploadTexture(atlas);
    const layers=hd ? gl.uploadArray({width:hd.width,height:hd.height,layers:hd.layers,images:hd.images}) : null;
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
      close(){gl.destroy();},
      stats(){return {backend:'webgl2',source:'canvas.getContext',draws,uploads,lost,
        postDraws:volume && volume.enabled ? draws : 0,hdLayers:hd ? hd.layers : 0};}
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

async function start(api,game,config,createWebGL2) {
  const {width,height}=config;
  const requested=config.backend===undefined ? 'webgpu' : config.backend;
  if (requested!=='webgpu' && (!(requested==='auto' || requested==='webgl2') || typeof createWebGL2!=='function'))
    throw Error('Invalid backend or package requires WebGPU');
  const volume=config.post==null ? null : validatePost(config.post);
  const hdTable=validateHd(config.hd);
  const policy=validateUi(config.ui);
  if (![width,height].every(n=>Number.isInteger(n) && n>0 && n<=65536))
    throw Error('Invalid game design resolution');
  if (game._BEParticlesMode!==undefined) throw Error('Mini-game particle rendering is unavailable');
  for (const method of ['_BEGameInit','_BEGameCreate','_BEGameFrame','_BEGameSprites','_BEGameDestroy','_malloc','_free'])
    if (typeof game[method]!=='function') throw Error('Missing Wang sprite ABI: '+method);

  const audio=sounds(api,config.audio), pose=new Float32Array(68);
  const removals=[];
  let hidden=false,closed=false,ready=false,instance=0,ptr=0,renderer,view;
  let request=null,last,carry=0,frames=0,count=0,buttons=0,drag,held=0,pending=0;
  let zoneTouches=new Map(),zoneHeld=0;
  let failure='',backend='webgpu',fallbackReason='';
  function listen(name,fn) {
    const off='off'+name,on='on'+name;
    if (typeof api[on]!=='function' || typeof api[off]!=='function')
      throw Error('Missing mini-game lifecycle/input: '+name);
    api[on](fn);
    removals.push(()=>api[off](fn));
  }
  function resetInput() { drag=null; held=pending=buttons=0; zoneTouches.clear(); zoneHeld=0; }
  function zoneMask() { let mask=0; for (const zone of zoneTouches.values()) mask|=zone.bit; return mask; }
  function windowInfo() { return api.getWindowInfo ? api.getWindowInfo() : api.getSystemInfoSync(); }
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
    if (ready && !hidden && !closed && request===null) request=requestAnimationFrame(frame);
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
    pause();
    while (removals.length) removals.pop()();
    audio.close();
    if (renderer) renderer.close();
    try { if (instance) game._BEGameDestroy(instance); }
    finally { if (ptr) game._free(ptr); }
  }
  function stats() {
    return {backend,requested,fallbackReason,gpu:renderer?renderer.stats():null,
      frames,buttons,hidden,closed,failure,sprites:count,pose:Array.from(pose.subarray(0,19)),
      viewport:Object.assign({},view),audio:audio.stats()};
  }
  function touch(event,phase) {
    if (hidden || !ready || closed) return;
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
  function frame(now) {
    request=null;
    if (closed || hidden) return;
    try {
      if (!Number.isFinite(now)) now=Date.now();
      if (last!==undefined) carry+=Math.min(8000,Math.max(0,now-last)*60);
      last=now;
      const ticks=Math.floor(carry/1000);
      carry-=ticks*1000;
      buttons=held|zoneHeld|pending;
      const split=ticks>1 && buttons!==held;
      advance(split ? 1 : ticks,buttons);
      if (split) advance(ticks-1,held);
      if (ticks) pending=0;
      const refresh=!count || ticks>0;
      if (refresh) {
        count=game._BEGameSprites(instance,width,height,ptr);
        if (!Number.isInteger(count) || count<1 || count>1024 || ptr/4+count*8>game.HEAPF32.length)
          throw Error('Invalid Wang sprite batch');
      }
      renderer.draw(game.HEAPF32,ptr/4,count,refresh);
      frames++;
      schedule();
    } catch (error) {
      failure=String(error); close(); throw error;
    }
  }

  try {
    const canvas=api.createCanvas();
    listen('Hide',pause); listen('Show',resume);
    listen('TouchStart',e=>touch(e,'start')); listen('TouchMove',e=>touch(e,'move'));
    listen('TouchEnd',e=>touch(e,'end')); listen('TouchCancel',e=>touch(e,'cancel'));
    if (api.onWindowResize && api.offWindowResize) listen('WindowResize',resize);
    const image=await readAtlas(api,config);
    const hd=hdTable ? await loadHd(api,hdTable) : null;
    function stop(error) {
      if (closed) return;
      failure=String(error);
      close();
      console.error('BlackEngine '+backend+' stopped:',failure);
    }
    if (requested!=='webgl2') {
      try {
        renderer=await createRenderer(api,canvas,image,width,height,stop,volume,hd);
        if (closed) throw Error(failure || 'Mini-game closed during WebGPU startup');
        view=renderer.resize(windowInfo());
      } catch (error) {
        if (renderer) renderer.close();
        renderer=null;
        if (closed || requested!=='auto') throw error;
        fallbackReason=String(error);
        console.warn('BlackEngine trying WebGL2 after WebGPU startup failed:',fallbackReason);
      }
    }
    if (!renderer) {
      backend='webgl2';
      try {
        renderer=spriteGL(createWebGL2,canvas,image,width,height,stop,volume,hd);
        if (closed) {renderer.close();throw Error(failure || 'Mini-game closed during WebGL2 startup');}
        view=renderer.resize(windowInfo());
      } catch (error) {
        if (!fallbackReason) throw error;
        throw Error('WebGPU: '+fallbackReason+'; WebGL2: '+error);
      }
    }
    game._BEGameInit();
    instance=game._BEGameCreate();
    if (!instance) throw Error('Wang game creation failed');
    ptr=game._malloc(8192*4);
    if (!ptr || ptr%4) throw Error('Wang sprite allocation failed');
    ready=true;
    schedule();
    return {close,stats};
  } catch (error) { close(); throw error; }
}

module.exports={start};
