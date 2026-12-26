import test from 'node:test';
import assert from 'node:assert/strict';
import {selectBackend, probeWeChatHost} from '../runtime/backend_policy.js';
import {createMetalRenderer, MSL} from '../runtime/metal.js';

test('WeChat iOS auto selects direct Metal then falls back to WebGPU and WebGL2', () => {
  const metal = selectBackend({platform:'wechat', os:'ios', requested:'auto',
    capabilities:{metalBridge:true, metalDevice:true, webgpu:true, webgpuAdapter:true, webgl2:true}});
  assert.equal(metal.backend, 'metal');
  assert.equal(metal.directMetal, true);
  const fallback = selectBackend({platform:'wechat', os:'ios', requested:'auto',
    capabilities:{metalBridge:false, metalDevice:false, webgpu:true, webgpuAdapter:true, webgl2:true}});
  assert.equal(fallback.backend, 'webgpu');
  assert.match(fallback.fallbackReason, /native Metal bridge unavailable/);
});

test('direct Metal bridge renderer issues MSL pipeline and quad draw', async () => {
  const calls = [];
  const enc = {
    setPipeline(p){calls.push(['pipeline',p]);},
    setVertexBuffer(i,b){calls.push(['ubo',i,b.length]);},
    setFragmentTexture(t,i){calls.push(['texture',t,i]);},
    setFragmentSamplerState(s,i){calls.push(['sampler',s,i]);},
    setSpriteBuffer(i,heap,off,len){calls.push(['sprites',i,off,len]);},
    drawPrimitives(prim,count){calls.push(['draw',prim,count]);},
    endEncoding(){calls.push(['end']);},
  };
  const bridge = {
    createLibrary(src){assert.equal(src,MSL);calls.push(['library']);return 'lib';},
    createRenderPipeline(lib,vs,fs){calls.push(['pipeline-create',lib,vs,fs]);return 'pipe';},
    createBuffer(size){calls.push(['buffer',size]);return {length:size,write(){calls.push(['write']);}};},
    createTexture(desc){assert.equal(desc.pixels.byteLength,512*512*4);calls.push(['atlas']);return 'tex';},
    createSampler(){calls.push(['sampler-create']);return 'smp';},
    beginRenderPass(){calls.push(['pass']);return enc;},
    commit(){calls.push(['commit']);},
    destroy(){calls.push(['destroy']);},
  };
  const atlas = {pixels: new Uint8Array(512*512*4)};
  const renderer = await createMetalRenderer({createMetalContext:()=>bridge}, {}, atlas, 1920, 1080);
  renderer.resize({bw:960,bh:540,x:0,y:0});
  renderer.draw(new Float32Array(8192), 4, 117);
  assert.equal(renderer.stats().source, 'native.metal');
  assert.equal(renderer.stats().draws, 1);
  assert.equal(renderer.stats().uploads, 1);
  assert.ok(calls.some(c=>c[0]==='draw' && c[1]===6 && c[2]===117));
  assert.ok(calls.some(c=>c[0]==='pipeline' && c[1]==='pipe'));
  assert.ok(calls.some(c=>c[0]==='texture' && c[1]==='tex' && c[2]===0));
  assert.ok(calls.some(c=>c[0]==='sampler' && c[1]==='smp' && c[2]===0));
  renderer.close();
  assert.ok(calls.some(c=>c[0]==='destroy'));
});

test('direct Metal bridge rejects missing texture API, bad atlas and post volume explicitly', async () => {
  const atlas = {pixels: new Uint8Array(512*512*4)};
  const bare = {createLibrary(){return 'lib';}, createRenderPipeline(){return 'pipe';}, createBuffer(){return {write(){}};}};
  await assert.rejects(createMetalRenderer({createMetalContext:()=>bare}, {}, atlas, 1920, 1080), /lacks atlas texture upload/);
  const full = Object.assign({}, bare, {createTexture(){return 'tex';}, createSampler(){return 'smp';}});
  await assert.rejects(createMetalRenderer({createMetalContext:()=>full}, {}, {pixels:new Uint8Array(16)}, 1920, 1080), /Invalid RGBA atlas/);
  await assert.rejects(createMetalRenderer({createMetalContext:()=>full}, {}, atlas, 1920, 1080,
    ()=>{}, {enabled:true}), /does not support post processing/);
});
