// Platform packaging profiles for BlackEngine mini-game exports.
// Shared by tools/mini-game.ps1 (via CLI) and minigame/package.mjs.
import {existsSync, lstatSync, readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';

export const PLATFORMS = Object.freeze(['wechat', 'douyin']);
export const MAX_SETTINGS_BYTES = 8192;
export const PLATFORM_LIMITS = Object.freeze({
  wechat: Object.freeze({mainMB: 4, totalMB: 30, packageMB: 30, independentMB: 4, defaultPackageMB: 4, defaultMaxPackages: 16, maxPackagesCap: 64}),
  douyin: Object.freeze({mainMB: 4, totalMB: 20, packageMB: 20, independentMB: 4, defaultPackageMB: 4, defaultMaxPackages: 16, maxPackagesCap: 64})
});
export const KEY_BITS = Object.freeze({
  J: 16, K: 32, L: 64, G: 128, U: 256,
  left: 1, right: 2, up: 4, down: 8
});
const SETTING_FLAGS = [
  'es6', 'enhance', 'postcss', 'minified', 'urlCheck', 'uglifyFileName',
  'compileHotReLoad', 'uploadWithSourceMap', 'ignoreUploadUnusedFiles',
  'checkInvalidKey', 'lazyloadPlaceholderEnable'
];
const TIMEOUT_KEYS = ['request', 'connectSocket', 'uploadFile', 'downloadFile'];
const TOUCH_KEYS = ['tap', 'drag', 'menu', 'choice', 'zones'];
const UI_KEYS = ['input', 'touch'];
const REMOTE_ASSETS = ['atlas', 'audio', 'hd'];
const ORIENTATIONS = Object.freeze({
  wechat: ['landscape', 'portrait', 'landscapeLeft', 'landscapeRight'],
  douyin: ['landscape', 'portrait']
});

const own = (value, key) => Object.prototype.hasOwnProperty.call(value, key);
const plain = value => value !== null && typeof value === 'object' && !Array.isArray(value);

// Strict parser: rejects duplicate keys and trailing content instead of silently
// accepting the last duplicate like JSON.parse does.
function parseStrictJson(text) {
  let i = 0;
  const n = text.length;
  const fail = message => { throw Error(message); };
  const ws = () => { while (i < n && ' \t\r\n'.includes(text[i])) i++; };
  function str() {
    const start = i++;
    while (i < n) {
      const c = text[i];
      if (c === '"') {
        i++;
        try { return JSON.parse(text.slice(start, i)); }
        catch { fail('Invalid JSON string'); }
      }
      if (c === '\\') {
        if (i + 1 >= n) fail('Unterminated JSON string');
        i += 2;
      } else {
        if (c < ' ') fail('Invalid JSON string');
        i++;
      }
    }
    fail('Unterminated JSON string');
  }
  function num() {
    const m = /^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?/.exec(text.slice(i));
    if (!m) fail('Invalid JSON number');
    i += m[0].length;
    const value = Number(m[0]);
    if (!Number.isFinite(value)) fail('Invalid JSON number');
    return value;
  }
  function arr() {
    i++;
    const out = [];
    ws();
    if (text[i] === ']') { i++; return out; }
    for (;;) {
      out.push(value());
      ws();
      if (text[i] === ',') { i++; continue; }
      if (text[i] === ']') { i++; return out; }
      fail('Invalid JSON array');
    }
  }
  function obj() {
    i++;
    const out = {};
    ws();
    if (text[i] === '}') { i++; return out; }
    for (;;) {
      ws();
      if (text[i] !== '"') fail('Invalid JSON object key');
      const key = str();
      ws();
      if (text[i] !== ':') fail('Invalid JSON object');
      i++;
      const val = value();
      if (own(out, key)) fail('Duplicate mini-game setting: ' + key);
      out[key] = val;
      ws();
      if (text[i] === ',') { i++; continue; }
      if (text[i] === '}') { i++; return out; }
      fail('Invalid JSON object');
    }
  }
  function value() {
    ws();
    if (i >= n) fail('Unexpected end of JSON');
    const c = text[i];
    if (c === '{') return obj();
    if (c === '[') return arr();
    if (c === '"') return str();
    if (c === '-' || (c >= '0' && c <= '9')) return num();
    for (const [word, val] of [['true', true], ['false', false], ['null', null]]) {
      if (text.startsWith(word, i)) { i += word.length; return val; }
    }
    fail('Invalid JSON token');
  }
  const out = value();
  ws();
  if (i !== n) fail('Trailing JSON content');
  return out;
}

function checkAppId(platform, value) {
  const pattern = platform === 'wechat' ? /^wx[0-9a-f]{16}$/ : /^tt[A-Za-z0-9]{16,32}$/;
  if (typeof value !== 'string' || !pattern.test(value)) throw Error('Invalid ' + platform + ' AppId');
  return value;
}
function checkBackend(platform, value) {
  if (typeof value !== 'string') throw Error('Invalid graphics backend');
  if (platform === 'douyin') {
    if (value !== 'webgpu') throw Error('Douyin requires WebGPU');
    return value;
  }
  if (!['auto', 'metal', 'webgpu', 'webgl2'].includes(value)) throw Error('Invalid wechat graphics backend');
  return value;
}
function checkTitle(value) {
  if (typeof value !== 'string' || !value.trim() || value.length > 80 || /\p{Cc}/u.test(value))
    throw Error('Invalid title');
  return value;
}
function checkSize(value) {
  if (!Number.isInteger(value) || value < 240 || value > 8192) throw Error('Invalid design size');
  return value;
}
function checkOrientation(platform, value) {
  if (typeof value !== 'string' || !ORIENTATIONS[platform].includes(value))
    throw Error('Invalid ' + platform + ' orientation');
  return value;
}

export function normalizeUi(ui) {
  if (ui === undefined || ui === null) return null;
  if (!plain(ui) || !Object.keys(ui).length) throw Error('Invalid ui settings');
  for (const key of Object.keys(ui)) if (!UI_KEYS.includes(key)) throw Error('Unknown ui setting: ' + key);
  const out = {};
  for (const key of UI_KEYS) {
    if (!own(ui, key)) continue;
    if (key === 'input') {
      if (ui.input !== 'touch') throw Error('Unsupported ui.input');
      out.input = 'touch';
    } else {
      out.touch = normalizeTouch(ui.touch);
    }
  }
  return out;
}
function normalizeTouch(touch) {
  if (!plain(touch) || !Object.keys(touch).length) throw Error('Invalid ui.touch settings');
  for (const key of Object.keys(touch)) if (!TOUCH_KEYS.includes(key)) throw Error('Unknown ui.touch setting: ' + key);
  const out = {};
  for (const key of TOUCH_KEYS) {
    if (!own(touch, key)) continue;
    const value = touch[key];
    if (key === 'choice') {
      if (value !== 'thirds' && value !== 'off') throw Error('Invalid ui.touch.choice');
      out.choice = value;
    } else if (key === 'zones') {
      if (!Array.isArray(value) || value.length < 1 || value.length > 8) throw Error('Invalid ui.touch.zones');
      out.zones = value.map((zone, index) => normalizeZone(zone, index));
    } else {
      if (typeof value !== 'boolean') throw Error('Invalid ui.touch.' + key);
      out[key] = value;
    }
  }
  return out;
}
function normalizeZone(zone, index) {
  const label = 'touch zone ' + index;
  if (!plain(zone)) throw Error('Invalid ' + label);
  const allowed = ['key', 'x', 'y', 'w', 'h', 'label'];
  for (const key of Object.keys(zone)) if (!allowed.includes(key)) throw Error('Unknown ' + label + ' setting: ' + key);
  for (const key of ['key', 'x', 'y', 'w', 'h']) if (!own(zone, key)) throw Error('Invalid ' + label);
  if (typeof zone.key !== 'string' || !Object.prototype.hasOwnProperty.call(KEY_BITS, zone.key))
    throw Error('Invalid ' + label + ' key');
  for (const key of ['x', 'y', 'w', 'h']) {
    if (typeof zone[key] !== 'number' || !Number.isFinite(zone[key]) || zone[key] < 0 || zone[key] > 1)
      throw Error('Invalid ' + label + ' rect');
  }
  if (zone.w <= 0 || zone.h <= 0 || zone.x + zone.w > 1 + 1e-9 || zone.y + zone.h > 1 + 1e-9)
    throw Error('Invalid ' + label + ' rect');
  const out = {key: zone.key, x: zone.x, y: zone.y, w: zone.w, h: zone.h};
  if (own(zone, 'label')) {
    if (typeof zone.label !== 'string' || !zone.label.trim() || zone.label.length > 24 || /\p{Cc}/u.test(zone.label))
      throw Error('Invalid ' + label + ' label');
    out.label = zone.label;
  }
  return out;
}
function normalizeNetworkTimeout(value) {
  if (!plain(value) || !Object.keys(value).length) throw Error('Invalid networkTimeout');
  for (const key of Object.keys(value)) {
    if (!TIMEOUT_KEYS.includes(key)) throw Error('Unknown networkTimeout setting: ' + key);
  }
  const out = {};
  for (const key of TIMEOUT_KEYS) {
    if (!own(value, key)) continue;
    if (!Number.isInteger(value[key]) || value[key] < 1 || value[key] > 600000)
      throw Error('Invalid networkTimeout.' + key);
    out[key] = value[key];
  }
  return out;
}
function normalizeProjectConfig(value) {
  if (!plain(value) || !Object.keys(value).length) throw Error('Invalid projectConfig');
  for (const key of Object.keys(value)) {
    if (key !== 'libVersion' && key !== 'setting') throw Error('Unknown projectConfig setting: ' + key);
  }
  const out = {};
  if (own(value, 'libVersion')) {
    if (typeof value.libVersion !== 'string' || !/^[0-9A-Za-z._-]{1,32}$/.test(value.libVersion))
      throw Error('Invalid projectConfig.libVersion');
    out.libVersion = value.libVersion;
  }
  const source = own(value, 'setting') ? value.setting : {};
  if (!plain(source)) throw Error('Invalid projectConfig.setting');
  for (const key of Object.keys(source)) {
    if (!SETTING_FLAGS.includes(key)) throw Error('Unknown projectConfig.setting: ' + key);
    if (typeof source[key] !== 'boolean') throw Error('Invalid projectConfig.setting.' + key);
  }
  const setting = {es6: own(source, 'es6') ? source.es6 : true, enhance: own(source, 'enhance') ? source.enhance : true};
  for (const key of SETTING_FLAGS) if (key !== 'es6' && own(source, key)) setting[key] = source[key];
  out.setting = setting;
  return out;
}

export function normalizeRemote(value) {
  if (value === undefined || value === null) return null;
  if (!plain(value) || !Object.keys(value).length) throw Error('Invalid remote setting');
  for (const key of Object.keys(value)) {
    if (!['baseUrl', 'cache', 'assets', 'manifest', 'bundle'].includes(key)) throw Error('Unknown remote setting: ' + key);
  }
  if (!own(value, 'baseUrl') || typeof value.baseUrl !== 'string' || value.baseUrl.length < 9 || value.baseUrl.length > 512)
    throw Error('Invalid remote.baseUrl');
  let url;
  try { url = new URL(value.baseUrl); } catch { throw Error('Invalid remote.baseUrl'); }
  const localHttp = url.protocol === 'http:' &&
    (url.hostname === '127.0.0.1' || url.hostname === 'localhost' || url.hostname === '[::1]' || url.hostname === '::1');
  if ((url.protocol !== 'https:' && !localHttp) || !url.hostname || url.username || url.password || url.search || url.hash)
    throw Error('remote.baseUrl must be an https URL (or loopback http for local dev) without query or fragment');
  const baseUrl = value.baseUrl.replace(/\/+$/, '');
  if (!/^https?:\/\/[^/]+(?:\/[A-Za-z0-9._~-]+)*$/.test(baseUrl)) throw Error('Invalid remote.baseUrl path');
  const out = {baseUrl, cache: true, assets: [...REMOTE_ASSETS], manifest: true};
  if (own(value, 'cache')) {
    if (typeof value.cache !== 'boolean') throw Error('Invalid remote.cache');
    out.cache = value.cache;
  }
  if (own(value, 'manifest')) {
    if (typeof value.manifest !== 'boolean') throw Error('Invalid remote.manifest');
    out.manifest = value.manifest;
  }
  if (own(value, 'bundle')) {
    if (typeof value.bundle !== 'boolean') throw Error('Invalid remote.bundle');
    out.bundle = value.bundle;
  }
  if (own(value, 'assets')) {
    if (!Array.isArray(value.assets) || value.assets.length < 1 || value.assets.length > REMOTE_ASSETS.length)
      throw Error('Invalid remote.assets');
    const seen = new Set();
    for (const asset of value.assets) {
      if (!REMOTE_ASSETS.includes(asset) || seen.has(asset)) throw Error('Invalid remote.assets');
      seen.add(asset);
    }
    out.assets = REMOTE_ASSETS.filter(asset => seen.has(asset));
  }
  return out;
}

// Local dev server switch. true/false or {enabled, port}; null when absent.
export function normalizeDevServer(value) {
  if (value === undefined || value === null) return null;
  let raw;
  if (typeof value === 'boolean') raw = {enabled: value};
  else if (plain(value) && Object.keys(value).length) raw = value;
  else throw Error('Invalid devServer setting');
  for (const key of Object.keys(raw)) {
    if (!['enabled', 'port'].includes(key)) throw Error('Unknown devServer setting: ' + key);
  }
  const out = {enabled: true, port: 6570};
  if (own(raw, 'enabled')) {
    if (typeof raw.enabled !== 'boolean') throw Error('Invalid devServer.enabled');
    out.enabled = raw.enabled;
  }
  if (own(raw, 'port')) {
    if (!Number.isInteger(raw.port) || raw.port < 1024 || raw.port > 65535) throw Error('Invalid devServer.port');
    out.port = raw.port;
  }
  return out;
}

export function normalizeSubpackages(value, platform) {
  if (!PLATFORMS.includes(platform)) throw Error('Unknown mini-game platform');
  const hard = PLATFORM_LIMITS[platform];
  if (value === undefined || value === null) return {mode: 'auto', loading: 'lazy', prefetch: true, independent: false};
  let raw;
  if (typeof value === 'string') raw = {mode: value};
  else if (plain(value)) raw = value;
  else throw Error('Invalid subpackages setting');
  if (!Object.keys(raw).length) throw Error('Invalid subpackages setting');
  const allowed = ['mode', 'loading', 'prefetch', 'independent', 'mainLimitMB', 'totalLimitMB', 'packageLimitMB', 'maxPackages'];
  for (const key of Object.keys(raw)) {
    if (!allowed.includes(key)) throw Error('Unknown subpackages setting: ' + key);
  }
  const out = {mode: 'auto', loading: 'lazy', prefetch: true, independent: false};
  if (own(raw, 'mode')) {
    if (raw.mode !== 'auto' && raw.mode !== 'off') throw Error('Invalid subpackages.mode');
    out.mode = raw.mode;
  }
  if (own(raw, 'loading')) {
    if (raw.loading !== 'lazy' && raw.loading !== 'eager') throw Error('Invalid subpackages.loading');
    out.loading = raw.loading;
  }
  if (own(raw, 'prefetch')) {
    if (typeof raw.prefetch !== 'boolean') throw Error('Invalid subpackages.prefetch');
    out.prefetch = raw.prefetch;
  }
  if (own(raw, 'independent')) {
    if (typeof raw.independent !== 'boolean') throw Error('Invalid subpackages.independent');
    out.independent = raw.independent;
  }
  for (const [key, hardMax] of [['mainLimitMB', hard.mainMB], ['totalLimitMB', hard.totalMB], ['packageLimitMB', hard.packageMB]]) {
    if (!own(raw, key)) continue;
    const n = raw[key];
    if (typeof n !== 'number' || !Number.isFinite(n) || n <= 0) throw Error('Invalid subpackages.' + key);
    if (n > hardMax + 1e-9) throw Error('subpackages.' + key + ' exceeds ' + platform + ' limit ' + hardMax + ' MB');
    out[key] = n;
  }
  if (own(raw, 'maxPackages')) {
    const n = raw.maxPackages;
    if (!Number.isInteger(n) || n < 2 || n > hard.maxPackagesCap) throw Error('Invalid subpackages.maxPackages');
    out.maxPackages = n;
  }
  const totalMB = out.totalLimitMB ?? hard.totalMB;
  if ((out.mainLimitMB ?? hard.mainMB) > totalMB) throw Error('subpackages.mainLimitMB exceeds totalLimitMB');
  if (out.packageLimitMB !== undefined && out.packageLimitMB > totalMB) throw Error('subpackages.packageLimitMB exceeds totalLimitMB');
  return out;
}

export function subpackagePlanLimits(policy, platform) {
  if (!PLATFORMS.includes(platform)) throw Error('Unknown mini-game platform');
  const hard = PLATFORM_LIMITS[platform];
  const normalized = policy === undefined || policy === null
    ? {mode: 'auto', loading: 'lazy', prefetch: true, independent: false}
    : normalizeSubpackages(policy, platform);
  const totalMB = normalized.totalLimitMB ?? hard.totalMB;
  const packageMB = normalized.packageLimitMB ?? Math.min(hard.defaultPackageMB, totalMB);
  return {
    mode: normalized.mode,
    loading: normalized.loading,
    prefetch: normalized.prefetch,
    independent: normalized.independent,
    mainBytes: Math.floor((normalized.mainLimitMB ?? hard.mainMB) * 1024 * 1024),
    totalBytes: Math.floor(totalMB * 1024 * 1024),
    packageBytes: Math.floor(packageMB * 1024 * 1024),
    independentBytes: hard.independentMB * 1024 * 1024,
    maxPackages: normalized.maxPackages ?? hard.defaultMaxPackages
  };
}

export function platformHardLimits(platform) {
  if (!PLATFORMS.includes(platform)) throw Error('Unknown mini-game platform');
  const hard = PLATFORM_LIMITS[platform];
  return {
    mainBytes: hard.mainMB * 1024 * 1024,
    totalBytes: hard.totalMB * 1024 * 1024,
    packageBytes: hard.packageMB * 1024 * 1024,
    independentBytes: hard.independentMB * 1024 * 1024,
    maxPackages: hard.maxPackagesCap
  };
}

// Opt-in only; profile/CLI and direct stage validation share this guard.
export function normalizeHdResidentLayers(value,backend,hdEnabled) {
  if (value===undefined) return undefined;
  if (!Number.isInteger(value) || value<1 || value>64 || hdEnabled!==true ||
      (backend!=='webgpu' && backend!=='webgl2'))
    throw Error('Invalid hdResidentLayers: requires enabled HD and explicit WebGPU or WebGL2 backend, capacity 1..64');
  return value;
}

function defaultProfile() {
  return {
    appid: null, title: null, backend: null, orientation: null,
    showStatusBar: null, resizable: null, networkTimeout: null,
    projectConfig: null, ui: null, hd: true, remote: null, devServer: null,
    subpackages: {mode: 'auto', loading: 'lazy', prefetch: true, independent: false}
  };
}

// Validate and canonicalize one platform section plus CLI overrides.
export function resolveProfile(text, platform, defaults = {}, internal = {}) {
  if (!PLATFORMS.includes(platform)) throw Error('Unknown mini-game platform');
  const root = text.trim() ? parseStrictJson(text) : {};
  if (!plain(root)) throw Error('Invalid minigame.settings.json');
  if (internal.named && (!own(root, platform) || Object.keys(root).length !== 1))
    throw Error('Named profile requires exactly one ' + platform + ' section');
  for (const key of Object.keys(root)) {
    if (!PLATFORMS.includes(key)) throw Error('Unexpected mini-game platform: ' + key);
  }
  if (!internal.crossChecked) {
    for (const key of Object.keys(root)) {
      if (key === platform) continue;
      const otherDefaults = {};
      for (const field of ['title', 'width', 'height']) {
        if (own(defaults, field)) otherDefaults[field] = defaults[field];
      }
      resolveProfile(JSON.stringify({[key]: root[key]}), key, otherDefaults, {crossChecked: true});
    }
  }
  const raw = own(root, platform) ? root[platform] : {};
  let source;
  if (typeof raw === 'string') source = {appid: raw};
  else if (plain(raw)) source = raw;
  else throw Error('Invalid ' + platform + ' settings: expected AppId string or object');

  const allowed = ['appid', 'title', 'backend', 'orientation', 'showStatusBar', 'resizable',
    'networkTimeout', 'ui', 'hd', 'hdResidentLayers', 'remote', 'devServer', 'subpackages', ...(platform === 'wechat' ? ['projectConfig'] : [])];
  for (const key of Object.keys(source)) {
    if (key === 'projectConfig' && platform !== 'wechat') throw Error('projectConfig is only supported on wechat');
    if (!allowed.includes(key)) throw Error('Unknown ' + platform + ' setting: ' + key);
  }

  const out = defaultProfile();

  if (own(source, 'appid')) out.appid = checkAppId(platform, source.appid);
  if (defaults.appid !== undefined && defaults.appid !== null && defaults.appid !== '') {
    checkAppId(platform, defaults.appid);
    if (out.appid && out.appid !== defaults.appid) throw Error('AppId conflicts with minigame.settings.json');
    out.appid = defaults.appid;
  }

  if (own(source, 'backend')) out.backend = checkBackend(platform, source.backend);
  if (defaults.backend !== undefined && defaults.backend !== null && defaults.backend !== '') {
    const cli = checkBackend(platform, defaults.backend);
    if (out.backend && out.backend !== cli) throw Error('GraphicsBackend conflicts with minigame.settings.json');
    out.backend = cli;
  }
  if (!out.backend) out.backend = platform === 'wechat' ? 'auto' : 'webgpu';
  if (platform === 'douyin' && out.backend !== 'webgpu') throw Error('Douyin requires WebGPU');

  if (own(source, 'title')) out.title = checkTitle(source.title);
  if (out.title === null) out.title = checkTitle(defaults.title);
  checkSize(defaults.width);
  checkSize(defaults.height);
  const width = defaults.width, height = defaults.height;
  out.orientation = own(source, 'orientation')
    ? checkOrientation(platform, source.orientation)
    : (width > height ? 'landscape' : 'portrait');

  for (const key of ['showStatusBar', 'resizable']) {
    if (!own(source, key)) continue;
    if (typeof source[key] !== 'boolean') throw Error('Invalid ' + key);
    out[key] = source[key];
  }
  if (own(source, 'hd')) {
    if (typeof source.hd !== 'boolean') throw Error('Invalid hd setting');
    out.hd = source.hd;
  }
  const explicitBackend=own(source,'backend') ||
    (defaults.backend!==undefined && defaults.backend!==null && defaults.backend!=='');
  const residentLayers=normalizeHdResidentLayers(source.hdResidentLayers,explicitBackend?out.backend:undefined,out.hd);
  if (own(source, 'networkTimeout')) out.networkTimeout = normalizeNetworkTimeout(source.networkTimeout);
  if (own(source, 'projectConfig')) {
    if (platform !== 'wechat') throw Error('projectConfig is only supported on wechat');
    out.projectConfig = normalizeProjectConfig(source.projectConfig);
  }
  if (own(source, 'ui')) out.ui = normalizeUi(source.ui);
  if (own(source, 'remote')) out.remote = normalizeRemote(source.remote);
  if (own(source, 'devServer')) out.devServer = normalizeDevServer(source.devServer);
  if (own(source, 'subpackages')) out.subpackages = normalizeSubpackages(source.subpackages, platform);

  return {
    appid: out.appid,
    title: out.title,
    width,
    height,
    backend: out.backend,
    orientation: out.orientation,
    showStatusBar: out.showStatusBar,
    resizable: out.resizable,
    networkTimeout: out.networkTimeout,
    projectConfig: out.projectConfig,
    ui: out.ui,
    hd: out.hd,
    ...(residentLayers!==undefined?{hdResidentLayers:residentLayers}:{}),
    remote: out.remote,
    devServer: out.devServer,
    subpackages: out.subpackages
  };
}

// Emit canonical project.config.json and game.json values for one platform.
export function buildPlatformFiles(input) {
  const {platform, appid, title, width, height} = input;
  if (!PLATFORMS.includes(platform)) throw Error('Unknown mini-game platform');
  checkTitle(title);
  checkSize(width);
  checkSize(height);
  const wx = platform === 'wechat';
  if (appid !== undefined && appid !== null && appid !== '') checkAppId(platform, appid);
  if (!wx && input.projectConfig !== undefined && input.projectConfig !== null)
    throw Error('projectConfig is only supported on wechat');
  const projectConfig = input.projectConfig === undefined || input.projectConfig === null
    ? {setting: {es6: true, enhance: true}}
    : normalizeProjectConfig(input.projectConfig);
  const project = {projectname: title, setting: projectConfig.setting};
  if (wx) project.compileType = 'game';
  if (projectConfig.libVersion !== undefined) project.libVersion = projectConfig.libVersion;
  if (appid) project.appid = appid;
  if (input.remote !== undefined && input.remote !== null) {
    normalizeRemote(input.remote);
    project.packOptions = {ignore: [{type: 'folder', value: 'remote'}]};
  }

  const orientation = input.orientation === undefined || input.orientation === null
    ? (width > height ? 'landscape' : 'portrait')
    : checkOrientation(platform, input.orientation);
  const game = {deviceOrientation: orientation};
  for (const key of ['showStatusBar', 'resizable']) {
    const value = input[key];
    if (value === undefined || value === null) continue;
    if (typeof value !== 'boolean') throw Error('Invalid ' + key);
    game[key] = value;
  }
  if (input.networkTimeout !== undefined && input.networkTimeout !== null)
    game.networkTimeout = normalizeNetworkTimeout(input.networkTimeout);
  if (input.independent !== undefined && input.independent !== null && typeof input.independent !== 'boolean')
    throw Error('Invalid independent subpackage setting');
  if (input.packages !== undefined && input.packages !== null) {
    if (!Array.isArray(input.packages) || input.packages.length > 64)
      throw Error('Invalid subpackage list');
    const seen = new Set();
    const entries = input.packages.map(name => {
      if (typeof name !== 'string' || !/^pkg[1-9][0-9]?$/.test(name) || seen.has(name))
        throw Error('Invalid subpackage name');
      seen.add(name);
      return {name, root: name + '/'};
    });
    if (input.independent === true) entries.push({name: 'indep', root: 'indep/', independent: true});
    if (entries.length) game.subpackages = entries;
  }
  return {project, game, orientation};
}

function readSettingsFile(file) {
  if (!existsSync(file)) return '';
  const info = lstatSync(file);
  if (!info.isFile() || info.nlink !== 1 || info.size > MAX_SETTINGS_BYTES)
    throw Error('Invalid or oversize minigame.settings.json');
  const raw = readFileSync(file);
  if (raw.length !== info.size) throw Error('minigame.settings.json changed while reading');
  return new TextDecoder('utf-8', {fatal: true}).decode(raw);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [file, platform, defaultsJson, name] = process.argv.slice(2);
  try {
    const defaults = defaultsJson ? JSON.parse(defaultsJson) : {};
    const resolved = resolveProfile(readSettingsFile(file), platform, defaults, {named: !!name});
    console.log(JSON.stringify(resolved));
  } catch (error) {
    console.error(String(error && error.message || error));
    process.exitCode = 1;
  }
}
