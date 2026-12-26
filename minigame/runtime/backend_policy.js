'use strict';

// Mini-game graphics backend policy aligned with Tuanjie Engine scenarios:
//   * WeChat iOS: native Metal first (high performance+ / Tuanjie bridge),
//     falling back to WebGPU when the direct Metal interface is unavailable.
//   * WeChat Android: WebGPU first.
//   * Douyin: WebGPU only.
// WebGL2 remains a compatibility fallback for WeChat auto mode; it is never a
// substitute for Metal or WebGPU when the caller explicitly requests them.
const WECHAT_BACKENDS = ['auto', 'metal', 'webgpu', 'webgl2'];
const DOUYIN_BACKENDS = ['webgpu'];

function normalizeOs(os) {
  if (typeof os !== 'string') return 'unknown';
  const value = os.trim().toLowerCase();
  if (value === 'ios' || value === 'iphone' || value === 'ipad' || value === 'darwin') return 'ios';
  if (value === 'android' || value === 'ohos' || value === 'harmonyos') return 'android';
  return 'unknown';
}

function normalizePlatform(platform) {
  if (platform === 'wechat' || platform === 'douyin') return platform;
  throw Error('Unknown mini-game platform: ' + platform);
}

function normalizeRequested(platform, requested) {
  const value = requested === undefined ? 'auto' : String(requested).trim().toLowerCase();
  const allowed = platform === 'wechat' ? WECHAT_BACKENDS : DOUYIN_BACKENDS;
  if (!allowed.includes(value)) throw Error('Unsupported ' + platform + ' backend: ' + value);
  return value;
}

function available(capabilities, backend) {
  if (!capabilities || typeof capabilities !== 'object') return false;
  if (backend === 'metal') return Boolean(capabilities.metalBridge && capabilities.metalDevice);
  if (backend === 'webgpu') return Boolean(capabilities.webgpu && capabilities.webgpuAdapter);
  if (backend === 'webgl2') return Boolean(capabilities.webgl2);
  return false;
}

// Pure deterministic selector. `capabilities` is supplied by the host:
//   { metalBridge, metalDevice, webgpu, webgpuAdapter, webgl2 }
// Returns { platform, os, requested, backend, chain, fallbackReason, directMetal }.
function selectBackend({ platform, os, requested, capabilities } = {}) {
  const p = normalizePlatform(platform);
  const targetOs = normalizeOs(os);
  const want = normalizeRequested(p, requested);
  if (p === 'douyin') {
    if (!available(capabilities, 'webgpu')) throw Error('Douyin requires WebGPU');
    return { platform: p, os: targetOs, requested: want, backend: 'webgpu',
      chain: ['webgpu'], fallbackReason: '', directMetal: false };
  }
  let chain, simulatorMetal = false;
  if (want === 'metal' && targetOs === 'android') {
    throw Error('Metal is only available on WeChat iOS');
  }
  if (want === 'metal' && targetOs !== 'ios') {
    // WeChat DevTools desktop simulator reports platform "devtools" (unknown
    // OS) and cannot provide the iPhone Metal bridge. Follow the Tuanjie
    // WebGPU -> WebGL2 chain explicitly instead of failing with a blank canvas.
    chain = ['webgpu', 'webgl2'];
    simulatorMetal = true;
  } else if (want !== 'auto') {
    chain = [want];
    if (want === 'metal' && targetOs === 'ios') chain.push('webgpu');
  } else if (targetOs === 'ios') {
    chain = ['metal', 'webgpu', 'webgl2'];
  } else {
    chain = ['webgpu', 'webgl2'];
  }
  const reasons = [];
  if (simulatorMetal) reasons.push('native Metal bridge requires WeChat iOS; using WebGPU/WebGL2 on ' + targetOs);
  for (const backend of chain) {
    if (available(capabilities, backend)) {
      return { platform: p, os: targetOs, requested: want, backend,
        chain, fallbackReason: reasons.join('; '), directMetal: backend === 'metal' };
    }
    if (backend === 'metal') reasons.push('native Metal bridge unavailable');
    else if (backend === 'webgpu') reasons.push('WebGPU adapter unavailable');
    else reasons.push('WebGL2 unavailable');
  }
  throw Error('No usable graphics backend: ' + reasons.join('; '));
}

function probeWeChatHost(wx = globalThis.wx || {}) {
  const globalGpu = (globalThis.navigator && globalThis.navigator.gpu) ||
    (globalThis.GameGlobal && globalThis.GameGlobal.navigator && globalThis.GameGlobal.navigator.gpu);
  const webgpu = Boolean(wx.gpu || wx.getGPU || wx.getWebGPU ||
    (wx.navigator && wx.navigator.gpu) || globalGpu);
  const metalBridge = Boolean(wx.getMetalContext || wx.createMetalContext || wx.getNativeMetalDevice);
  return {
    metalBridge,
    metalDevice: metalBridge,
    webgpu,
    webgpuAdapter: webgpu,
    webgl2: Boolean(wx.createCanvas || globalThis.document),
  };
}

// Tuanjie-compatible asynchronous capability probe. Metal is selected only
// when a real native bridge can be created and exposes the full ABI; WebGPU
// only when an actual adapter is available; WebGL2 is the final fallback.
async function probeWeChatHostAsync(wx = globalThis.wx || {}, canvas = null, want = 'auto') {
  const caps = probeWeChatHost(wx);
  caps.metalBridge = false; caps.metalDevice = false; caps.metalContext = null;
  if (want === 'auto' || want === 'metal') {
    try {
      const bridge = typeof wx.createMetalContext === 'function' ? wx.createMetalContext(canvas)
        : typeof wx.getMetalContext === 'function' ? wx.getMetalContext(canvas)
        : typeof wx.getNativeMetalDevice === 'function' ? wx.getNativeMetalDevice(canvas) : null;
      if (bridge && typeof bridge.createLibrary === 'function' &&
          typeof bridge.createRenderPipeline === 'function' &&
          typeof bridge.createTexture === 'function' && typeof bridge.createSampler === 'function') {
        caps.metalBridge = true; caps.metalDevice = true; caps.metalContext = bridge;
      } else if (bridge) caps.metalError = 'incomplete native Metal bridge';
    } catch (error) { caps.metalError = String(error && error.message || error); }
  }

  caps.webgpu = false; caps.webgpuAdapter = false; caps.gpu = null; caps.adapter = null;
  caps.gpuSource = '';
  let rawPlatform = typeof wx.getSystemInfoSync === 'function' ? (wx.getSystemInfoSync() || {}).platform : '';
  if (!rawPlatform && wx.platform) rawPlatform = wx.platform;
  const os = normalizeOs(rawPlatform);
  // WeChat DevTools desktop simulator rejects wx.getGPU() with a base-library
  // console error ("当前环境不支持 WebGPU"). Do not call it on that host.
  if (rawPlatform === 'devtools') {
    caps.webgpuError = 'WebGPU unavailable on WeChat DevTools simulator';
  } else if (want === 'auto' || want === 'webgpu' || (want === 'metal' && os !== 'ios' && os !== 'android')) {
    try {
      let gpu = null;
      if (typeof wx.getGPU === 'function') { gpu = await wx.getGPU(); caps.gpuSource = 'api.getGPU()'; }
      else if (typeof wx.getWebGPU === 'function') { gpu = await wx.getWebGPU(); caps.gpuSource = 'api.getWebGPU()'; }
      else { gpu = wx.gpu || (wx.navigator && wx.navigator.gpu) ||
          (globalThis.navigator && globalThis.navigator.gpu) ||
          (globalThis.GameGlobal && globalThis.GameGlobal.navigator && globalThis.GameGlobal.navigator.gpu) || null;
        if (gpu) caps.gpuSource = wx.gpu === gpu ? 'api.gpu'
          : globalThis.navigator && globalThis.navigator.gpu === gpu ? 'globalThis.navigator.gpu'
          : 'GameGlobal.navigator.gpu';
      }
      if (gpu && typeof gpu.requestAdapter === 'function') {
        caps.gpu = gpu; caps.webgpu = true;
        caps.adapter = await gpu.requestAdapter();
        caps.webgpuAdapter = Boolean(caps.adapter && typeof caps.adapter.requestDevice === 'function');
      }
    } catch (error) { caps.webgpuError = String(error && error.message || error); }
  }
  // Never call canvas.getContext('webgl2') during probing: it would lock the
  // canvas against a later WebGPU context on the same element.
  return caps;
}

module.exports = { selectBackend, probeWeChatHost, probeWeChatHostAsync, WECHAT_BACKENDS, DOUYIN_BACKENDS };
