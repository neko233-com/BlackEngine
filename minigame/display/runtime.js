// WeChat adapters only. Input, hit testing, UI, worlds and fixed ticks stay in Wang.
function utf8(buffer,ptr,size) {
  const bytes=new Uint8Array(buffer,ptr,size);
  let text='';
  for(let i=0;i<bytes.length && bytes[i];) {
    const a=bytes[i++];
    if(a<128){text+=String.fromCharCode(a);continue;}
    let rest=a<224?1:a<240?2:3, code=a&((1<<(6-rest))-1);
    while(rest--) code=code*64+(bytes[i++]&63);
    text+=String.fromCodePoint(code);
  }
  return text;
}
function startDisplay(api, wasm, animate) {
  const canvas=api.createCanvas(), fs=api.getFileSystemManager();
  const index=JSON.parse(fs.readFileSync('display.bin','utf8')), profile=index.profile;
  const info=api.getSystemInfoSync(), locale=(info.language||'').toLowerCase();
  const language=/^zh/.test(locale)?(/tw|hk|mo|hant/.test(locale)?2:1):0;
  const loading=['Loading','加载中','載入中'][language];
  const surface=api.createCanvas(), ctx=surface.getContext('2d',{willReadFrequently:true});
  const gl=canvas.getContext('webgl2',{alpha:false,depth:true,antialias:true,preserveDrawingBuffer:false});
  if(!gl || !gl.texImage3D) throw Error('WebGL2 required');
  let width,height,ratio;
  function resize(e) {
    width=e.windowWidth;height=e.windowHeight;
    ratio=e.pixelRatio||info.pixelRatio||1;
    canvas.width=Math.round(width*ratio);canvas.height=Math.round(height*ratio);
  }
  resize(info);
  if(api.onWindowResize) api.onWindowResize(resize);
  const images=new Map(), audio=index.audio.split(/\s+/), loops=new Map();
  const path=key=>index.assets[key].parts[0].path;
  const sources=index.textures.split(/\s+/);
  const read=part=>{
    const bytes=new Uint8Array(fs.readCompressedFileSync({filePath:part.path,compressionAlgorithm:'br'}));
    if(bytes.length!==part.length) throw Error('Resource length '+part.path);
    return bytes;
  };
  const cache=new Map(), wanted=new Set();
  function prefetch(ptr) {
    const key=utf8(memory(),ptr);
    if(!fs.readCompressedFile || !profile.subpackages.prefetch) return 1;
    wanted.add(key);
    if(cache.has(key)) return cache.get(key).pending?0:1;
    const entry={pending:true};
    cache.set(key,entry);
    Promise.all(index.assets[key].parts.map(part=>new Promise((resolve,reject)=>{
      fs.readCompressedFile({filePath:part.path,compressionAlgorithm:'br',
        success:res=>res.data.byteLength===part.length?resolve(new Uint8Array(res.data)):reject(Error(part.path)),
        fail:reject});
    }))).then(parts=>{entry.parts=parts;entry.pending=false;},()=>{entry.pending=false;});
    return 0;
  }
  let display,game,pendingImage,hidden=false,failed=false,scheduled=false,last=0,acc=0;
  const memory=()=>display.memory.buffer;
  function asset(ptr,dst,size) {
    const key=utf8(memory(),ptr);
    const record=index.assets[key];
    if(!record) {
      const value=index[key];
      if(typeof value!=='string') throw Error('Missing resource '+key);
      if(dst) {
        const target=new Uint8Array(memory(),dst,size);
        for(let i=0;i<value.length;++i) target[i]=value.charCodeAt(i);
      }
      return value.length;
    }
    if(dst) {
      if(size!==record.length) throw Error('Asset view changed');
      const staged=cache.get(key);
      cache.delete(key);
      let i=0;
      for(const part of record.parts) {
        new Uint8Array(memory(),dst,part.length).set(staged && staged.parts?staged.parts[i]:read(part));
        dst+=part.length;
        ++i;
      }
    }
    return record.length;
  }
  function bitmapSize(ptr,px,dst) {
    const key=utf8(memory(),ptr), dims=new Int32Array(memory(),dst,2);
    if(!px) {
      pendingImage=images.get(key);
      if(!pendingImage) throw Error('Missing image '+key);
      dims.set([pendingImage.width,pendingImage.height]);
      return;
    }
    const font='bold '+px+'px sans-serif';
    ctx.font=font;
    const w=Math.max(2,Math.ceil(ctx.measureText(key).width+px*0.25));
    const h=Math.ceil(px*1.55);
    if(surface.width<w) surface.width=w;
    if(surface.height<h) surface.height=h;
    ctx.clearRect(0,0,w,h);
    ctx.font=font;
    ctx.fillStyle='#ffffff';
    ctx.textAlign='center';
    ctx.textBaseline='middle';
    ctx.fillText(key,w/2,h/2);
    maskWidth=w;maskHeight=h;dims.set([w,h]);
  }
  function bitmapMask(ptr,size) {
    const w=maskWidth,h=maskHeight;
    new Uint8Array(memory(),ptr,size).set(ctx.getImageData(0,0,w,h).data);
  }
  let maskWidth=0,maskHeight=0;
  function sample(id,gain,loop,channel,rate) {
    let current=loops.get(channel);
    if(loop && current && current.id!==id) {
      current.ctx.destroy();loops.delete(channel);current=null;
    }
    if(!id || hidden) return;
    const sound=audio[id-1];
    if(!sound) throw Error('Invalid audio index '+id);
    const a=loop && current?current.ctx:api.createInnerAudioContext();
    a.volume=Math.min(1,Math.max(0,gain));
    if('playbackRate' in a) a.playbackRate=Math.min(2,Math.max(.5,rate));
    if(loop && current) return;
    a.loop=!!loop;
    if(loop) loops.set(channel,{id,ctx:a});
    else a.onEnded(()=>a.destroy());
    a.onError(()=>{if(loop && loops.get(channel) && loops.get(channel).ctx===a) loops.delete(channel);a.destroy();});
    a.src=path(sound+'.wav');
    a.play();
  }
  const device=createDevice(gl,index,memory,()=>pendingImage);
  const imports={wx:{...device,asset,prefetch,bitmapSize,bitmapMask,sample},
    env:{emscripten_notify_memory_growth(){}},
    wasi_snapshot_preview1:{
      fd_close:()=>8,environ_get:()=>0,
      environ_sizes_get(a,b){const v=new DataView(memory());v.setUint32(a,0,true);v.setUint32(b,0,true);return 0;}
    }};
  const load=(name,imports)=>wasm.instantiate(name,imports).then(result=>(result.instance||result).exports);
  function input(kind,id,x,y) { if(!game.input(kind,id,x||0,y||0)) throw Error('Wang input failed'); }
  function touches(kind) {
    return e=>{
      const scale=Math.min(width/profile.width,height/profile.height);
      for(const t of e.changedTouches) input(kind,t.identifier,(t.clientX-width/2)/scale+profile.width/2,
        (t.clientY-height/2)/scale+profile.height/2);
    };
  }
  function draw(ticks) {
    const n=game.present(ticks), dst=display.receive(n);
    if(!n || !dst) throw Error('Wang display list failed');
    const frame=new Uint8Array(game.memory.buffer,game.frame(),n);
    new Uint8Array(memory(),dst,n).set(frame);
    if(!display.render(canvas.width,canvas.height)) throw Error('Invalid display packet');
  }
  function schedule() {
    if(!scheduled && !failed && !hidden) {scheduled=true;animate(next);}
  }
  function next(time) {
    scheduled=false;
    if(hidden || failed) return;
    try {
      const now=Number.isFinite(time)?time:Date.now();
      acc+=last?Math.max(0,Math.min(133,now-last))*0.06:0;
      last=now;
      const ticks=Math.floor(acc);
      acc-=ticks;
      input(10,0,acc,0);
      draw(ticks);
      wanted.clear();
      if(profile.subpackages.prefetch && display.warm()) device.warmProgram();
      for(const key of cache.keys()) if(!wanted.has(key)) cache.delete(key);
      schedule();
    } catch(error) {failed=true;failDisplay(error);}
  }
  async function init() {
    api.showLoading({title:loading,mask:true});
    const loadCode=Promise.all([load('game.wasm',{env:{report:(p,n)=>console.error(utf8(game.memory.buffer,p,n))}}),
                                load('display.wasm',imports)]);
    const loadGroup=name=>new Promise((resolve,reject)=>api.loadSubpackage({name,success:resolve,
      fail:e=>reject(Error(name+' '+e.errMsg))}));
    const groups=Promise.all(index.groups.map(loadGroup)).then(async()=>{
      for(let offset=0;offset<sources.length;offset+=5) {
        await Promise.all(sources.slice(offset,offset+5).map(key=>new Promise((resolve,reject)=>{
          const img=api.createImage();
          img.onload=()=>{images.set(key,img);resolve();};
          img.onerror=()=>reject(Error('Image '+key));
          img.src=path(key);
        })));
      }
    });
    const [code]=await Promise.all([loadCode,groups]);
    [game,display]=code;
    display._initialize();
    const image=new Uint8Array(fs.readFileSync('player.bin'));
    const ptr=game.reserve(image.byteLength);
    new Uint8Array(game.memory.buffer,ptr,image.byteLength).set(image);
    if(!game.boot(language)) throw Error('Wang boot failed');
    input(8,0,info.screenRefreshRate||60,0);
    draw(0);
    api.onTouchStart(touches(1));api.onTouchMove(touches(2));
    api.onTouchEnd(touches(3));api.onTouchCancel(touches(3));
    api.onHide(()=>{hidden=true;last=acc=0;input(4,0);for(const a of loops.values()) a.ctx.pause();});
    api.onShow(()=>{if(hidden && !failed) {hidden=false;schedule();}});
    api.hideLoading();
    console.info('[BlackEngine] Wang display ready',canvas.width,canvas.height);
    schedule();
  }
  return init();
}
function failDisplay(e) {
  console.error('[BlackEngine]',e && e.stack || e);
  wx.hideLoading();
  wx.showModal({title:'BlackEngine',content:String(e),showCancel:false});
}
try {startDisplay(wx,WXWebAssembly,requestAnimationFrame).catch(failDisplay);}
catch(e){failDisplay(e);}
