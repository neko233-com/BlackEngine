'use strict';
const {createRenderer}=require('./webgpu.js');
const {validatePost}=require('./post.js');

// The package entry supplies wx or tt and a ready, local Wang module.
// No browser globals, downloaded code, hidden canvas or synthetic gameplay.
function loadAtlas(api,path) {
  return new Promise((resolve,reject)=>{
    const image=api.createImage();
    const loaded=()=>{
      if (image.width!==512 || image.height!==512) reject(Error('Expected a 512x512 sprite atlas'));
      else resolve(image);
    };
    const failed=()=>reject(Error('Cannot load sprite atlas: '+path));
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

async function start(api,game,config) {
  const {width,height}=config;
  if (config.backend!==undefined && config.backend!=='webgpu') throw Error('Mini-game requires WebGPU');
  const volume=config.post==null ? null : validatePost(config.post);
  if (![width,height].every(n=>Number.isInteger(n) && n>0 && n<=65536))
    throw Error('Invalid game design resolution');
  if (game._BEParticlesMode!==undefined) throw Error('Mini-game particle rendering is unavailable');
  for (const method of ['_BEGameInit','_BEGameCreate','_BEGameFrame','_BEGameSprites','_BEGameDestroy','_malloc','_free'])
    if (typeof game[method]!=='function') throw Error('Missing Wang sprite ABI: '+method);

  const audio=sounds(api,config.audio), pose=new Float32Array(68);
  const removals=[];
  let hidden=false,closed=false,ready=false,instance=0,ptr=0,renderer,view;
  let request=null,last,carry=0,frames=0,count=0,buttons=0,drag,held=0,pending=0;
  let failure='';
  function listen(name,fn) {
    const off='off'+name,on='on'+name;
    if (typeof api[on]!=='function' || typeof api[off]!=='function')
      throw Error('Missing mini-game lifecycle/input: '+name);
    api[on](fn);
    removals.push(()=>api[off](fn));
  }
  function resetInput() { drag=null; held=pending=buttons=0; }
  function resize() {
    if (!renderer || closed) return;
    try {
      view=renderer.resize(api.getWindowInfo ? api.getWindowInfo() : api.getSystemInfoSync());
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
    return {backend:'webgpu',gpu:renderer?renderer.stats():null,
      frames,buttons,hidden,closed,failure,sprites:count,pose:Array.from(pose.subarray(0,19)),
      viewport:Object.assign({},view),audio:audio.stats()};
  }
  function touch(event,phase) {
    if (hidden || !ready || closed) return;
    const changed=event.changedTouches || event.touches || [];
    if (!changed.length && (phase==='cancel' || phase==='end')) { resetInput(); return; }
    for (let i=0;i<changed.length;i++) {
      const point=changed[i];
      const active=drag && drag.id===point.identifier;
      if (phase==='end' || phase==='cancel') {
        if (active) { drag=null; held=0; if (phase==='cancel') pending&=~15; }
        continue;
      }
      const x=point.clientX===undefined ? point.pageX : point.clientX;
      const y=point.clientY===undefined ? point.pageY : point.clientY;
      if (!Number.isFinite(x) || !Number.isFinite(y)) continue;
      if (phase==='move') {
        if (!active) continue;
        const dx=x-drag.x,dy=y-drag.y;
        held=(dx<-8 ? 1 : dx>8 ? 2 : 0) | (dy<-8 ? 4 : dy>8 ? 8 : 0);
        pending=held | (pending&~15);
        continue;
      }
      const u=(x-view.x)/view.width,v=(y-view.y)/view.height;
      if (u<0 || u>1 || v<0 || v>1) continue;
      if (u>=0.86 && v<=0.14) {
        resetInput(); pending=128; audio.play(2);
      } else if (pose[2]===1) {
        if (!pending) { pending=u<1/3 ? 16 : u<2/3 ? 32 : 64; audio.play(1); }
      } else if (!drag) drag={id:point.identifier,x,y};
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
      buttons=held|pending;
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
    const created=await createRenderer(api,canvas,image,width,height,error=>{
      if (closed) return;
      failure=String(error);
      close();
      console.error('BlackEngine WebGPU stopped:',failure);
    },volume);
    if (closed) {
      created.close();
      throw Error(failure || 'Mini-game closed during WebGPU startup');
    }
    renderer=created;
    resize();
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
