// The browser is a hardware probe, not the shipping mini-game host. Only the
// wx/tt platform services and display clock are replaced; the entry point,
// gameplay, session, GPU commands and atlas are the ones in the export.
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';

async function replay({wx,binary,capture,post,gl}) {
  if (!gl && !navigator.gpu) throw Error('Edge WebGPU unavailable');
  const events=new Map(),cache=new Map(),frames=[],audio=[];
  let display={windowWidth:801,windowHeight:600,pixelRatio:1};
  let queued,handle=0,canvas;
  function requestFrame(fn) {
    if (queued) throw Error('Duplicate animation request');
    queued=fn;
    return ++handle;
  }
  function cancelFrame(id) {
    if (id!==handle) throw Error('Wrong animation handle');
    queued=null;
  }
  const api={
    ...(gl ? {gpu:{requestAdapter:async()=>null}} : binary ? {getGPU:()=>navigator.gpu} : {gpu:navigator.gpu}),
    createCanvas(){
      if (canvas) throw Error('Second platform canvas');
      canvas=document.createElement('canvas');
      document.body.append(canvas);
      return canvas;
    },
    createImage(){return new Image();},
    createInnerAudioContext(){
      return {play(){audio.push(this.src);},stop(){},destroy(){}};
    }
  };
  if (binary) api.getFileSystemManager=()=>({
    readFile({filePath,success,fail}){
      fetch(filePath).then(response=>{
        if (!response.ok) throw Error('Missing '+filePath);
        return response.arrayBuffer();
      }).then(data=>success({data}),fail);
    }
  });
  api[wx?'getWindowInfo':'getSystemInfoSync']=()=>display;
  for (const type of ['Show','Hide','TouchStart','TouchMove','TouchCancel','TouchEnd','WindowResize']) {
    api['on'+type]=fn=>events.set(type,fn);
    api['off'+type]=fn=>{if (events.get(type)===fn) events.delete(type);};
  }
  const gameGlobal={};
  window.addEventListener('unhandledrejection',event=>console.error(event.reason?.stack || event.reason));
  function load(name) {
    if (!cache.has(name)) {
      const mod={exports:{}};
      cache.set(name,mod);
      globalThis.factories[name](mod,mod.exports,load,gameGlobal,wx?api:undefined,wx?undefined:api,requestFrame,cancelFrame);
    }
    return cache.get(name).exports;
  }
  load('./game.js');
  const deadline=performance.now()+15000;
  while (!gameGlobal.BlackEngine) {
    if (gameGlobal.BlackEngineError) throw Error(gameGlobal.BlackEngineError);
    if (performance.now()>deadline) throw Error('Game startup timed out');
    await new Promise(resolve=>setTimeout(resolve,10));
  }
  const app=gameGlobal.BlackEngine;
  try {
    const surface=canvas.getContext(gl?'webgl2':'webgpu');
    const errors=[];
    let device,adapter,format='rgba8unorm';
    if (gl) {
      if (!app.stats().fallbackReason.includes('adapter unavailable')) throw Error('WebGPU fallback not exercised');
      adapter={renderer:surface.getParameter(surface.RENDERER)};
    } else {
      ({device,format}=surface.getConfiguration());
      const {vendor,architecture,description,isFallbackAdapter}=device.adapterInfo;
      adapter={vendor,architecture,description,isFallbackAdapter};
      if (isFallbackAdapter!==false || !vendor || /software|llvmpipe|swiftshader|warp/i.test([vendor,architecture,description].join(' ')))
        throw Error('Hardware WebGPU required: '+JSON.stringify(adapter));
      if (!['bgra8unorm','rgba8unorm'].includes(format)) throw Error('Unsupported readback format '+format);
      device.addEventListener('uncapturederror',e=>errors.push(e.error.message));
    }
    function touch(phase,u,v) {
      const view=app.stats().viewport;
      const x=view.x+view.width*u,y=view.y+view.height*v;
      const point=wx?{identifier:1,clientX:x,clientY:y}:{identifier:1,pageX:x,pageY:y};
      events.get('Touch'+phase)({changedTouches:[point]});
    }
    async function step(stage,ms) {
      const frame=queued;
      queued=null;
      frame(ms);
      const {backend,gpu,sprites,pose,buttons,viewport}=app.stats();
      if (backend!==(gl?'webgl2':'webgpu') || gpu.lost || gpu.source!==(gl?'canvas.getContext':binary?'api.getGPU()':'api.gpu'))
        throw Error('Unexpected packaged graphics backend');
      if (gpu.draws!==frames.length+1 || gpu.uploads!==[1,2,2,3,4][frames.length])
        throw Error('Expected one draw per frame and no sprite re-upload on resume');
      if (gpu.postDraws!==(post ? gpu.draws : 0)) throw Error('Unexpected post pass count');
      // Append the copy before yielding: the canvas texture expires at present.
      const texture=gl?canvas:surface.getCurrentTexture();
      const {width,height}=texture;
      if (width!==viewport.bw || height!==viewport.bh) throw Error('Viewport size mismatch');
      const stride=width*4,bytesPerRow=Math.ceil(stride/256)*256;
      const rgba=new Uint8Array(stride*height);
      let png;
      if (gl) {
        const src=new Uint8Array(rgba.length);
        surface.readPixels(0,0,width,height,surface.RGBA,surface.UNSIGNED_BYTE,src);
        if (surface.getError()!==surface.NO_ERROR) throw Error('WebGL2 readback failed');
        for (let y=0;y<height;y++) rgba.set(src.subarray(y*stride,(y+1)*stride),(height-y-1)*stride);
        if (capture && stage==='initial') png=canvas.toDataURL('image/png').split(',')[1];
      } else {
        const buffer=device.createBuffer({size:bytesPerRow*height,usage:GPUBufferUsage.COPY_DST|GPUBufferUsage.MAP_READ});
        try {
          const encoder=device.createCommandEncoder();
          encoder.copyTextureToBuffer({texture},{buffer,bytesPerRow},[width,height]);
          device.queue.submit([encoder.finish()]);
          await buffer.mapAsync(GPUMapMode.READ);
          const src=new Uint8Array(buffer.getMappedRange());
          for (let y=0;y<height;y++) rgba.set(src.subarray(y*bytesPerRow,y*bytesPerRow+stride),y*stride);
        } finally {buffer.destroy();}
      }
      const colors=new Set(),bars=new Set();
      const {left,top,vw,vh}=viewport;
      for (let y=0,i=0;y<height;y++) for (let x=0;x<width;x++,i+=4) {
        if (format==='bgra8unorm') {
          const b=rgba[i];rgba[i]=rgba[i+2];rgba[i+2]=b;
        }
        const inside=x>=left && x<left+vw && y>=top && y<top+vh;
        (inside?colors:bars).add((rgba[i]<<16)|(rgba[i+1]<<8)|rgba[i+2]);
      }
      if (bars.size && (bars.size!==1 || !bars.has(0))) throw Error('Expected black bars outside the fitted viewport');
      const digest=await crypto.subtle.digest('SHA-256',rgba);
      const hash=Array.from(new Uint8Array(digest),b=>b.toString(16).padStart(2,'0')).join('');
      const result={stage,width,height,ticks:pose[0],x:pose[4],sprites,buttons,colors:colors.size,hash};
      if (png) result.png=png;
      if (capture && !gl) {
        result.viewport={left,top,vw,vh};
        result.rgba=rgba.toBase64();
      }
      frames.push(result);
    }
    await step('initial',0);
    touch('Start',.3,.4);touch('Move',.6,.4);
    await step('drag',1000);
    events.get('Hide')();
    if (queued) throw Error('Animation running while hidden');
    events.get('Show')();
    await step('resume',30000);
    touch('Start',.95,.05);touch('End',.95,.05);
    await step('reset',30017);
    display={windowWidth:481,windowHeight:850,pixelRatio:1};
    events.get('WindowResize')();
    await step('resize',30034);
    if (errors.length) throw Error(errors.join('; '));
    return {adapter,format,frames,audio};
  } finally {
    app.close();
    if (queued || events.size) throw Error('Session leaked callbacks');
  }
}

async function probe(browser,load,expected,binary,capture,gl=false) {
  const page=await browser.newPage();
  const errors=[],assets=[];
  try {
    page.on('pageerror',error=>errors.push(error.stack || error.message));
    page.on('console',msg=>{if (msg.type()==='error') errors.push(msg.text());});
    // A secure loopback origin is required for WebGPU. No actual server,
    // external request, local file access or packaged HTML is needed.
    const origin='http://127.0.0.1/';
    const asset=binary?'assets/sprites.bin':'assets/sprites.png';
    await page.route('**/*',route=>{
      const url=route.request().url();
      if (url===origin) return route.fulfill({contentType:'text/html',body:'<!doctype html><link rel="icon" href="data:,"><body></body>'});
      if (url!==origin+asset) return route.abort();
      assets.push(asset);
      return route.fulfill({contentType:binary?'application/octet-stream':'image/png',body:load(asset)});
    });
    await page.goto(origin);
    await page.evaluate(()=>{globalThis.factories=Object.create(null);});
    const modules=['game.js','gameplay.js','runtime.js','webgpu.js','post.js'];
    if (load('game.js').includes("require('./webgl2.js')")) modules.push('webgl2.js');
    for (const file of modules) {
      // Emscripten's shell build treats a global print() as its console.
      // Do not leak window.print (browser print dialog) into the host mock.
      const args='module,exports,require,GameGlobal,wx,tt,requestAnimationFrame,cancelAnimationFrame,print';
      await page.addScriptTag({content:"factories['./"+file+"']=function("+args+") {\n"+load(file).toString('utf8')+"\n};\n//# sourceURL="+file});
    }
    const result=await page.evaluate(replay,{wx:expected.target==='wechat',binary,capture,post:expected.postDraws>0,gl});
    assert.deepEqual(errors,[]);
    assert.deepEqual(assets,[asset]);
    assert.deepEqual(result.audio,['assets/2.wav']);
    const {frames}=result;
    assert.deepEqual(frames.slice(0,4).map(f=>f.x),expected.x);
    assert.deepEqual(frames.slice(0,2).map(f=>f.sprites),expected.sprites);
    assert.deepEqual(frames.slice(0,4).map(f=>f.ticks),[0,expected.ticks,expected.ticks,0]);
    assert.deepEqual(frames.map(f=>f.buttons),[0,2,0,128,0]);
    assert(frames.every(f=>f.colors>16),'No sprite image on GPU');
    assert.notEqual(frames[0].hash,frames[1].hash,'Drag did not change pixels');
    assert.equal(frames[1].hash,frames[2].hash,'Resume changed pixels');
    assert.equal(frames[0].hash,frames[3].hash,'Restart did not restore initial pixels');
    assert.deepEqual([frames[4].width,frames[4].height],[481,850]);
    return result;
  } catch (error) {
    if (errors.length) throw Error(errors.join('; '),{cause:error});
    throw error;
  } finally {await page.close();}
}

export async function verifyWebGPU(load,expected,{capture=false}={}) {
  const {chromium}=createRequire(import.meta.url)('playwright-core');
  const browser=await chromium.launch({channel:'msedge',headless:true});
  try {
    const png=await probe(browser,load,expected,false,capture);
    const raw=await probe(browser,load,expected,true,capture);
    assert.deepEqual(raw.adapter,png.adapter);
    assert.equal(raw.format,png.format);
    assert.deepEqual(raw.frames,png.frames,'Raw and PNG atlas readbacks diverged');
    return {browser:'Edge '+browser.version(),adapter:png.adapter,format:png.format,frames:png.frames,binary:raw.frames};
  } finally {await browser.close();}
}

export async function verifyWebGL2(load,expected,output) {
  assert.equal(expected.target,'wechat');
  const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_CORE||'playwright-core');
  const browser=await chromium.launch({headless:true,args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  try {
    const png=await probe(browser,load,expected,false,!!output,true);
    const raw=await probe(browser,load,expected,true,false,true);
    const image=png.frames[0].png;
    delete png.frames[0].png;
    assert.deepEqual(raw.frames,png.frames,'Raw and PNG WebGL2 readbacks diverged');
    if (output) {
      const {writeFile}=await import('node:fs/promises');
      await writeFile(output,Buffer.from(image,'base64'),{flag:'wx'});
    }
    return {browser:'Chromium '+browser.version(),adapter:png.adapter,frames:png.frames,binary:raw.frames};
  } finally {await browser.close();}
}
