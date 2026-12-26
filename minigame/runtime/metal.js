'use strict';
// Direct native Metal bridge adapter for WeChat iOS high-performance+ hosts.
// Activated only when backend_policy selects `metal` and the host exposes a
// native Metal device/context. No WebGPU or WebGL2 fallback inside this module.
const MSL = `#include <metal_stdlib>
using namespace metal;
struct VIn { float4 pos [[attribute(0)]]; float4 uv [[attribute(1)]]; float4 tint [[attribute(2)]]; };
struct VOut { float4 clip [[position]]; float2 uv; float4 tint; };
vertex VOut vs(VIn in [[stage_in]], constant float4x4& vp [[buffer(0)]]) {
  VOut out; out.clip = vp * in.pos; out.uv = in.uv.xy; out.tint = in.tint; return out;
}
fragment float4 fs(VOut in [[stage_in]], texture2d<float> atlas [[texture(0)]], sampler smp [[sampler(0)]]) {
  float4 tex = atlas.sample(smp, in.uv);
  return float4(in.tint.rgb * mix(1.0, tex.r, tex.a), in.tint.a);
}`;

function ortho(w, h) {
  return new Float32Array([
    2 / w, 0, 0, 0,
    0, -2 / h, 0, 0,
    0, 0, 1, 0,
    -1, 1, 0, 1,
  ]);
}

async function createMetalRenderer(api, canvas, image, width, height, stop, volume, hdMeta, bridgeOverride = null) {
  const bridge = bridgeOverride || (typeof api.createMetalContext === 'function' ? api.createMetalContext(canvas)
    : typeof api.getMetalContext === 'function' ? api.getMetalContext(canvas)
    : typeof api.getNativeMetalDevice === 'function' ? api.getNativeMetalDevice(canvas) : null);
  if (!bridge || typeof bridge.createLibrary !== 'function') {
    throw Error('native Metal bridge unavailable');
  }
  if (volume && volume.enabled) {
    throw Error('native Metal bridge does not support post processing');
  }
  if (typeof bridge.createTexture !== 'function' || typeof bridge.createSampler !== 'function') {
    throw Error('native Metal bridge lacks atlas texture upload');
  }
  const pixels = image && image.pixels ? image.pixels : image;
  if (!(pixels instanceof Uint8Array) || pixels.byteLength !== 512 * 512 * 4) {
    throw Error('Invalid RGBA atlas for native Metal bridge');
  }
  const library = bridge.createLibrary(MSL);
  const pipeline = bridge.createRenderPipeline(library, 'vs', 'fs');
  const uniforms = bridge.createBuffer(64);
  const atlas = bridge.createTexture({width: 512, height: 512, pixels});
  if (!atlas) { throw Error('native Metal atlas texture allocation failed'); }
  const sampler = bridge.createSampler({minFilter: 'linear', magFilter: 'linear'});
  if (!sampler) { throw Error('native Metal sampler allocation failed'); }
  let count = 0, draws = 0, uploads = 1;
  return {
    backend: 'metal',
    resize(info) {
      const w = Math.max(1, Math.round(info.bw || width));
      const h = Math.max(1, Math.round(info.bh || height));
      uniforms.write(ortho(w, h));
      return {x: info.x || 0, y: info.y || 0, width: w, height: h, bw: w, bh: h};
    },
    draw(heap, offset, sprites) {
      count = sprites;
      draws++;
      if (typeof bridge.beginRenderPass !== 'function') return;
      const enc = bridge.beginRenderPass(canvas, [0.082, 0.129, 0.220, 1]);
      if (!enc) return;
      enc.setPipeline(pipeline);
      enc.setVertexBuffer(0, uniforms);
      if (typeof enc.setFragmentTexture === 'function') enc.setFragmentTexture(atlas, 0);
      if (typeof enc.setFragmentSamplerState === 'function') enc.setFragmentSamplerState(sampler, 0);
      if (heap && typeof enc.setSpriteBuffer === 'function') {
        enc.setSpriteBuffer(1, heap, offset, sprites * 32);
      }
      enc.drawPrimitives(6, sprites);
      enc.endEncoding();
      if (typeof bridge.commit === 'function') bridge.commit(enc);
    },
    stats() {
      return {source: 'native.metal', draws, sprites: count, uploads, backend: 'metal'};
    },
    close() {
      if (typeof bridge.destroy === 'function') bridge.destroy();
    },
  };
}

module.exports = {createMetalRenderer, MSL};
