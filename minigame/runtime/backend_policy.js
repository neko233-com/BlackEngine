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
  if (want === 'metal' && targetOs !== 'ios') {
    throw Error('Metal is only available on WeChat iOS');
  }
  let chain;
  if (want !== 'auto') {
    chain = [want];
    if (want === 'metal' && targetOs === 'ios') chain.push('webgpu');
  } else if (targetOs === 'ios') {
    chain = ['metal', 'webgpu', 'webgl2'];
  } else {
    chain = ['webgpu', 'webgl2'];
  }
  const reasons = [];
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

module.exports = { selectBackend, probeWeChatHost, WECHAT_BACKENDS, DOUYIN_BACKENDS };
