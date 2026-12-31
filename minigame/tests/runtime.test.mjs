import test from 'node:test';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {buildRemoteManifest} from '../package.mjs';
import {platform} from './host.mjs';
import runtime from '../runtime/runtime.js';

const globals=['requestAnimationFrame','cancelAnimationFrame','navigator','GameGlobal'];
const saved=globals.map(key=>Object.getOwnPropertyDescriptor(globalThis,key));
test.afterEach(()=>{
  for(const [i,key] of globals.entries()) {
    if(saved[i]) Object.defineProperty(globalThis,key,saved[i]);
    else delete globalThis[key];
  }
});

const config={width:1920,height:1080,atlas:'atlas.png',audio:{1:'tap.wav',2:'back.wav'}};
const volume={format:'be.post/1',enabled:true,brightness:13,contrast:272,saturation:181,
  vignette_strength:144,vignette_radius:83,bloom_threshold:122,bloom_strength:117,tonemap:true};
function fixture(options) {
  const host=platform(options);
  Object.assign(globalThis,host.clock);
  const frames=[];
  const game={
    HEAPF32:new Float32Array(8193),
    _BEGameInit(){},_BEGameCreate(){return 7;},
    _malloc(n){assert.equal(n,32768);return 4;},
    _free(ptr){assert.equal(ptr,4);this.freed=(this.freed||0)+1;},
    _BEGameDestroy(id){assert.equal(id,7);this.destroyed=(this.destroyed||0)+1;},
    _BEGameFrame(id,ticks,bits,ptr){
      assert.equal(id,7);assert.equal(ptr,4);
      frames.push([ticks,bits]);
      this.HEAPF32=new Float32Array(8193);
      this.HEAPF32[3]=this.state||0;
      return 1;
    },
    _BEGameSprites(id,w,h,ptr){
      assert.deepEqual([id,w,h,ptr],[7,1920,1080,4]);
      this.HEAPF32=new Float32Array(8193);
      this.HEAPF32.set(this.batch || [.5,.5,1,1,31,0xff8022,1,0],1);
      return this.batch ? this.batch.length/8 : 1;
    }
  };
  return {host,game,frames,run:(extra,gl,loader)=>runtime.start(host.api,game,{...config,...extra},gl,loader)};
}
function requireFailure(app,game,host) {
  const stats=app.stats();
  assert(stats.closed && stats.failure);
  app.close();host.clean();
  assert.equal(game.destroyed,1);assert.equal(game.freed,1);
  return stats.failure;
}

for(const wx of [true,false]) test((wx?'wx':'tt')+' draws one ordered WebGPU instance batch',async()=>{
  const {host,game,run}=fixture({wx,format:wx?'bgra8unorm':'rgba8unorm'});
  if (wx) {delete host.api.gpu;host.api.getGPU=async()=>host.gpu;}
  else delete host.device.createRenderPipelineAsync;
  game.batch=new Float32Array([.5,.5,-.5,.5,31,0xff8022,.5,Math.PI/2, .8,.2,.2,.3,15,0x204060,1,0]);
  const app=await run();
  host.pump(0);host.pump(8);
  const stats=app.stats();
  assert.equal(stats.backend,'webgpu');
  assert.equal(stats.gpu.source,wx?'api.getGPU()':'api.gpu');
  assert.deepEqual(host.contexts,['webgpu']);
  const shared=readFileSync(new URL('../../web/sprites.wgsl',import.meta.url),'utf8');
  const normalized=code=>code.replace(/\r\n/g,'\n').trim();
  assert.deepEqual(host.shaders.map(normalized),[normalized(shared)]);
  assert.deepEqual(host.uniforms[0].slice(0,2),[1920,1080]);
  assert.deepEqual(host.draws,[2,2]);
  assert.deepEqual(host.uploads,[new Uint8Array(game.batch.buffer)]);
  assert.equal(stats.gpu.draws,2);assert.equal(stats.gpu.uploads,1);
  assert.deepEqual(host.viewports[0],[0,150,1600,900]);
  assert.equal(host.atlases.length,1);
  app.close();host.clean();
});

for (const wx of [true,false]) test((wx?'wx':'tt')+' grades only the fitted sprite picture, including after resize',async()=>{
  const {host,run}=fixture({wx,format:wx?'bgra8unorm':'rgba8unorm'});
  if (!wx) delete host.device.createRenderPipelineAsync;
  const app=await run({post:volume});
  host.pump(0);host.pump(1);
  host.emit('Hide');host.emit('Show');host.pump(30000);
  if (!wx) {host.canvas.width=800;host.canvas.height=1600;}
  host.resize(400,800);host.pump(30001);
  const first=[0,150,1600,900],second=[0,575,800,450];
  assert.deepEqual(host.targets,[[1600,1200],[800,1600]]);
  assert.deepEqual(host.postDraws,[first,first,first,second]);
  assert.deepEqual(host.uniforms,[[1920,1080],first,second]);
  assert.equal(host.shaders.length,2);
  assert.equal(host.uploads.length,1);
  assert.equal(app.stats().gpu.postDraws,4);
  app.close();host.clean();
});

test('missing and disabled volumes do not allocate or draw a post pass',async()=>{
  for (const post of [null,undefined,{...volume,enabled:false}]) {
    const {host,run}=fixture();
    const app=await run({post});
    host.pump(0);host.resize(400,800);host.pump(17);
    assert.equal(host.shaders.length,1);
    assert.deepEqual(host.postDraws,[]);
    assert.deepEqual(host.targets,[]);
    assert.equal(app.stats().gpu.postDraws,0);
    app.close();host.clean();
  }
});

test('invalid post settings fail before acquiring a platform canvas',async()=>{
  for (const post of [false,{},[volume],{...volume,enabled:1},{...volume,enabled:false,brightness:129}]) {
    const {host,run}=fixture();
    delete host.api.createCanvas;
    await assert.rejects(run({post}),/post/);
    host.clean();
  }
});

test('rejected post pipeline and failed initial binding abort startup',async()=>{
  for (const phase of ['createRenderPipelineAsync','createBindGroup']) {
    const {host,run}=fixture();
    const original=host.device[phase].bind(host.device);
    host.device[phase]=desc=>{
      if (desc.label!=='BlackEngine Post FX') return original(desc);
      if (phase==='createRenderPipelineAsync') return Promise.reject(Error('bad post pipeline'));
      throw Error('bad post binding');
    };
    await assert.rejects(run({post:volume}),/bad post/);
    assert.deepEqual(host.draws,[]);
    host.clean();
  }
});

test('device loss interrupts post compilation and discards a late result',{timeout:2000},async()=>{
  const {host,run}=fixture();
  let complete;
  host.device.createRenderPipelineAsync=desc=>{
    const pipeline=host.device.createRenderPipeline(desc);
    if (!desc.label) return Promise.resolve(pipeline);
    return new Promise(resolve=>{
      complete=()=>resolve(pipeline);
      void host.lose();
    });
  };
  await assert.rejects(run({post:volume}),/WebGPU device lost/);
  host.clean();
  complete();
  await new Promise(resolve=>setImmediate(resolve));
  host.clean();
});

test('post target resize and draw failures release the whole session',async()=>{
  for (const phase of ['resize','draw']) {
    const {host,game,run}=fixture();
    const app=await run({post:volume});host.pump(0);
    if (phase==='resize') {
      host.device.createBindGroup=()=>{throw Error('post target failed');};
      assert.throws(()=>host.resize(400,800),/post target failed/);
    } else {
      const create=host.device.createCommandEncoder;
      host.device.createCommandEncoder=()=>{
        const encoder=create(),begin=encoder.beginRenderPass;
        encoder.beginRenderPass=desc=>{
          if (desc.label) throw Error('post draw failed');
          return begin(desc);
        };
        return encoder;
      };
      assert.throws(()=>host.pump(1),/post draw failed/);
    }
    assert.match(requireFailure(app,game,host),/post/);
    assert.equal(host.draws.length,1);
  }
});

test('navigator-based hosts expose the selected GPU source',async()=>{
  for(const source of ['GameGlobal','globalThis']) {
    const {host,run}=fixture();
    delete host.api.gpu;
    globalThis.GameGlobal={};
    Object.defineProperty(globalThis,'navigator',{configurable:true,writable:true,value:{}});
    globalThis[source].navigator={gpu:host.gpu};
    const app=await run();host.pump(0);
    assert.equal(app.stats().gpu.source,source+'.navigator.gpu');
    assert.deepEqual(host.contexts,['webgpu']);
    app.close();host.clean();
  }
});

test('maximum ABI batch starts at the current heap pointer and fits one draw',async()=>{
  const {host,game,run}=fixture();
  game.batch=new Float32Array(8192);
  game.batch.set([.5,.5,.1,.1,255,0xffffff,1,1.5],8184);
  const app=await run();host.pump(0);
  assert.deepEqual(host.draws,[1024]);
  assert.deepEqual(host.uploads,[new Uint8Array(game.batch.buffer)]);
  app.close();host.clean();
});

test('one-shot choices survive a zero-tick frame and split a delayed frame',async()=>{
  const {host,game,frames,run}=fixture();
  game.state=1;
  const app=await run();
  host.pump(0);
  for(const [i,x] of [100,400,700].entries()) {
    host.touch('Start',x,300);host.touch('End',x,300);
    host.pump(i*500);
    if (i===0) {assert.deepEqual(frames.at(-1),[0,16]);host.pump(200);}
    assert.deepEqual(frames.slice(-2),[[1,16<<i],[7,0]]);
  }
  assert.deepEqual(host.played,['tap.wav','tap.wav','tap.wav']);
  assert.equal(host.uploads.length,4);
  assert.equal(host.voices.size,1);
  assert.deepEqual(app.stats().audio,{requested:3,errors:0});
  app.close();app.close();host.clean();assert.equal(game.freed,1);assert.equal(game.destroyed,1);
});
test('one drag owner, cancel, short drags, hidden and resized screens',async()=>{
  const {host,frames,run}=fixture({wx:false});
  const app=await run();host.pump(0);
  host.touch('Start',200,300);host.touch('Start',200,300,2);
  host.touch('Move',150,350);host.touch('End',300,300,2);
  host.pump(17);assert.deepEqual(frames.at(-1),[1,9]);
  host.touch('Cancel',100,300);host.pump(34);assert.deepEqual(frames.at(-1),[1,0]);
  host.touch('Start',200,300);host.touch('Move',250,250);host.touch('End',250,250);
  host.pump(134);assert.deepEqual(frames.slice(-2),[[1,6],[5,0]]);
  host.resize(400,800);host.touch('Start',390,10);
  assert.equal(host.played.length,0);
  host.touch('Start',390,300);host.emit('Hide');host.stopped();host.touch('Start',390,300);
  assert.equal(host.played.length,1);
  for(const voice of host.voices) assert(!voice.active);
  host.emit('Show');host.emit('Show');host.pump(6000);
  assert.deepEqual(frames.at(-1),[0,0]);app.close();host.clean();
});
test('hidden while atlas loads; request id zero can be cancelled',async()=>{
  const {host,run}=fixture();const pending=run();host.emit('Hide');
  const app=await pending;host.stopped();host.emit('Show');app.close();host.clean();
});

test('viewport honors the device limit; resize drops input and keeps top-left touch coordinates',async()=>{
  const {host,frames,run}=fixture({limit:1024});
  const app=await run();host.pump(0);
  assert.deepEqual(host.viewports[0],[0,96,1024,576]);
  host.touch('Start',200,300);host.touch('Move',150,300);
  host.resize(400,800);host.pump(17);
  assert.deepEqual(host.viewports.at(-1),[0,368,512,288]);
  assert.deepEqual(frames.at(-1),[1,0]);
  host.touch('Start',390,285);host.touch('Start',390,514);
  host.touch('Start',NaN,300);host.pump(34);
  assert.deepEqual(frames.at(-1),[1,0]);assert.deepEqual(host.played,[]);
  host.touch('Start',390,290);host.pump(51);
  assert.deepEqual(frames.at(-1),[1,128]);assert.deepEqual(host.played,['back.wav']);
  app.close();host.clean();
});

test('touches fallback, dead zone, owner release and empty cancel',async()=>{
  const {host,frames,run}=fixture();
  const app=await run();host.pump(0);
  host.emit('TouchStart',{touches:[{identifier:0,clientX:200,clientY:300}]});
  host.touch('Move',208,292,0);host.pump(17);
  assert.deepEqual(frames.at(-1),[1,0]);
  host.touch('Move',209,291,0);host.pump(34);
  assert.deepEqual(frames.at(-1),[1,6]);
  host.emit('TouchCancel',{changedTouches:[]});host.pump(51);
  assert.deepEqual(frames.at(-1),[1,0]);
  host.touch('Start',300,300,2);host.touch('Move',280,300,2);
  host.touch('End',280,300,2);host.pump(68);host.pump(85);
  assert.deepEqual(frames.slice(-2),[[1,1],[1,0]]);
  app.close();host.clean();
});

test('audio failures are counted, do not stall simulation and release pooled voices',async t=>{
  const {host,frames,run}=fixture();
  const warnings=t.mock.method(console,'warn',()=>{});
  const app=await run();host.pump(0);host.touch('Start',780,80);
  const [voice]=host.voices;
  voice.error({errMsg:'decode failed'});
  voice.play=()=>{throw Error('busy');};
  host.touch('Start',780,80);host.pump(17);
  assert.deepEqual(frames.at(-1),[1,128]);
  assert.deepEqual(app.stats().audio,{requested:1,errors:2});
  assert.equal(warnings.mock.callCount(),2);
  app.close();host.clean();
});

const binary={atlasBytes:'assets/sprites.bin'};
test('filesystem atlas loads RGBA bytes once without image decoding',async()=>{
  const data=new Uint8Array(512*512*4);data.set([10,20,30,40],data.length-4);
  const paths=[];
  const {host,run}=fixture({binary:true,load(path){paths.push(path);return data;}});
  delete host.api.createImage;delete host.device.queue.copyExternalImageToTexture;
  const app=await run(binary);host.pump(0);host.pump(17);
  assert.deepEqual(paths,[binary.atlasBytes]);assert.deepEqual(host.atlases,[data]);
  app.close();host.clean();
});
test('packaged PNG remains usable without a filesystem API',async()=>{
  const {host,run}=fixture({wx:false});
  const app=await run(binary);host.pump(0);
  assert.equal(host.atlases[0].width,512);
  app.close();host.clean();
});
test('invalid or unreadable atlas bytes stop startup',async()=>{
  for (const load of [()=>new Uint8Array(1),()=>{throw Error('read error');}]) {
    const {host,run}=fixture({binary:true,load});
    await assert.rejects(run(binary),/atlas|sprites\.bin|read error|RGBA/i);
    host.clean();assert.deepEqual(host.atlases,[]);
  }
});

test('WebGPU-only package rejects unsupported backends before canvas creation',async()=>{
  for(const backend of ['webgl','webgl2','auto','',null]){
    const {host,run}=fixture();
    delete host.api.createCanvas;
    await assert.rejects(run({backend}),/requires WebGPU/);
    assert.deepEqual(host.contexts,[]);host.clean();
  }
});

test('wx auto prefers WebGPU and does not switch after device loss',async()=>{
  const {host,run,game}=fixture();
  const app=await run({backend:'auto'},()=>assert.fail('WebGL2 not needed'));
  host.pump(0);
  assert.equal(app.stats().backend,'webgpu');
  assert.equal(app.stats().fallbackReason,'');
  await host.lose();
  assert.match(requireFailure(app,game,host),/device lost/);
});

test('wx WebGPU base library unsupported falls back to WebGL2 in auto mode',async()=>{
  const {host,run}=fixture();
  host.api.getGPU=async()=>{throw Error('当前环境不支持 WebGPU');};
  let draws=0,destroyed=0;
  function gl(canvas,sprites,fail,post) {
    return {
      limit:2048,
      uploadTexture(){return 'atlas';},
      draw(){draws++;},
      destroy(){destroyed++;}
    };
  }
  const app=await run({backend:'auto'},gl);
  host.pump(0);
  assert.equal(app.stats().backend,'webgl2');
  assert.match(app.stats().fallbackReason,/当前环境不支持 WebGPU/);
  assert.equal(draws,1);
  app.close();host.clean();
  assert.equal(destroyed,1);
});

test('metal package boots WebGL2 on WeChat DevTools simulator instead of blank screen', async () => {
  const {host,run}=fixture({wx:true});
  const baseWin=host.api.getWindowInfo;
  host.api.getSystemInfoSync=()=>({...baseWin(),platform:'devtools'});
  host.api.getWindowInfo=()=>({...baseWin(),platform:'devtools'});
  host.api.createMetalContext=()=>null;
  host.api.getGPU=async()=>{throw Error('当前环境不支持 WebGPU');};
  let gpuCalls=0;
  const realGetGPU=host.api.getGPU;
  host.api.getGPU=async()=>{gpuCalls++;return realGetGPU();};
  let glDraws=0;
  const app=await run({backend:'metal'},()=>({
    uploadTexture(){return 'atlas';},draw(){glDraws++;},destroy(){}
  }));
  host.pump(0);
  assert.equal(app.stats().backend,'webgl2');
  assert.equal(app.stats().requested,'metal');
  assert.equal(glDraws,1);
  assert.match(app.stats().fallbackReason,/requires WeChat iOS/);
  assert.equal(gpuCalls,0,'wx.getGPU must not be called on devtools simulator');
  app.close();host.clean();
});

test('Tuanjie chain: unusable Metal falls back to WebGPU before WebGL2', async () => {
  const {host,run}=fixture({wx:true});
  const baseWin=host.api.getWindowInfo;
  host.api.getSystemInfoSync=()=>({...baseWin(),platform:'ios'});
  host.api.getWindowInfo=()=>({...baseWin(),platform:'ios'});
  const used=[];
  host.api.createMetalContext=()=>{used.push('metal-probe');return null;}; // unusable bridge
  host.api.getGPU=async()=>{used.push('webgpu-probe');return host.gpu;};
  const origCreate=host.device.createTexture.bind(host.device);
  host.device.createTexture=desc=>{used.push('webgpu-create');return origCreate(desc);};
  const app=await run({backend:'auto'});
  host.pump(0);
  assert.equal(app.stats().backend,'webgpu');
  assert.equal(app.stats().requested,'auto');
  assert(used.includes('metal-probe') && used.includes('webgpu-probe') && used.includes('webgpu-create'));
  app.close();host.clean();
});

test('Tuanjie chain: unusable Metal and WebGPU fall back to WebGL2', async () => {
  const {host,run}=fixture({wx:true});
  host.api.createMetalContext=()=>null;
  host.api.getGPU=async()=>{throw Error('当前环境不支持 WebGPU');};
  let glDraws=0;
  const app=await run({backend:'auto'},()=>({
    uploadTexture(){return 'atlas';},draw(){glDraws++;},destroy(){}
  }));
  host.pump(0);
  assert.equal(app.stats().backend,'webgl2');
  assert.equal(glDraws,1);
  assert.match(app.stats().fallbackReason,/WebGPU/);
  app.close();host.clean();
});

test('wx readFile returning Uint8Array atlas view boots WebGL2', async () => {
  const {host,run}=fixture({binary:true,binaryView:true,load:()=>new Uint8Array(512*512*4)});
  const app=await run({backend:'webgl2',atlas:'atlas.bin',atlasBytes:'atlas.bin'},()=>({
    uploadTexture(){return 'atlas';},draw(){},destroy(){}
  }));
  host.pump(0);
  assert.equal(app.stats().backend,'webgl2');
  assert.equal(app.stats().gpu.uploads,1);
  app.close();host.clean();
});

for (const mode of ['adapter','pipeline','context','configure','forced']) {
  test('wx WebGL2 selection: '+mode,async()=>{
    const raw=mode==='adapter';
    const {host,run,game}=fixture(raw?{binary:true,load:()=>new Uint8Array(512*512*4)}:{});
    let attempts=0,destroyed=0,lose;
    if (mode==='pipeline') host.device.createRenderPipelineAsync=async()=>{throw Error('bad pipeline');};
    if (mode==='context') host.canvas.getContext=name=>{host.contexts.push(name);return null;};
    if (mode==='configure') host.context.configure=()=>{throw Error('configuration failed');};
    host.gpu.requestAdapter=async()=>{attempts++;return mode==='adapter'?null:host.adapter;};
    const draws=[];
    function gl(canvas,sprites,fail,post) {
      assert.equal(canvas,host.canvas);
      assert.equal(sprites,true);
      assert.equal(post.enabled,true);
      lose=fail;
      return {
        limit:2048,
        uploadTexture(data){
          assert.deepEqual([data.width,data.height,data.layers],[512,512,1]);
          if(raw) assert.equal(data.pixels.byteLength,512*512*4);
          else assert.equal(data.image.width,512);
          return 'atlas';
        },
        draw({width,height,batch,start,count,detail,view}){
          assert.deepEqual([width,height,start,count,detail],[1920,1080,1,1,'atlas']);
          assert.equal(canvas.width,view.bw);
          assert.equal(canvas.height,view.bh);
          if(batch) assert.equal(batch,game.HEAPF32);
          draws.push(!!batch);
        },
        destroy(){destroyed++;}
      };
    }
    const forced=mode==='forced';
    const app=await run({backend:forced?'webgl2':'auto',post:volume,atlasBytes:'atlas.bin'},gl);
    assert.equal(attempts,forced?0:1);
    assert.deepEqual(host.contexts,['context','configure'].includes(mode)?['webgpu']:[]);
    host.pump(0);host.pump(1);
    host.resize(2700,1500);host.pump(18);
    assert.deepEqual(draws,[true,false,true]);
    const state=app.stats();
    assert.equal(state.backend,'webgl2');
    assert.equal(!!state.fallbackReason,!forced);
    assert.equal(state.viewport.bw,2048);
    assert.equal(state.gpu.uploads,2);
    assert.equal(state.gpu.postDraws,3);
    lose(Error('context lost'));
    assert.match(requireFailure(app,game,host),/context lost/);
    assert.equal(destroyed,1);
    assert(app.stats().gpu.lost);
  });
}

test('wx auto reports both startup failures and releases a rejected texture',async()=>{
  const {host,run}=fixture();
  host.gpu.requestAdapter=async()=>null;
  let destroyed=0;
  await assert.rejects(run({backend:'auto'},()=>({
    uploadTexture(){throw Error('atlas upload');},destroy(){destroyed++;}
  })),/WebGPU.*adapter.*WebGL2.*atlas upload/);
  assert.equal(destroyed,1);
  host.clean();
});

for(const event of ['WindowResize','Show']) test(event+' with invalid dimensions closes the session',async()=>{
  const {host,game,run}=fixture({wx:event==='WindowResize'});
  const app=await run({backend:'webgpu'});
  host.pump(0);host.touch('Start',780,80);
  if(event==='Show') {
    host.emit('Hide');host.stopped();
    host.api.getSystemInfoSync=()=>({windowWidth:400,windowHeight:-1});
  } else {
    host.api.getWindowInfo=()=>({windowWidth:640,windowHeight:480,pixelRatio:NaN});
  }
  assert.throws(()=>host.emit(event),/Invalid mini-game dimensions/);
  assert.match(requireFailure(app,game,host),/Invalid mini-game dimensions/);
  assert.equal(host.draws.length,1);
});

test('bad design dimensions fail before allocating a canvas or a session',async()=>{
  for(const width of [0,-1,0.5,Infinity,65537]){
    const {host,run}=fixture();
    delete host.api.createCanvas;
    await assert.rejects(run({width}),/design resolution/);
    host.clean();
  }
});

test('a show event before assets arrive does not request an early frame',async()=>{
  const {host,frames,run}=fixture();
  const pending=run();
  host.emit('Hide');host.emit('Show');host.stopped();
  host.touch('Start',780,80);
  const app=await pending;
  host.pump(30000);
  assert.deepEqual(frames,[[0,0]]);assert.deepEqual(host.played,[]);
  app.close();host.clean();
});

test('startup failures release acquired resources',async()=>{
  for(const mode of ['allocation','atlas','dimensions','abi','particles','create','input']) {
    const {host,game,run}=fixture();
    if (mode==='allocation') game._malloc=()=>0;
    if (mode==='atlas') host.api.createImage=()=>({set src(value){this.onerror();}});
    if (mode==='dimensions') host.api.createImage=()=>({width:512,height:1,set src(value){this.onload();}});
    if (mode==='abi') delete game._BEGameFrame;
    if (mode==='particles') game._BEParticlesMode=()=>1;
    if (mode==='create') game._BEGameCreate=()=>0;
    if (mode==='input') delete host.api.offTouchMove;
    await assert.rejects(run(),/allocation|atlas|ABI|particle|creation|lifecycle/);
    host.clean();if(mode==='allocation') assert.equal(game.destroyed,1);
  }
});

for (const mode of ['api','adapter','context','device','format','loss','limit','pipeline','upload']) {
  test('WebGPU unavailable: '+mode+' never falls back',async()=>{
    const {host,run}=fixture({limit:mode==='limit'?256:4096});
    if (mode==='api') {
      delete host.api.gpu;
      Object.defineProperty(globalThis,'navigator',{configurable:true,value:{}});
      globalThis.GameGlobal={};
    }
    if (mode==='adapter') host.gpu.requestAdapter=async()=>null;
    if (mode==='context') host.canvas.getContext=name=>{host.contexts.push(name);return null;};
    if (mode==='format') delete host.gpu.getPreferredCanvasFormat;
    if (mode==='loss') delete host.device.lost;
    if (mode==='device') host.adapter.requestDevice=async()=>{throw Error('device denied');};
    if (mode==='pipeline') host.device.createRenderPipelineAsync=async()=>{throw Error('bad pipeline');};
    if (mode==='upload') delete host.device.queue.copyExternalImageToTexture;
    await assert.rejects(run(),/WebGPU|device denied|bad pipeline|copyExternalImageToTexture/i);
    host.clean();assert.deepEqual(host.draws,[]);
  });
}

test('asynchronous validation errors from a device scope abort startup',async()=>{
  const {host,run}=fixture();
  const scopes=[];
  host.device.pushErrorScope=filter=>scopes.push(filter);
  host.device.popErrorScope=async()=>scopes.pop()==='validation'?{message:'invalid texture usage'}:null;
  await assert.rejects(run(),/invalid texture usage/);
  host.clean();
});

for(const stage of ['pipeline','scope']) test('device loss interrupts pending '+stage,{timeout:2000},async()=>{
  const {host,run}=fixture();
  const hang=()=>new Promise(()=>{void host.lose();});
  if(stage==='pipeline') host.device.createRenderPipelineAsync=hang;
  else {
    host.device.pushErrorScope=()=>{};
    host.device.popErrorScope=hang;
  }
  await assert.rejects(run(),/WebGPU device lost/i);
  host.clean();
});
test('lost and uncaptured GPU errors close exactly once, including while hidden',async t=>{
  const errors=t.mock.method(console,'error',()=>{});
  for(const mode of ['lost','hidden','validation']) {
    const {host,game,run}=fixture();
    const app=await run();host.pump(0);host.touch('Start',780,80);
    if(mode==='hidden') host.emit('Hide');
    if(mode==='validation') host.fault('invalid pass');
    else await host.lose();
    const failure=requireFailure(app,game,host);
    assert.match(failure,mode==='validation'?/invalid pass/:/WebGPU device lost/i);
    assert.equal(app.stats().gpu.lost,mode!=='validation');
    assert.equal(host.draws.length,1);
  }
  assert.equal(errors.mock.callCount(),3);
  // A fresh host can start after a terminal device error; no retry on the old session.
  const {host,run}=fixture();
  const app=await run();host.pump(0);app.close();
  await host.lose();host.clean();assert.equal(app.stats().failure,'');
});

test('invalid batch, pose, frame or submission stops the loop',async()=>{
  for (const mode of ['count','pose','frame','submit']) {
    const {host,game,run}=fixture();const app=await run();
    if(mode==='count') game._BEGameSprites=()=>1025;
    if(mode==='pose') game._BEGameFrame=()=>{game.HEAPF32=new Float32Array(68);return 1;};
    if(mode==='frame') game._BEGameFrame=()=>0;
    if(mode==='submit') host.device.queue.submit=()=>{throw Error('submit failed');};
    assert.throws(()=>host.pump(0),/batch|pose|frame|submit/);
    requireFailure(app,game,host);
  }
});

const flush=()=>new Promise(resolve=>setTimeout(resolve,0));
const pngHeader=(width,height)=>{
  const b=Buffer.alloc(24);
  b.set([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a]);
  b.writeUInt32BE(13,8);b.write('IHDR',12,'latin1');b.writeUInt32BE(width,16);b.writeUInt32BE(height,20);
  return b;
};
const hdFiles=['assets/hd/0.png','assets/hd/1.png','assets/hd/2.jpg'];
const hdPack={width:16,height:8,files:hdFiles};
const jpegHeader=(width,height)=>{
  const b=Buffer.alloc(20);b.set([0xff,0xd8,0xff,0xc0,0x00,0x0b,0x08],0);
  b.writeUInt16BE(height,7);b.writeUInt16BE(width,9);b.set([0x03,0,0,0,0,0,0],11);
  return b;
};
function hdImage(path) {
  if (path==='atlas.png') return pngHeader(512,512);
  if (path.endsWith('.jpg')) return jpegHeader(16,8);
  if (hdFiles.includes(path)) return pngHeader(16,8);
  throw Error('missing '+path);
}

test('WebGPU loads and uploads HD layers on demand',async()=>{
  const {host,game,run}=fixture({load:hdImage});
  game.batch=new Float32Array([.5,.5,1,1,4097,0,1,0]); // HD layer 1
  const app=await run({hd:hdPack});
  host.pump(0);
  assert.equal(host.hdLayers.length,0);
  await flush();
  assert.equal(host.hdLayers.length,1);
  assert.deepEqual(host.hdLayers.map(x=>({layer:x.layer,w:x.source.width,h:x.source.height})),
    [{layer:1,w:16,h:8}]);
  assert.equal(app.stats().gpu.hdLayers,3);
  assert.equal(app.stats().gpu.hdLoaded,1);
  host.pump(1);
  assert.equal(host.atlases.length,1);
  assert.equal(host.shaders.length,1);
  // Background warming uploads the remaining layers across frames.
  for (let i=0;i<4;i++) { await flush();host.pump(2+i); }
  assert.deepEqual(host.hdLayers.map(x=>x.layer).sort(),[0,1,2]);
  assert.equal(app.stats().gpu.hdLoaded,3);
  app.close();host.clean();
});

test('WebGL2 lazily uploads HD layers and can fall back to decoded pixels',async()=>{
  let seen=null,uploaded=new Map(),rejected=0,destroyed=0;
  const gl=()=>({
    limit:4096,
    uploadTexture(){return 'atlas';},
    createArrayTexture({width,height,layers}){
      assert.deepEqual([width,height,layers],[16,8,3]);
      attachment= {uploaded,rejected:()=>rejected++};
      return {
        texture:{handle:'hd',destroy(){}},
        width,height,layers,
        loaded(){return uploaded.size;},
        setLayer(index,source){
          if (index===0 && source.image) {
            assert.deepEqual([source.image.width,source.image.height],[16,8]);
            throw Error('array image upload unsupported');
          }
          if (source.image) assert.deepEqual([source.image.width,source.image.height],[16,8]);
          else {
            assert.equal(source.pixels.length,16*8*4);
            assert.equal(source.pixels.constructor,Uint8Array);
          }
          uploaded.set(index,source.image ? 'image' : 'pixels');
        }
      };
    },
    draw(args){seen=args;},
    destroy(){destroyed++;},
  });
  let attachment=null;
  const {host,game,run}=fixture({load:hdImage});
  game.batch=new Float32Array([.5,.5,1,1,4096,0,1,0]); // HD layer 0
  // Fake a mini-game 2D canvas for the pixel decode fallback.
  host.api.createOffscreenCanvas=({width,height})=>{
    assert.deepEqual([width,height],[16,8]);
    return {getContext(name){assert.equal(name,'2d');return {
      clearRect(){},
      drawImage(){},
      getImageData(x,y,w,h){
        assert.deepEqual([x,y,w,h],[0,0,16,8]);
        return {data:new Uint8ClampedArray(16*8*4).fill(127)};
      }
    };}};
  };
  const app=await run({backend:'webgl2',hd:hdPack},gl);
  host.pump(0);
  await flush();
  assert.equal(seen,null);
  host.pump(1);
  assert.equal(seen.detail,'atlas');assert.equal(seen.hd.texture.handle,'hd');
  assert.equal(app.stats().gpu.hdLayers,3);
  assert.equal(app.stats().gpu.hdLoaded,1);
  assert.equal(uploaded.get(0),'pixels');
  // Warm the remaining image-uploadable layers.
  for (let i=0;i<4;i++) { await flush();host.pump(2+i); }
  assert.equal(app.stats().gpu.hdLoaded,3);
  assert.equal(uploaded.get(1),'image');
  assert.equal(uploaded.get(2),'image');
  app.close();
  assert.equal(destroyed,1);
  host.clean();
});

test('HD tables validate before canvas creation and image failures are explicit',async()=>{
  const bad=[
    {width:16,height:8,files:['assets/hd/1.png','assets/hd/0.png']},
    {width:16,height:8,files:['assets/hd/0.webp']},
    {width:16,height:8,files:[]},
    {width:16,height:8,files:Array.from({length:65},(_,i)=>'assets/hd/'+i+'.png')},
    {width:4,height:4,files:['assets/hd/0.png']},
    {width:16,height:8,files:['assets/hd/0.png'],extra:1},
  ];
  for (const hd of bad) {
    const {host,run}=fixture();
    delete host.api.createCanvas;
    await assert.rejects(run({hd}),/HD layer/);
    assert.deepEqual(host.contexts,[]);host.clean();
  }
  {
    const {host,game,run}=fixture({load:path=>path==='atlas.png'?pngHeader(512,512):pngHeader(8,8)});
    game.batch=new Float32Array([.5,.5,1,1,4096,0,1,0]);
    const app=await run({hd:hdPack});
    host.pump(0);await flush();
    assert.match(app.stats().failure,/Expected a 16x8 HD layer/);
    assert.equal(app.stats().closed,true);
    host.clean();
  }
  {
    const {host,game,run}=fixture({load:path=>{if(path==='atlas.png')return pngHeader(512,512);
      throw Error('missing');}});
    game.batch=new Float32Array([.5,.5,1,1,4096,0,1,0]);
    const app=await run({hd:hdPack});
    host.pump(0);await flush();
    assert.match(app.stats().failure,/missing|Cannot load HD layer/);
    assert.equal(app.stats().closed,true);
    host.clean();
  }
});

test('ui touch policy maps configurable zones with multi-touch and disables gestures',async()=>{
  const ui={input:'touch',touch:{tap:false,drag:false,menu:false,choice:'off',
    zones:[{key:'K',x:0.6,y:0.6,w:0.2,h:0.2},{key:'L',x:0.8,y:0.6,w:0.2,h:0.2}]}};
  const {host,frames,run}=fixture();
  const app=await run({ui});host.pump(0);
  host.touch('Start',100,100);host.touch('End',100,100);host.pump(17);
  assert.deepEqual(frames.at(-1),[1,0]);
  host.touch('Start',520,420,1);host.pump(34);
  assert.deepEqual(frames.at(-1),[1,32]);
  host.pump(51);assert.deepEqual(frames.at(-1),[1,32]);
  host.touch('Start',700,420,2);host.pump(68);
  assert.deepEqual(frames.at(-1),[1,96]);
  host.touch('End',520,420,1);host.pump(85);
  assert.deepEqual(frames.at(-1),[1,64]);
  host.touch('End',700,420,2);host.pump(102);
  assert.deepEqual(frames.at(-1),[1,0]);
  host.touch('Start',780,80);host.touch('End',780,80);host.pump(119);
  assert.deepEqual(frames.at(-1),[1,0]);
  app.close();host.clean();
});

test('ui touch policy can disable choice thirds and drag while keeping taps',async()=>{
  {
    const {host,game,frames,run}=fixture();
    game.state=1;
    const app=await run({ui:{touch:{choice:'off'}}});host.pump(0);
    host.touch('Start',400,300);host.touch('End',400,300);host.pump(17);
    assert.deepEqual(frames.at(-1),[1,16]);
    app.close();host.clean();
  }
  {
    const {host,frames,run}=fixture();
    const app=await run({ui:{touch:{drag:false}}});host.pump(0);
    host.touch('Start',200,300);host.touch('Move',100,300);host.pump(17);
    assert.deepEqual(frames.at(-1),[1,0]);
    host.touch('End',100,300);host.pump(34);
    assert.deepEqual(frames.at(-1),[1,16]);
    app.close();host.clean();
  }
});

test('invalid ui touch policy rejects startup before creating graphics',async()=>{
  for (const ui of [
    {}, {input:'keyboard'}, {touch:{tap:1}}, {touch:{choice:'halves'}},
    {touch:{zones:[{key:'Z',x:0,y:0,w:1,h:1}]}},
    {touch:{zones:[{key:'K',x:0.8,y:0,w:0.5,h:1}]}},
    {touch:{zones:[{key:'K',x:0,y:0,w:1,h:1,extra:1}]}}
  ]) {
    const {host,run}=fixture();
    delete host.api.createCanvas;
    await assert.rejects(run({ui}),/ui|touch zone/);
    assert.deepEqual(host.contexts,[]);host.clean();
  }
});

function fakeLoader(names, failing=new Set()) {
  const state=new Map(),done=new Set();
  const loader={
    packages:names.slice(),calls:[],prefetchCalls:[],hideCalls:0,
    isLoaded:name=>done.has(name),
    loaded:()=>names.filter(name=>done.has(name)),
    hide(){loader.hideCalls++;},
    prefetch(concurrency){loader.prefetchCalls.push(concurrency);return Promise.resolve();},
    load(name){
      loader.calls.push(name);
      if(!names.includes(name)) return Promise.reject(Error('Unknown subpackage: '+name));
      if(state.has(name)) return state.get(name);
      const task=Promise.resolve().then(()=>{
        if(failing.has(name)) throw Error('download failed: '+name);
        done.add(name);
      });
      state.set(name,task);
      return task;
    }
  };
  return loader;
}
const wavBytes=()=>{const b=Buffer.alloc(12);b.write('RIFF',0,'ascii');b.write('WAVE',8,'ascii');return b;};

test('lazy subpackages load the core atlas first and fetch HD/audio on demand',async()=>{
  const loader=fakeLoader(['pkg1','pkg2','pkg3']);
  const {host,game,run}=fixture({load:path=>{
    if(path.endsWith('sprites.png')) return pngHeader(512,512);
    if(path.endsWith('.png')) return pngHeader(16,8);
    if(path.endsWith('.wav')) return wavBytes();
    throw Error('unexpected '+path);
  }});
  game.batch=new Float32Array([.5,.5,1,1,4096,0,1,0]);
  const app=await run({
    backend:'webgpu',
    atlas:'pkg1/assets/sprites.png',
    hd:{width:16,height:8,files:['pkg2/assets/hd/0.png']},
    audio:{2:'pkg3/assets/back.wav'},
    subpackages:{core:['pkg1'],loading:'lazy',prefetch:false}
  },undefined,loader);
  assert.deepEqual(loader.calls,['pkg1']);
  assert.equal(loader.hideCalls,0);
  host.pump(0); // waits for HD package pkg2 before the first draw
  assert.deepEqual(loader.calls,['pkg1','pkg2']);
  assert.equal(host.draws.length,0);
  await flush();
  host.pump(1);
  assert.equal(host.draws.length,1);
  assert.equal(loader.hideCalls,1);
  assert.deepEqual(loader.prefetchCalls,[]); // prefetch disabled
  assert.deepEqual(loader.loaded(),['pkg1','pkg2']);
  const state=app.stats();
  assert.deepEqual(state.packages,{loaded:['pkg1','pkg2'],total:['pkg1','pkg2','pkg3']});
  assert.equal(state.gpu.hdLayers,1);
  assert.equal(state.gpu.hdLoaded,1);
  // Menu touch requests audio in pkg3, which loads lazily before playing.
  host.touch('Start',780,80);host.touch('End',780,80);
  assert.ok(loader.calls.includes('pkg3'));
  await flush();
  assert.equal(app.stats().audio.requested,1);
  assert.deepEqual(host.played,['pkg3/assets/back.wav']);
  app.close();host.clean();
});

test('lazy subpackages prefetch non-core packages after the first frame',async()=>{
  const loader=fakeLoader(['pkg1','pkg2']);
  const {host,run}=fixture({load:path=>{
    if(path.endsWith('sprites.png')) return pngHeader(512,512);
    throw Error('unexpected '+path);
  }});
  const app=await run({
    backend:'webgpu',
    atlas:'pkg1/assets/sprites.png',
    subpackages:{core:['pkg1'],loading:'lazy',prefetch:true}
  },undefined,loader);
  assert.deepEqual(loader.calls,['pkg1']);
  assert.deepEqual(loader.prefetchCalls,[]);
  host.pump(0);
  assert.equal(loader.hideCalls,1);
  assert.deepEqual(loader.prefetchCalls,[2]);
  app.close();host.clean();
});

test('subpackage startup failures and invalid loaders reject before graphics',async()=>{
  {
    const loader=fakeLoader(['pkg1'],new Set(['pkg1']));
    const {host,run}=fixture();
    await assert.rejects(run({atlas:'pkg1/assets/sprites.png'},undefined,loader),/download failed: pkg1/);
    assert.deepEqual(loader.calls,['pkg1']);
    assert.equal(loader.hideCalls,1);
    host.clean();
  }
  {
    const {host,run}=fixture();
    delete host.api.createCanvas;
    await assert.rejects(run({},undefined,{}),/Invalid subpackage loader/);
    await assert.rejects(run({subpackages:{core:['bad'],loading:'lazy',prefetch:true}}),/Invalid subpackage metadata/);
    assert.deepEqual(host.contexts,[]);host.clean();
  }
});

test('lazy HD layer waits cover multi-layer frames and reject invalid tiles',async()=>{
  const loader=fakeLoader(['pkg1']);
  const {host,game,run}=fixture({load:path=>{
    if(path.endsWith('sprites.png')) return pngHeader(512,512);
    if(path.endsWith('.png')) return pngHeader(16,8);
    throw Error('unexpected '+path);
  }});
  game.batch=new Float32Array([
    .5,.5,1,1,4096,0,1,0,
    .2,.2,1,1,4097,0,1,0
  ]);
  const app=await run({
    backend:'webgpu',
    atlas:'pkg1/assets/sprites.png',
    hd:{width:16,height:8,files:['pkg1/assets/hd/0.png','pkg1/assets/hd/1.png']},
    subpackages:{core:['pkg1'],loading:'eager',prefetch:false}
  },undefined,loader);
  host.pump(0);
  await flush();
  host.pump(1);
  assert.equal(host.hdLayers.length,2);
  assert.deepEqual(host.hdLayers.map(x=>x.layer).sort(),[0,1]);
  assert.equal(app.stats().gpu.hdLoaded,2);
  app.close();host.clean();
  {
    const bad=fixture({load:path=>path==='atlas.png'?pngHeader(512,512):pngHeader(16,8)});
    bad.game.batch=new Float32Array([.5,.5,1,1,4098,0,1,0]); // layer out of range
    const app2=await bad.run({backend:'webgpu',
      hd:{width:16,height:8,files:['assets/hd/0.png','assets/hd/1.png']}});
    assert.throws(()=>bad.host.pump(0),/Invalid Wang HD layer/);
    assert.equal(app2.stats().closed,true);
    bad.host.clean();
  }
});


test('remote CDN assets download, cache, retry and integrate with atlas, HD and audio',async()=>{
  const calls={},urls=[],loading=[],hidden=[],files=new Set();
  const {host,game,run}=fixture({load:path=>{
    if(path.includes('sprites')) return pngHeader(512,512);
    if(path.includes('.png')) return pngHeader(16,8);
    if(path.includes('.wav')) return wavBytes();
    throw Error('unexpected '+path);
  }});
  host.api.env={USER_DATA_PATH:'userdata'};
  host.api.showLoading=o=>loading.push(o);
  host.api.hideLoading=()=>hidden.push(1);
  host.api.getFileSystemManager=()=>({
    accessSync(path){if(!files.has(path)) throw Error('ENOENT');},
    copyFileSync(from,to){files.add(to);}
  });
  host.api.downloadFile=({url,timeout,success,fail})=>{
    urls.push({url,timeout});
    calls[url]=(calls[url]||0)+1;
    if(url.endsWith('hd/0.png') && calls[url]===1) { fail({errMsg:'timeout'}); return; }
    const flat=url.split('/').slice(-2).join('_').replace(/[^A-Za-z0-9._-]/g,'_');
    success({statusCode:200,tempFilePath:'tmp/'+flat});
  };
  game.batch=new Float32Array([.5,.5,1,1,4096,0,1,0]);
  const app=await run({
    backend:'webgpu',
    atlas:'remote/assets/sprites.png',
    hd:{width:16,height:8,files:['remote/assets/hd/0.png']},
    audio:{2:'remote/assets/2.wav'},
    remote:{baseUrl:'https://cdn.example.com/game',cache:true,assets:['atlas','audio','hd']}
  });
  assert.equal(loading.length,1);
  assert.deepEqual({...loading[0]},{title:'加载中',mask:true});
  assert.deepEqual(urls.map(u=>u.url),['https://cdn.example.com/game/assets/sprites.png']);
  assert.equal(files.has('userdata/be_remote_assets_sprites.png'),true);
  host.pump(0); // waits for remote HD layer before drawing
  assert.equal(host.draws.length,0);
  await flush();
  host.pump(1);
  assert.equal(host.draws.length,1);
  assert.equal(hidden.length,1);
  assert.equal(calls['https://cdn.example.com/game/assets/hd/0.png'],2); // retried once
  assert.equal(files.has('userdata/be_remote_assets_hd_0.png'),true);
  assert.equal(app.stats().gpu.hdLoaded,1);
  host.touch('Start',780,80);host.touch('End',780,80);
  await flush();
  assert.equal(app.stats().audio.requested,1);
  assert.deepEqual(host.played,['userdata/be_remote_assets_2.wav']);
  assert.deepEqual(app.stats().remote,{downloads:3,errors:0});
  app.close();host.clean();
});

test('remote configuration and missing assets fail before graphics',async()=>{
  {
    const {host,run}=fixture();
    await assert.rejects(run({backend:'webgpu',remote:{baseUrl:'http://cdn.example.com'}}),/Invalid remote configuration/);
    host.clean();
  }
  {
    const {host,run}=fixture();
    await assert.rejects(run({backend:'webgpu',remote:{baseUrl:'http://192.168.1.20:17890'}}),/Invalid remote configuration/);
    host.clean();
  }
  {
    const {host,run}=fixture();
    const app=await run({backend:'webgpu',
      remote:{baseUrl:'http://127.0.0.1:17890',cache:false,assets:['atlas']}});
    assert.deepEqual(app.stats().remote,{downloads:0,errors:0});
    app.close();host.clean();
  }
  {
    const {host,run}=fixture();
    await assert.rejects(run({backend:'webgpu',atlas:'remote/assets/sprites.png'}),/Remote asset/);
    host.clean();
  }
  {
    const {host,run}=fixture();
    host.api.downloadFile=({fail})=>fail({errMsg:'offline'});
    await assert.rejects(run({backend:'webgpu',atlas:'remote/assets/sprites.png',
      remote:{baseUrl:'https://cdn.example.com/game',cache:true,assets:['atlas']}}),/Cannot download remote\/assets\/sprites.png/);
    host.clean();
  }
});


test('remote RGBA atlas bytes download and read through the file system',async()=>{
  const files=new Set();
  const {host,run}=fixture({});
  host.api.env={USER_DATA_PATH:'ud'};
  host.api.downloadFile=({url,success})=>success({statusCode:200,tempFilePath:'tmp/'+url.split('/').pop()});
  host.api.getFileSystemManager=()=>({
    accessSync(path){if(!files.has(path)) throw Error('ENOENT');},
    copyFileSync(from,to){files.add(to);},
    readFile({filePath,success,fail}){
      if(filePath!=='ud/be_remote_assets_sprites.bin') { fail(Error('missing')); return; }
      success({data:new ArrayBuffer(512*512*4)});
    }
  });
  const app=await run({backend:'webgpu',atlas:'remote/assets/sprites.png',
    atlasBytes:'remote/assets/sprites.bin',
    remote:{baseUrl:'https://cdn.example.com/g',cache:true,assets:['atlas']}});
  host.pump(0);
  assert.equal(host.draws.length,1);
  assert.equal(files.has('ud/be_remote_assets_sprites.bin'),true);
  assert.deepEqual(app.stats().remote,{downloads:1,errors:0});
  app.close();host.clean();
});

// Synthetic local callback authority only: no remote service, real graphics or device.
test('startup footprint mock: selected raw atlas gates first input, optional audio does not',async()=>{
  const calls=[];
  const loader=fakeLoader(['pkg1']);
  const {host,game,frames,run}=fixture({binary:true,binaryView:true,load:path=>{
    if(path==='tmp/selected.bin') return Buffer.alloc(512*512*4);
    if(path==='tmp/tap.wav') return wavBytes();
    throw Error('unexpected '+path);
  }});
  let initialized=0,created=0,completed=false;
  game._BEGameInit=()=>{initialized++;};
  game._BEGameCreate=()=>{created++;return 7;};
  game.state=1;
  host.api.downloadFile=call=>calls.push(call);
  const start=run({backend:'webgpu',atlas:'remote/assets/sprites.png',atlasBytes:'remote/assets/sprites.bin',
    hd:{width:16,height:8,files:['remote/assets/hd/0.png']},audio:{1:'remote/assets/tap.wav'},
    subpackages:{core:[],loading:'lazy',prefetch:false},
    remote:{baseUrl:'https://startup.invalid/game',cache:false,assets:['atlas','hd','audio']}},undefined,loader)
    .then(app=>{completed=true;return app;});
  await flush();
  assert.deepEqual(calls.map(c=>c.url),['https://startup.invalid/game/assets/sprites.bin']);
  assert.equal(completed,false);assert.equal(initialized,0);assert.equal(created,0);
  assert.deepEqual(frames,[]);assert.deepEqual(host.draws,[]);host.stopped();
  host.touch('Start',100,300);host.touch('End',100,300); // pending startup must not retain this tap
  assert.deepEqual(frames,[]);
  calls[0].success({statusCode:200,tempFilePath:'tmp/selected.bin'});
  const app=await start;
  assert.equal(completed,true);assert.equal(initialized,1);assert.equal(created,1);
  assert.deepEqual(host.draws,[]);host.pump(0);
  assert.equal(host.draws.length,1);assert.deepEqual(frames,[[0,0]]);
  assert.equal(calls.length,1);assert.deepEqual(loader.prefetchCalls,[]);
  host.touch('Start',100,300);host.touch('End',100,300);
  assert.deepEqual(calls.map(c=>c.url),['https://startup.invalid/game/assets/sprites.bin','https://startup.invalid/game/assets/tap.wav']);
  assert.deepEqual(host.played,[]); // audio request deliberately unresolved
  host.pump(17);
  assert.deepEqual(frames.at(-1),[1,16]);assert.equal(host.draws.length,2);
  assert.deepEqual(host.played,[]);assert.equal(calls.length,2);
  assert.equal(app.stats().gpu.hdLoaded,0);assert.deepEqual(loader.calls,[]);
  calls[1].success({statusCode:200,tempFilePath:'tmp/tap.wav'});await flush();
  assert.deepEqual(host.played,['tmp/tap.wav']);assert.equal(app.stats().audio.requested,1);
  app.close();host.clean();assert.equal(game.destroyed,1);assert.equal(game.freed,1);
});

test('startup footprint mock: required PNG fallback failure never creates a playable frame',async()=>{
  const calls=[];
  const {host,game,frames,run}=fixture({load:path=>{throw Error('unexpected '+path);}});
  let initialized=0,created=0;
  game._BEGameInit=()=>{initialized++;};game._BEGameCreate=()=>{created++;return 7;};
  host.api.downloadFile=call=>calls.push(call); // no filesystem API: selected atlas is PNG fallback
  const start=run({backend:'webgpu',atlas:'remote/assets/sprites.png',atlasBytes:'remote/assets/sprites.bin',audio:{},
    remote:{baseUrl:'https://startup.invalid/game',cache:false,assets:['atlas']}});
  const failed=assert.rejects(start,/Cannot download remote\/assets\/sprites.png/);
  await flush();
  assert.deepEqual(calls.map(c=>c.url),['https://startup.invalid/game/assets/sprites.png']);
  assert.equal(initialized,0);assert.equal(created,0);assert.deepEqual(frames,[]);assert.deepEqual(host.draws,[]);host.stopped();
  host.touch('Start',100,300);host.touch('End',100,300);
  calls[0].fail({errMsg:'owned required unavailable'});
  assert.deepEqual(calls.map(c=>c.url),['https://startup.invalid/game/assets/sprites.png','https://startup.invalid/game/assets/sprites.png']);
  assert.equal(initialized,0);assert.equal(created,0);assert.deepEqual(frames,[]);assert.deepEqual(host.draws,[]);
  calls[1].fail({errMsg:'owned required unavailable'});await failed;
  assert.equal(calls.length,2);assert.equal(initialized,0);assert.equal(created,0);
  assert.deepEqual(frames,[]);assert.deepEqual(host.draws,[]);assert.deepEqual(host.played,[]);
  assert.equal(game.destroyed,undefined);assert.equal(game.freed,undefined);host.clean();
});

test('manifest cache refuses offline authority from another configured endpoint',async()=>{
  const A='https://cdn.example.invalid/game/a',B='https://cdn.example.invalid/game/b',C='https://other.example.invalid/game/a';
  const path='assets/sprites.bin',dataA=Buffer.alloc(512*512*4),dataB=Buffer.alloc(512*512*4);
  dataA[0]=17;dataB[0]=83;
  const manifest=data=>Buffer.from(JSON.stringify(buildRemoteManifest(new Map([['remote/'+path,data]]))));
  const ma=manifest(dataA),mb=manifest(dataB);
  const files=new Map(),get=q=>{if(!files.has(q)) throw Error('ENOENT '+q);return files.get(q);};
  let sequence=0;
  async function session(endpoint,online) {
    const requests=[];
    const {host,game,frames,run}=fixture({binary:true,binaryView:true,load:get});
    let app,error,initialized=0,created=0;
    game._BEGameInit=()=>{initialized++;};game._BEGameCreate=()=>{created++;return 7;};
    host.api.env={USER_DATA_PATH:'ud'};
    host.api.getFileSystemManager=()=>({
      accessSync(q){get(q);},readFileSync(q){return get(q);},
      readFile({filePath,success,fail}){queueMicrotask(()=>{try{success({data:Uint8Array.from(get(filePath))});}catch(e){fail(e);}});},
      copyFileSync(from,to){files.set(to,Buffer.from(get(from)));},
      unlinkSync(q){files.delete(q);}
    });
    host.api.downloadFile=({url,success,fail})=>{
      assert(url.startsWith(endpoint+'/'));const rel=url.slice(endpoint.length+1).split('?')[0];requests.push(rel);
      if(!online) {fail({errMsg:'owned offline'});return;}
      const bytes=rel==='manifest.json'?online.manifest:rel===path?online.data:null;assert(bytes,'unexpected '+rel);
      const temp='tmp/'+(++sequence);files.set(temp,bytes);
      success({statusCode:200,tempFilePath:temp});
    };
    let stats;
    try{
      try{app=await run({backend:'webgpu',atlas:'remote/assets/sprites.png',atlasBytes:'remote/'+path,audio:{},
        remote:{baseUrl:endpoint,cache:true,manifest:true,assets:['atlas']}});}
      catch(e){error=String(e);}
      if(app){host.pump(0);stats=app.stats();}
      return {error,requests,initialized,created,frames:[...frames],draws:host.draws.length,stats};
    }finally{if(app)app.close();host.clean();}
  }
  const first=await session(A,{manifest:ma,data:dataA});
  assert.equal(first.error,undefined);assert.equal(first.initialized,1);assert.equal(first.draws,1);
  assert.deepEqual(first.requests,['manifest.json',path]);assert.deepEqual(get('ud/be_remote_assets_sprites.bin'),dataA);
  // Explicit old generic cache from a prior deployment cannot prove endpoint identity.
  files.set('ud/be_remote_manifest.json',ma);
  for(const endpoint of [B,C]){
    const other=await session(endpoint,null);
    assert.match(other.error||'',/Cannot download remote\/manifest.json/, 'wrong endpoint accepted offline cache');
    assert.deepEqual(other.requests,['manifest.json','manifest.json']);
    assert.equal(other.initialized,0);assert.equal(other.created,0);assert.deepEqual(other.frames,[]);assert.equal(other.draws,0);
  }
  const aAgain=await session(A,null);
  assert.equal(aAgain.error,undefined);assert.equal(aAgain.draws,1);assert.equal(aAgain.stats.remote.manifestOffline,true);
  assert.deepEqual(aAgain.requests,['manifest.json','manifest.json']);assert.deepEqual(get('ud/be_remote_assets_sprites.bin'),dataA);
  const bFirst=await session(B,{manifest:mb,data:dataB});
  assert.equal(bFirst.error,undefined);assert.equal(bFirst.draws,1);
  assert.deepEqual(bFirst.requests,['manifest.json',path]);assert.deepEqual(get('ud/be_remote_assets_sprites.bin'),dataB);
  const bAgain=await session(B,null);
  assert.equal(bAgain.error,undefined);assert.equal(bAgain.draws,1);assert.equal(bAgain.stats.remote.manifestOffline,true);
  assert.deepEqual(bAgain.requests,['manifest.json','manifest.json']);
  const key=endpoint=>'ud/be_remote_manifest_'+createHash('sha256').update(Buffer.from(endpoint,'utf16le')).digest('hex')+'.json';
  assert.deepEqual(get(key(A)),ma);assert.deepEqual(get(key(B)),mb);assert.notEqual(key(A),key(B));
  assert.equal(files.has(key(C)),false);assert.deepEqual(get('ud/be_remote_manifest.json'),ma);
  const long=await session('https://cdn.example.invalid/'+('x'.repeat(512)),null);
  assert.match(long.error||'',/Invalid remote configuration/);assert.deepEqual(long.requests,[]);assert.equal(long.initialized,0);
});

const residencyPack={...hdPack,residentLayers:2};
function residencyBatch(ids) {
  return new Float32Array(ids.flatMap((tile,i)=>[.125+i/8,.75,1+i/4,-.5,tile,0x123456+i,.625,i/4]));
}
function remappedWitness(batch,tiles) {
  const out=batch.slice();
  for(let i=0;i<tiles.length;i++) out[i*8+4]=tiles[i];
  return out;
}

test('bounded WebGPU HD residency maps exact current batch and gates pending draws',async()=>{
  const loads=[],descriptors=[];
  const {host,game,run}=fixture({load:path=>{loads.push(path);return hdImage(path);}});
  const create=host.device.createTexture.bind(host.device);
  host.device.createTexture=desc=>{
    if(desc.label==='BlackEngine HD layers') descriptors.push(Array.from(desc.size));
    return create(desc);
  };
  let app;
  try {
    game.batch=residencyBatch([4096,4097,31]);
    app=await run({backend:'webgpu',hd:residencyPack});
    assert.deepEqual(descriptors,[[16,8,2]]);
    assert.deepEqual(loads,['atlas.png']);assert.equal(host.hdLayers.length,0);
    host.pump(0);host.stopped();assert.equal(host.draws.length,0);assert.equal(app.stats().gpu.hdResidencyPending,true);
    host.resize(400,800);host.emit('Hide');host.emit('Show');host.stopped();
    await flush();assert.deepEqual(loads,['atlas.png',hdFiles[0],hdFiles[1]]);
    assert.deepEqual(host.hdLayers.map(x=>x.layer),[0,1]);
    host.pump(1);assert.deepEqual(host.draws,[3]);
    assert.deepEqual(host.uploads.at(-1),new Uint8Array(game.batch.buffer));
    assert.deepEqual(game.HEAPF32.slice(1,1+game.batch.length),game.batch);
    assert.equal(app.stats().gpu.hdLayers,3);assert.equal(app.stats().gpu.hdResidentCapacity,2);assert.equal(app.stats().gpu.hdLoaded,2);
    const firstUploads=host.uploads.length;
    game.batch=residencyBatch([4097,4098,4097,31]);
    host.pump(18);host.stopped();assert.deepEqual(host.draws,[3]);assert.equal(host.uploads.length,firstUploads);
    await flush();assert.deepEqual(loads,['atlas.png',hdFiles[0],hdFiles[1],hdFiles[2]]);
    assert.deepEqual(host.hdLayers.map(x=>x.layer),[0,1,0]); // slot1 pinned, slot0 reused
    host.pump(19);assert.deepEqual(host.draws,[3,4]);
    const expected=remappedWitness(game.batch,[4097,4096,4097,31]);
    assert.deepEqual(host.uploads.at(-1),new Uint8Array(expected.buffer));assert.deepEqual(game.HEAPF32.slice(1,1+game.batch.length),game.batch);
    const after=host.uploads.length;
    host.pump(20);assert.equal(host.uploads.length,after);assert.deepEqual(host.draws,[3,4,4]);
    assert.equal(app.stats().gpu.hdLoaded,2);
    game.batch=residencyBatch([4096,4097,4098]);
    assert.throws(()=>host.pump(40),/HD resident layer capacity exceeded/);
    assert.deepEqual(loads,['atlas.png',...hdFiles]);assert.deepEqual(host.hdLayers.map(x=>x.layer),[0,1,0]);
    assert.deepEqual(host.draws,[3,4,4]);assert.equal(host.uploads.length,after);assert.equal(app.stats().closed,true);
  } finally {if(app)app.close();host.clean();}
  // Explicit bounded mode cannot allocate via auto/Metal or silently fall back.
  for(const backend of ['auto','metal']){
    const refusal=fixture({load:hdImage});
    await assert.rejects(refusal.run({backend,hd:residencyPack}),/requires explicit WebGPU or WebGL2/);
    assert.deepEqual(refusal.host.contexts,[]);refusal.host.clean();
  }
  const unavailable=fixture({load:hdImage});let fallback=0;
  const make=unavailable.host.device.createTexture.bind(unavailable.host.device);
  unavailable.host.device.createTexture=desc=>{if(desc.label==='BlackEngine HD layers')throw Error('owned HD allocation refusal');return make(desc);};
  await assert.rejects(unavailable.run({backend:'webgpu',hd:residencyPack},()=>{fallback++;throw Error('unexpected fallback');}),/No usable graphics backend/);
  assert.equal(fallback,0);unavailable.host.clean();
});

test('bounded WebGL2 HD residency preserves physical slots and fails closed on upload',async()=>{
  const loads=[],descriptors=[],uploads=[],draws=[],attempts=[];
  let fail=false,destroyed=0;
  const gl=()=>({limit:4096,uploadTexture(){return 'atlas';},
    createArrayTexture({width,height,layers}){
      descriptors.push([width,height,layers]);const resident=new Set();
      return {texture:{handle:'hd'},width,height,layers,loaded(){return resident.size;},
        setLayer(index,source){
          attempts.push([index,source.image?'image':'pixels']);
          assert(index>=0&&index<layers);
          if(fail)throw Error('owned upload failure');
          assert(source.image && source.image.width===width && source.image.height===height);
          uploads.push(index);resident.add(index);
        }};
    },
    draw(args){draws.push(args.batch?new Float32Array(args.batch.subarray(args.start,args.start+args.count*8)):null);},
    destroy(){destroyed++;}
  });
  const {host,game,run}=fixture({load:path=>{loads.push(path);return hdImage(path);}});
  host.api.createOffscreenCanvas=({width,height})=>({getContext(){return {clearRect(){},drawImage(){},getImageData(){return {data:new Uint8ClampedArray(width*height*4)};}};}});
  let app;
  try {
    game.batch=residencyBatch([4096,4097,31]);
    app=await run({backend:'webgl2',hd:residencyPack},gl);
    assert.deepEqual(descriptors,[[16,8,2]]);host.pump(0);host.stopped();assert.deepEqual(draws,[]);
    await flush();host.pump(1);assert.deepEqual(draws,[game.batch]);assert.deepEqual(game.HEAPF32.slice(1,1+game.batch.length),game.batch);
    game.batch=residencyBatch([4097,4098,4097,31]);
    host.pump(18);host.stopped();assert.equal(draws.length,1);
    await flush();host.pump(19);
    assert.deepEqual(draws.at(-1),remappedWitness(game.batch,[4097,4096,4097,31]));
    assert.deepEqual(game.HEAPF32.slice(1,1+game.batch.length),game.batch);
    assert.deepEqual(uploads,[0,1,0]);assert.deepEqual(loads,['atlas.png',...hdFiles]);assert.equal(app.stats().gpu.hdLoaded,2);
    host.pump(20);assert.equal(draws.at(-1),null); // unchanged batch uses previous buffer
    fail=true;game.batch=residencyBatch([4098,4096]);host.pump(40);host.stopped();
    assert.equal(draws.length,3);
    await flush();
    assert.equal(app.stats().closed,true);assert.match(app.stats().failure,/owned upload failure/);
    assert.deepEqual(attempts,[[0,'image'],[1,'image'],[0,'image'],[1,'image'],[1,'pixels']]);
    assert.deepEqual(uploads,[0,1,0]);assert.equal(draws.length,3);
    // Failed replacement invalidates the overwritten slot; untouched logical2 survives.
    assert.equal(app.stats().gpu.hdLoaded,1);assert.equal(app.stats().gpu.hdResidencyPending,false);
    assert.equal(destroyed,1);
  } finally {if(app)app.close();host.clean();}
});

test('continuously held UI zones survive all delayed-frame simulation ticks',async()=>{
  const ui={input:'touch',touch:{tap:false,drag:true,menu:false,choice:'off',
    zones:[{key:'right',x:0.6,y:0.6,w:0.2,h:0.2},{key:'K',x:0.8,y:0.6,w:0.2,h:0.2}]}};
  const {host,frames,run}=fixture();
  const app=await run({ui});
  try {
    host.pump(0);let at=frames.length;
    host.touch('Start',520,420,1);host.pump(50);
    assert.deepEqual(frames.slice(at),[[3,2]],'held UI right must survive all three catch-up ticks');
    at=frames.length;host.touch('Start',700,420,2);host.touch('End',700,420,2);host.pump(100);
    assert.deepEqual(frames.slice(at),[[1,34],[2,2]],'brief K pulse only first tick, right remains held');
    at=frames.length;host.touch('Start',700,420,2);host.pump(150);
    assert.deepEqual(frames.slice(at),[[3,34]],'two held zones survive all three ticks');
    at=frames.length;host.touch('End',520,420,1);host.pump(200);
    assert.deepEqual(frames.slice(at),[[3,32]]);
    at=frames.length;host.touch('End',700,420,2);host.pump(250);
    assert.deepEqual(frames.slice(at),[[3,0]]);
    // A continuous drag and held zone are combined for every simulation tick.
    at=frames.length;host.touch('Start',520,420,1);host.touch('Start',200,300,3);host.touch('Move',200,250,3);host.pump(300);
    assert.deepEqual(frames.slice(at),[[3,6]]);
    at=frames.length;host.touch('End',200,250,3);host.pump(350);
    assert.deepEqual(frames.slice(at),[[3,2]]);
    at=frames.length;host.touch('End',520,420,1);host.pump(400);
    assert.deepEqual(frames.slice(at),[[3,0]]);
    assert.deepEqual(host.played,[]);
  }finally{app.close();host.clean();}
});


test('touch input waits for first successful visible draw while required HD is pending',async()=>{
  const loader=fakeLoader(['pkg1']);
  let releaseHd,requested=0,debugShows=0;
  const ordinaryLoad=loader.load.bind(loader);
  loader.load=name=>{
    assert.equal(name,'pkg1');requested++;
    return new Promise(resolve=>{releaseHd=()=>ordinaryLoad(name).then(resolve);});
  };
  const {host,game,frames,run}=fixture({load:path=>path==='atlas.png'?pngHeader(512,512):path.endsWith('.wav')?wavBytes():pngHeader(16,8)});
  game.state=1;
  game.batch=new Float32Array([.5,.5,1,1,4096,0,1,0]);
  game.debugConsole={show(){debugShows++;},write(){}};
  let app;
  try {
    app=await run({backend:'webgpu',hd:{width:16,height:8,files:['pkg1/assets/hd/0.png']},
      subpackages:{core:[],loading:'lazy',prefetch:false},
      ui:{input:'touch',touch:{zones:[{key:'right',x:0.6,y:0.6,w:0.2,h:0.2}]}}},undefined,loader);
    assert.equal(app.stats().frames,0);host.pump(0);host.stopped();
    assert.equal(requested,1);assert.equal(typeof releaseHd,'function');assert.deepEqual(host.draws,[]);
    assert.deepEqual(frames,[[0,0]]);
    host.touch('Start',780,80,1);host.touch('End',780,80,1);
    assert.deepEqual(host.played,[],'no menu audio before first successful draw');
    host.touch('Start',100,300,2);host.touch('End',100,300,2);
    host.touch('Start',520,420,3);
    host.emit('TouchStart',{touches:[{identifier:4,clientX:100,clientY:300},{identifier:5,clientX:200,clientY:300},{identifier:6,clientX:300,clientY:300}]});
    assert.equal(debugShows,0);assert.deepEqual(host.played,[]);assert.equal(app.stats().audio.requested,0);
    assert.deepEqual(host.draws,[]);assert.deepEqual(frames,[[0,0]]);
    releaseHd();await flush();host.pump(1);
    assert.deepEqual(host.draws,[1]);assert.equal(app.stats().frames,1);assert.deepEqual(frames,[[0,0],[0,0]]);
    host.touch('End',520,420,3);host.pump(18);
    assert.deepEqual(frames.at(-1),[1,0]);assert.deepEqual(host.played,[]);
    host.touch('Start',100,300,7);host.touch('End',100,300,7);host.pump(35);
    assert.deepEqual(frames.at(-1),[1,16]);assert.deepEqual(host.played,['tap.wav']);
    assert.equal(app.stats().audio.requested,1);assert.equal(debugShows,0);
  } finally {if(app)app.close();host.clean();}
  assert.equal(game.destroyed,1);assert.equal(game.freed,1);
});

test('one physical HD slot reuses repeated A and switches to B but refuses A+B',async()=>{
  const {host,game,run}=fixture({load:hdImage});
  let app;
  try {
    game.batch=residencyBatch([4096,4096]);
    app=await run({backend:'webgpu',hd:{...hdPack,residentLayers:1}});
    host.pump(0);host.stopped();await flush();host.pump(1);
    assert.deepEqual(host.draws,[2]);assert.deepEqual(host.hdLayers.map(x=>x.layer),[0]);assert.equal(app.stats().gpu.hdResidentCapacity,1);
    host.pump(18);assert.deepEqual(host.draws,[2,2]);assert.equal(host.hdLayers.length,1);
    game.batch=residencyBatch([4097,4097]);host.pump(35);host.stopped();assert.deepEqual(host.draws,[2,2]);
    await flush();host.pump(36);assert.deepEqual(host.draws,[2,2,2]);assert.deepEqual(host.hdLayers.map(x=>x.layer),[0,0]);
    assert.deepEqual(host.uploads.at(-1),new Uint8Array(remappedWitness(game.batch,[4096,4096]).buffer));
    const uploads=host.uploads.length;
    game.batch=residencyBatch([4096,4097]);assert.throws(()=>host.pump(53),/HD resident layer capacity exceeded/);
    assert.deepEqual(host.draws,[2,2,2]);assert.equal(host.uploads.length,uploads);assert.equal(host.hdLayers.length,2);assert.equal(app.stats().closed,true);
  } finally {if(app)app.close();host.clean();}
});


test('deferred audio requests from before hide never resume stale playback',async()=>{
  // A remote download remains shared/cacheable, but the old playback intent expires.
  {
    const calls=[],files=new Set();
    const {host,game,frames,run}=fixture({load:path=>path==='atlas.png'?pngHeader(512,512):wavBytes()});
    game.state=1;host.api.env={USER_DATA_PATH:'userdata'};
    host.api.getFileSystemManager=()=>({
      accessSync(path){if(!files.has(path))throw Error('ENOENT');},
      copyFileSync(from,to){assert.equal(from,'tmp/tap.wav');files.add(to);}
    });
    host.api.downloadFile=call=>calls.push(call);
    let app;
    try {
      app=await run({audio:{1:'remote/assets/tap.wav'},remote:{baseUrl:'https://audio.invalid/game',cache:true,assets:['audio']}});
      host.pump(0);host.touch('Start',100,300);host.touch('End',100,300);
      assert.deepEqual(calls.map(c=>c.url),['https://audio.invalid/game/assets/tap.wav']);assert.deepEqual(host.played,[]);
      host.emit('Hide');host.stopped();
      calls[0].success({statusCode:200,tempFilePath:'tmp/tap.wav'});await flush();
      assert.equal(files.has('userdata/be_remote_assets_tap.wav'),true);
      assert.deepEqual(host.played,[],'hidden deferred remote audio must not play');
      assert.equal(host.voices.size,0);assert.deepEqual(app.stats().audio,{requested:0,errors:0});
      host.emit('Show');host.pump(1);assert.deepEqual(frames.at(-1),[0,0]);
      host.touch('Start',100,300);host.touch('End',100,300);host.pump(18);await flush();
      assert.deepEqual(frames.at(-1),[1,16]);assert.deepEqual(host.played,['userdata/be_remote_assets_tap.wav']);
      assert.equal(calls.length,1);assert.deepEqual(app.stats().audio,{requested:1,errors:0});
    }finally{if(app)app.close();host.clean();}
  }
  // A shared subpackage completed after hide/show also cannot replay old intent.
  {
    const loader=fakeLoader(['pkg1']);const ordinaryLoad=loader.load.bind(loader);
    let release,requests=0;
    loader.load=name=>{assert.equal(name,'pkg1');requests++;return new Promise(resolve=>{release=()=>ordinaryLoad(name).then(resolve);});};
    const {host,game,frames,run}=fixture({load:path=>path==='atlas.png'?pngHeader(512,512):wavBytes()});game.state=1;
    let app;
    try {
      app=await run({audio:{1:'pkg1/assets/tap.wav'},subpackages:{core:[],loading:'lazy',prefetch:false}},undefined,loader);
      host.pump(0);host.touch('Start',100,300);host.touch('End',100,300);
      assert.equal(requests,1);assert.equal(typeof release,'function');
      host.emit('Hide');host.stopped();host.emit('Show');host.pump(1);assert.deepEqual(frames.at(-1),[0,0]);
      release();await flush();
      assert.equal(loader.isLoaded('pkg1'),true);assert.deepEqual(host.played,[],'resumed app cannot play pre-hide subpackage audio');
      assert.equal(host.voices.size,0);assert.deepEqual(app.stats().audio,{requested:0,errors:0});
      host.touch('Start',100,300);host.touch('End',100,300);host.pump(18);
      assert.deepEqual(frames.at(-1),[1,16]);assert.deepEqual(host.played,['pkg1/assets/tap.wav']);
      assert.equal(requests,1);assert.deepEqual(app.stats().audio,{requested:1,errors:0});
    }finally{if(app)app.close();host.clean();}
  }
});
