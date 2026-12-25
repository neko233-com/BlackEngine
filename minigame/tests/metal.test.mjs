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
    setSpriteBuffer(i,heap,off,len){calls.push(['sprites',i,off,len]);},
    drawPrimitives(prim,count){calls.push(['draw',prim,count]);},
    endEncoding(){calls.push(['end']);},
  };
  const bridge = {
    createLibrary(src){assert.equal(src,MSL);calls.push(['library']);return 'lib';},
    createRenderPipeline(lib,vs,fs){calls.push(['pipeline-create',lib,vs,fs]);return 'pipe';},
    createBuffer(size){calls.push(['buffer',size]);return {length:size,write(){calls.push(['write']);}};},
    beginRenderPass(){calls.push(['pass']);return enc;},
    commit(){calls.push(['commit']);},
    destroy(){calls.push(['destroy']);},
  };
  const renderer = await createMetalRenderer({createMetalContext:()=>bridge}, {}, [], 1920, 1080);
  renderer.resize({bw:960,bh:540,x:0,y:0});
  renderer.draw(new Float32Array(8192), 4, 117);
  assert.equal(renderer.stats().source, 'native.metal');
  assert.equal(renderer.stats().draws, 1);
  assert.ok(calls.some(c=>c[0]==='draw' && c[1]===6 && c[2]===117));
  assert.ok(calls.some(c=>c[0]==='pipeline' && c[1]==='pipe'));
  renderer.close();
  assert.ok(calls.some(c=>c[0]==='destroy'));
});
