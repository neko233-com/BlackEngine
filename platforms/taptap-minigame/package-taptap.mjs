// Independent TapTap mini-game assembler (build-host only, Node 22+).
// Reuses shared minigame/runtime/* files verbatim (including post.js), never
// evaluates the generated game, and never writes outside the new export dir.
import {lstatSync, readdirSync, readFileSync, mkdirSync, writeFileSync, existsSync} from 'node:fs';
import {dirname, join, resolve} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {crc32, deflateSync} from 'node:zlib';
import {createRequire} from 'node:module';
import {fromPng} from '../../tools/texture-import.mjs';
import {decodeBank} from '../../web/audio.mjs';
import {normalizeUi, normalizeRemote, normalizeDevServer} from '../../minigame/settings.mjs';

const requireRuntime = createRequire(import.meta.url);
const postFX = requireRuntime('../../minigame/runtime/post.js');
const root = fileURLToPath(new URL('../../', import.meta.url));
const sharedRuntime = fileURLToPath(new URL('../../minigame/runtime/', import.meta.url));
const utf8 = new TextDecoder('utf-8', {fatal: true});
const budget = 16 * 1024 * 1024;
const sharedHosts = ['runtime.js', 'sha256.js', 'asset-manager.js', 'asset-bundle.js', 'webgpu.js', 'post.js', 'backend_policy.js', 'metal.js'];
const allowedBackends = ['auto', 'metal', 'webgpu', 'webgl2'];
const graphicsPriority = ['metal', 'webgpu', 'webgl2'];
const knownMacros = Object.freeze([
  'SDK_ALIPAY', 'SDK_GOOGLE_PLAY', 'SDK_IOS', 'SDK_MINIGAME_WX',
  'SDK_PHONE_LOGIN', 'SDK_TAPTAP', 'SDK_TENCENT'
]);
const allowedMacros = Object.freeze(['SDK_TAPTAP']);
const forbidden = /(?:appsecret|client[_-]?secret|clienttoken|accesstoken|auth[_-]?token|apikey|privatekey|password|authorization\s*:)/i;

function check(ok, message) {
  if (!ok) throw Error(message);
}
function sha256(data) {
  return createHash('sha256').update(data).digest('hex');
}
function read(file, limit = budget) {
  const info = lstatSync(file);
  check(info.isFile() && info.nlink === 1 && info.size > 0 && info.size <= limit, 'Invalid, linked or oversized file: ' + file);
  const data = readFileSync(file);
  check(data.length === info.size, 'File changed while reading: ' + file);
  return data;
}
function json(obj) {
  return JSON.stringify(obj, null, 2) + '\n';
}
function checkCredentials(value, label) {
  check(typeof value === 'string' && !forbidden.test(value), 'Forbidden credential string in ' + label);
}

function normalizeMacros(macros) {
  const list = macros === undefined || macros === null ? [] : macros;
  check(Array.isArray(list), 'Invalid TapTap SDK macro list');
  const seen = new Set();
  for (const macro of list) {
    check(typeof macro === 'string', 'unknown_macro:' + String(macro));
    check(knownMacros.includes(macro), 'unknown_macro:' + macro);
    check(allowedMacros.includes(macro), 'incompatible_platform:' + macro + ':taptap');
    check(!seen.has(macro), 'duplicate_macro:' + macro);
    seen.add(macro);
  }
  return [...seen].sort();
}

function normalizeInput(input) {
  check(input && typeof input === 'object' && !Array.isArray(input), 'Invalid TapTap export options');
  const {platform, appid, title, width, height, backend, orientation, macros, sdkFeatures, post,
    ui, remote, devServer, applicationId} = input;
  check(platform === 'taptap', 'TapTap export requires platform taptap');
  check(typeof applicationId === 'string' && /^[a-z][a-z0-9]{0,31}(?:\.[a-z][a-z0-9]{0,31}){2,}$/.test(applicationId),
    'Invalid applicationId');
  checkCredentials(applicationId, 'applicationId');
  check(typeof title === 'string' && title.trim().length > 0 && title.length <= 80 && !/\p{Cc}/u.test(title),
    'Invalid title');
  checkCredentials(title, 'title');
  check(Number.isInteger(width) && Number.isInteger(height) && width >= 240 && width <= 8192 && height >= 240 && height <= 8192,
    'Invalid design size');
  const want = backend === undefined || backend === null || backend === '' ? 'auto' : String(backend);
  check(allowedBackends.includes(want), 'Unsupported TapTap graphics backend: ' + want);
  const sdkMacros = normalizeMacros(macros);
  check(sdkFeatures && typeof sdkFeatures === 'object' && !Array.isArray(sdkFeatures) &&
    sdkFeatures.platform === 'taptap' && sdkFeatures.buildKind === 'minigame' &&
    Number.isInteger(sdkFeatures.mask) && sdkFeatures.mask >= 0 && sdkFeatures.mask <= 127 &&
    sdkFeatures.canonical === sdkMacros.join(',') &&
    Array.isArray(sdkFeatures.enabled) && sdkFeatures.enabled.join(',') === sdkMacros.join(',') &&
    Array.isArray(sdkFeatures.adapters) && sdkFeatures.adapters.length === sdkMacros.length &&
    sdkFeatures.adapters.every(name => typeof name === 'string' && /^Sdk[A-Za-z0-9]+\.wang$/.test(name)),
    'Invalid TapTap SDK feature configuration');
  if (appid !== undefined && appid !== null && appid !== '') {
    check(typeof appid === 'string' && /^(?:[0-9]{6,20}|tap[A-Za-z0-9]{6,32})$/.test(appid),
      'Invalid TapTap AppId');
    checkCredentials(appid, 'appid');
  }
  const resolvedOrientation = orientation === undefined || orientation === null
    ? (width > height ? 'landscape' : 'portrait') : String(orientation);
  check(['landscape', 'portrait'].includes(resolvedOrientation), 'Invalid TapTap orientation');
  const normalizedUi = ui === undefined || ui === null ? null : normalizeUi(ui);
  const normalizedRemote = remote === undefined || remote === null ? null : normalizeRemote(remote);
  const normalizedDev = devServer === undefined || devServer === null ? null : normalizeDevServer(devServer);
  if (normalizedDev && normalizedDev.enabled) {
    check(normalizedRemote, 'devServer requires remote assets configuration');
  }
  const config = {
    width, height, backend: want,
    atlas: 'assets/sprites.png',
    atlasBytes: 'assets/sprites.bin',
    audio: {},
    post: post === null || post === undefined ? null : postFX.validatePost(post),
    sdkMacros
  };
  if (appid) config.appid = appid;
  if (normalizedUi) config.ui = normalizedUi;
  if (normalizedRemote) config.remote = normalizedRemote;
  if (normalizedDev && normalizedDev.enabled) {
    config.remote = {...normalizedRemote, baseUrl: 'http://127.0.0.1:' + normalizedDev.port, cache: false};
  }
  return {appid: appid || null, title, width, height, backend: want,
    orientation: resolvedOrientation, macros: sdkMacros, sdkFeatures, config};
}

function chunk(name, bytes) {
  const output = Buffer.alloc(12 + bytes.length);
  output.writeUInt32BE(bytes.length);
  output.write(name, 4);
  bytes.copy(output, 8);
  output.writeUInt32BE(crc32(output.subarray(4, -4)), output.length - 4);
  return output;
}
function encodeAtlas(raw) {
  check(raw.length === 12 + 512 * 2048 && raw.toString('latin1', 0, 4) === 'BTX1' &&
    raw.readUInt32LE(4) === 512 && raw.readUInt32LE(8) === 512, 'Expected 512x512 RGBA sprite texture');
  const header = Buffer.alloc(13);
  header.writeUInt32BE(512, 0);
  header.writeUInt32BE(512, 4);
  header[8] = 8;
  header[9] = 6;
  const rows = Buffer.alloc(512 * 2049);
  for (let y = 0; y < 512; y++) raw.copy(rows, y * 2049 + 1, 12 + y * 2048, 12 + (y + 1) * 2048);
  const png = Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', header),
    chunk('IDAT', deflateSync(rows, {level: 9})), chunk('IEND', Buffer.alloc(0))]);
  check(fromPng(png).equals(raw), 'Atlas round trip failed');
  return png;
}
function waveHeader(length) {
  const header = Buffer.alloc(44);
  header.write('RIFF');
  header.writeUInt32LE(36 + length, 4);
  header.write('WAVEfmt ', 8);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(2, 22);
  header.writeUInt32LE(48000, 24);
  header.writeUInt32LE(192000, 28);
  header.writeUInt16LE(4, 32);
  header.writeUInt16LE(16, 34);
  header.write('data', 36);
  header.writeUInt32LE(length, 40);
  return header;
}
function glModule() {
  const source = utf8.decode(read(join(root, 'web/webgl2.mjs')));
  const signature = 'export function createWebGL2(';
  check(source.includes(signature), 'Missing shared WebGL2 renderer');
  return "'use strict';\n" + source.replace(signature, 'function createWebGL2(') + '\nmodule.exports={createWebGL2};\n';
}
function factory(generated) {
  return '(function(globalThis,performance){\n' + generated +
    '\nmodule.exports=createBlackEngineGame;\n})(typeof GameGlobal==="object"?GameGlobal:globalThis,' +
    'typeof performance==="object"&&typeof performance.now==="function"?performance:{now:()=>Date.now()});\n';
}
function boot(config, gl) {
  const fallback = gl ? ",require('./webgl2.js').createWebGL2" : '';
  return `'use strict';
const config=${JSON.stringify(config)};
Promise.resolve().then(()=>require('./gameplay.js')())
  .then(game=>require('./runtime.js').start(tap,game,config${fallback}))
  .then(session=>{GameGlobal.BlackEngine=session;})
  .catch(error=>{
    const message=String(error);
    GameGlobal.BlackEngineError=message;
    console.error('BlackEngine startup failed',message);
    if (typeof tap.showModal==='function') tap.showModal({title:'BlackEngine',content:message,showCancel:false});
    throw error;
  });
`;
}
function validateGameplay(source) {
  for (const symbol of ['createBlackEngineGame', '_BEGameInit', '_BEGameCreate', '_BEGameFrame',
    '_BEGameSprites', '_BEGameDestroy', 'HEAPF32']) {
    check(source.includes(symbol), 'Missing gameplay symbol: ' + symbol);
  }
  check(!/\b(?:require|eval|import)\s*\(|\bnew\s+Function\s*\(/.test(source),
    'External or dynamic loader in generated gameplay');
}
function walkFiles(dir) {
  const out = [];
  function walk(abs, rel) {
    const info = lstatSync(abs);
    check(!info.isSymbolicLink() && (info.isDirectory() || (info.isFile() && info.nlink === 1)),
      'Invalid or linked package path: ' + (rel || dir));
    if (info.isDirectory()) {
      for (const name of readdirSync(abs).sort()) {
        check(name && name !== '.' && name !== '..' && !name.includes('\\'), 'Invalid package path: ' + name);
        walk(join(abs, name), rel ? rel + '/' + name : name);
      }
    } else out.push(rel);
  }
  walk(dir, '');
  return out;
}

export function assemble(stage, dir) {
  check(lstatSync(dir).isDirectory() && !readdirSync(dir).length, 'TapTap export requires a new empty directory');
  const opts = JSON.parse(utf8.decode(read(join(stage, 'export.json'), 16384)));
  const input = normalizeInput(opts);
  const files = new Map();
  const add = (path, data) => {
    check(typeof path === 'string' && !path.startsWith('/') && !path.includes('\\') &&
      !path.split('/').includes('..'), 'Invalid package path: ' + path);
    check(!files.has(path), 'Duplicate package path: ' + path);
    const text = Buffer.isBuffer(data) ? data.toString('utf8') : String(data);
    check(!forbidden.test(text), 'Forbidden credential string in ' + path);
    files.set(path, Buffer.isBuffer(data) ? data : Buffer.from(data));
  };

  const rawAtlas = read(join(stage, 'atlas.betex'));
  add('assets/sprites.png', encodeAtlas(rawAtlas));
  add('assets/sprites.bin', rawAtlas.subarray(12));
  add('assets/main.scene.json', read(join(stage, 'main.scene')));
  const gameplay = utf8.decode(read(join(stage, 'gameplay.js')));
  validateGameplay(gameplay);
  add('gameplay.js', Buffer.from(factory(gameplay)));

  const bank = join(stage, 'audio.beaudio');
  if (existsSync(bank)) {
    const raw = read(bank);
    let offset = 12;
    for (const clip of decodeBank(raw)) {
      const length = clip.left.length * 4;
      check(/^[1-9][0-9]{0,4}$/.test(String(clip.id)), 'Invalid audio cue id');
      const wav = Buffer.concat([waveHeader(length), raw.subarray(offset + 8, offset + 8 + length)]);
      add('assets/' + clip.id + '.wav', wav);
      input.config.audio[String(clip.id)] = 'assets/' + clip.id + '.wav';
      offset += 8 + length;
    }
  }
  const hdStage = join(stage, 'hd');
  if (existsSync(hdStage)) {
    const manifest = JSON.parse(utf8.decode(read(join(hdStage, 'manifest.json'), 4096)));
    check(manifest && manifest.format === 'be.hdmini/1' && Object.keys(manifest).length === 5 &&
      Number.isInteger(manifest.layers) && manifest.layers >= 1 && manifest.layers <= 64 &&
      Number.isInteger(manifest.width) && Number.isInteger(manifest.height) &&
      manifest.width >= 8 && manifest.width <= 4096 && manifest.height >= 8 && manifest.height <= 4096 &&
      Array.isArray(manifest.files) && manifest.files.length === manifest.layers, 'Invalid HD layer manifest');
    check(readdirSync(hdStage).sort().join(',') === [...manifest.files, 'manifest.json'].sort().join(','),
      'Unexpected HD layer files');
    const hd = {width: manifest.width, height: manifest.height, files: []};
    for (let i = 0; i < manifest.layers; i++) {
      const name = manifest.files[i];
      check(typeof name === 'string' && /^[0-9]+\.(png|jpg)$/.test(name) && name.split('.')[0] === String(i),
        'Invalid HD layer file name');
      const data = read(join(hdStage, name));
      if (name.endsWith('.png')) check(fromPng(data).readUInt32LE(4) === manifest.width &&
        fromPng(data).readUInt32LE(8) === manifest.height, 'HD layer dimensions mismatch: ' + name);
      const path = 'assets/hd/' + i + name.slice(name.indexOf('.'));
      add(path, data);
      hd.files.push(path);
    }
    input.config.hd = hd;
  }

  // Optional SDK adapters: only staged when their macro is enabled; disabled
  // adapters never enter the export. FeatureConfig.wang is always present.
  const sdkStage = join(stage, 'sdk');
  check(existsSync(join(sdkStage, 'feature-config.json')), 'Missing TapTap SDK feature configuration');
  const stagedSdk = readdirSync(sdkStage).sort();
  const expectedSdk = ['FeatureConfig.wang', 'feature-config.json', ...input.sdkFeatures.adapters].sort();
  check(stagedSdk.join(',') === expectedSdk.join(','), 'Unexpected staged SDK adapter set');
  for (const name of stagedSdk) add('sdk/' + name, read(join(sdkStage, name)));

  let sharedPostSha = '';
  for (const name of sharedHosts) {
    const data = read(join(sharedRuntime, name));
    if (name === 'post.js') sharedPostSha = sha256(data);
    add(name, data);
  }
  const includeGl = input.backend !== 'webgpu';
  if (includeGl) add('webgl2.js', Buffer.from(glModule()));
  add('game.js', Buffer.from(boot(input.config, includeGl)));

  const project = {
    format: 'be.taptap-project/1',
    projectname: input.title,
    platform: 'taptap',
    setting: {es6: false},
    sdkMacros: input.macros
  };
  if (input.appid) project.appid = input.appid;
  if (input.config.remote) project.packOptions = {ignore: [{type: 'folder', value: 'remote'}]};
  add('project.config.json', Buffer.from(json(project)));
  const game = {deviceOrientation: input.orientation};
  add('game.json', Buffer.from(json(game)));

  const moduleDir = join(stage, 'module');
  check(existsSync(join(moduleDir, 'platform-modules.json')), 'Missing platform module activation report');
  const moduleReport = JSON.parse(utf8.decode(read(join(moduleDir, 'platform-modules.json'), 16384)));
  check(moduleReport.platform === 'taptap' && moduleReport.module === 'taptap-minigame' && moduleReport.activated === true &&
    moduleReport.runtime === 'hybrid-aot+wanglib', 'Invalid TapTap platform activation');
  delete moduleReport.generatedAt;
  add('platform-modules.json', Buffer.from(json(moduleReport)));
  add('platform-skills/taptap-minigame/SKILL.md', read(join(moduleDir, 'platform-skills/taptap-minigame/SKILL.md'), 65536));

  let bytes = 0;
  const hash = createHash('sha256');
  const table = {};
  for (const path of [...files.keys()].sort()) {
    const data = files.get(path);
    bytes += data.length;
    check(bytes <= budget, 'TapTap export exceeds 16 MiB raw budget');
    const digest = sha256(data);
    table[path] = {size: data.length, sha256: digest};
    hash.update(path + ':' + data.length + ':').update(data);
  }
  const manifest = {
    format: 'be.taptap-export/1',
    platform: 'taptap',
    runtime: 'hybrid-aot+wanglib',
    applicationId: opts.applicationId,
    title: input.title,
    backend: input.backend,
    appid: input.appid,
    localOnly: !input.appid,
    orientation: input.orientation,
    macros: input.macros,
    sdkFeatures: input.sdkFeatures,
    graphicsPriority,
    deviceVerified: false,
    uploads: false,
    ideHooks: false,
    webViewFallback: false,
    sharedPost: {path: 'post.js', sha256: sharedPostSha},
    files: table,
    bytes,
    sha256: hash.digest('hex')
  };
  if (opts.writeAssetPlan) {
    const plan = {format: 'be.taptap-assetplan/1', assets: table};
    add('asset-plan.json', Buffer.from(json(plan)));
  }
  for (const path of [...files.keys()].sort()) {
    const target = join(dir, path);
    mkdirSync(dirname(target), {recursive: true});
    writeFileSync(target, files.get(path), {flag: 'wx'});
  }
  writeFileSync(join(dir, 'taptap.manifest.json'), json(manifest), {flag: 'wx'});
  const actual = walkFiles(dir);
  const expected = [...files.keys(), 'taptap.manifest.json'].sort();
  check(actual.length === expected.length && actual.every((name, i) => name === expected[i]),
    'TapTap export file set mismatch');
  return {format: manifest.format, platform: 'taptap', runtime: manifest.runtime, backend: manifest.backend,
    appid: manifest.appid, localOnly: manifest.localOnly, macros: manifest.macros,
    sdkFeatures: manifest.sdkFeatures,
    graphicsPriority, deviceVerified: false, sharedPost: manifest.sharedPost,
    bytes, files: expected.length, sha256: manifest.sha256};
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [stage, dir] = process.argv.slice(2);
  try {
    console.log(JSON.stringify(assemble(stage, dir)));
  } catch (error) {
    console.error(String(error && error.message || error));
    process.exitCode = 1;
  }
}
