// Execute the real exported WeChat mini-game package (game.js + runtime.js +
// backend_policy.js + metal.js) against a deterministic iPhone host exposing
// the native Metal bridge. No IDE GUI required; catches boot/ABI/policy bugs.
import {createRequire} from "node:module";
import {readFileSync, existsSync} from "node:fs";
import {join, resolve} from "node:path";
import vm from "node:vm";
import assert from "node:assert/strict";

const dir = resolve(process.argv[2] || "");
const simulator = process.argv.includes("--simulator");
assert(existsSync(join(dir, "game.js")), "missing game.js");
const req = createRequire(join(dir, "game.js"));
const config = JSON.parse(readFileSync(join(dir, "game.json"), "utf8"));
assert.equal(config.deviceOrientation, "landscape");

const calls = [];
const enc = {
  setPipeline(p){calls.push(["pipeline", p]);},
  setVertexBuffer(i, b){calls.push(["ubo", i, b.length]);},
  setFragmentTexture(t, i){calls.push(["texture", t, i]);},
  setFragmentSamplerState(s, i){calls.push(["sampler", s, i]);},
  setSpriteBuffer(i, heap, off, len){calls.push(["sprites", i, off, len]);},
  drawPrimitives(prim, count){calls.push(["draw", prim, count]);},
  endEncoding(){calls.push(["end"]);},
};
const bridge = {
  createLibrary(src){assert(src.includes("metal_stdlib"));calls.push(["library"]);return "lib";},
  createRenderPipeline(lib, vs, fs){calls.push(["pipeline-create", lib, vs, fs]);return "pipe";},
  createBuffer(size){calls.push(["buffer", size]);return {length:size, write(){calls.push(["write"]);}};},
  createTexture(desc){assert.equal(desc.pixels.byteLength, 512*512*4);calls.push(["atlas"]);return "tex";},
  createSampler(){calls.push(["sampler-create"]);return "smp";},
  beginRenderPass(){calls.push(["pass"]);return enc;},
  commit(){calls.push(["commit"]);},
  destroy(){calls.push(["destroy"]);},
};

let raf = null;
const listeners = new Map();
const storage = new Map();
const api = {
  platform: simulator ? "devtools" : "ios",
  getSystemInfoSync(){return {platform:"ios", model:"iPhone16,2", system:"iOS 18.0",
    windowWidth:960, windowHeight:540, pixelRatio:1, screenWidth:960, screenHeight:540,
    statusBarHeight:0, safeArea:{top:0,bottom:0,left:0,right:0}};},
  createCanvas(){return {width:960, height:540, addEventListener(){}, removeEventListener(){},
    getContext(name){assert.equal(name, "webgl2");return null;}};},
  createMetalContext(){return simulator ? null : bridge;},
  getGPU: simulator ? async()=>{throw Error('当前环境不支持 WebGPU');} : undefined,
  getFileSystemManager(){
    return {
      readFile({filePath, success, fail}){
        const p = join(dir, filePath.replace(/^\//, ""));
        try { success({data: readFileSync(p).buffer.slice(0)}); }
        catch (e) { fail({errMsg: String(e)}); }
      }
    };
  },
  createInnerAudioContext(){return {play(){}, stop(){}, destroy(){}, onError(){}};},
  onShow(fn){listeners.set("Show", fn);}, offShow(fn){assert.equal(listeners.get("Show"), fn);listeners.delete("Show");},
  onHide(fn){listeners.set("Hide", fn);}, offHide(fn){assert.equal(listeners.get("Hide"), fn);listeners.delete("Hide");},
  onWindowResize(fn){listeners.set("Resize", fn);}, offWindowResize(fn){assert.equal(listeners.get("Resize"), fn);listeners.delete("Resize");},
  onTouchStart(){}, offTouchStart(){}, onTouchMove(){}, offTouchMove(){},
  onTouchEnd(){}, offTouchEnd(){}, onTouchCancel(){}, offTouchCancel(){},
  getStorageSync(k){return storage.get(k) || "";},
  setStorageSync(k, v){storage.set(k, v);},
  showLoading(){}, hideLoading(){}, showToast(){},
  getLaunchOptionsSync(){return {path:"", query:{}};},
};
const cache = new Map();
function loadModule(spec, parent = dir) {
  const abs = spec.startsWith(".") ? resolve(parent, spec) : req.resolve(spec);
  const file = abs.endsWith(".js") ? abs : abs + ".js";
  if (cache.has(file)) return cache.get(file).exports;
  const mod = {exports: {}};
  cache.set(file, mod);
  const code = readFileSync(file, "utf8");
  const fn = vm.runInContext(`(function(require,module,exports){${code}\n})`, context, {filename: file});
  fn(s => loadModule(s, resolve(file, "..")), mod, mod.exports);
  return mod.exports;
}
const sandbox = {
  wx: api, console, require: loadModule, Math, Date, JSON, Uint8Array, Float32Array, Int32Array, Uint32Array,
  ArrayBuffer, TextDecoder, TextEncoder, Map, Set, Promise, Error, Object, Array, String, Number, Boolean,
  setTimeout, clearTimeout, setInterval, clearInterval, performance,
  requestAnimationFrame(fn){raf = fn; return 1;},
  cancelAnimationFrame(){raf = null;},
};
sandbox.GameGlobal = sandbox;
sandbox.globalThis = sandbox;
const context = vm.createContext(sandbox);
vm.runInContext(readFileSync(join(dir, "game.js"), "utf8"), context, {filename: join(dir, "game.js")});

const start = req("./runtime.js").start;
assert.equal(typeof start, "function");
// game.js calls runtime.start on load; wait for async atlas/bridge setup.
setTimeout(async () => {
  try {
    const stats = sandbox.GameGlobal.BlackEngine && sandbox.GameGlobal.BlackEngine.stats();
    assert(stats, "GameGlobal.BlackEngine.stats missing");
    assert.equal(stats.backend, "metal", JSON.stringify(stats));
    assert.equal(stats.requested, "metal");
    assert.equal(stats.fallbackReason, "");
    assert.equal(stats.gpu.source, "native.metal");
    assert(!sandbox.GameGlobal.BlackEngineError, sandbox.GameGlobal.BlackEngineError);
    for (let i = 1; i <= 3; i++) { assert(raf, "missing animation frame"); raf(i * 16); }
    const after = sandbox.GameGlobal.BlackEngine.stats();
    assert(after.gpu.draws >= 1, "no Metal frames drawn");
    assert(calls.some(c => c[0] === "atlas"), "atlas not uploaded");
    assert(calls.some(c => c[0] === "draw" && c[1] === 6), "quad draw missing");
    console.log(JSON.stringify({ok:true, backend:after.backend, draws:after.gpu.draws,
      uploads:after.gpu.uploads, sprites:after.gpu.sprites, frames:after.frames, atlas:true,
      fallbackReason:after.fallbackReason}));
  } catch (e) {
    console.error("METAL PACKAGE RUNTIME FAILED:", e.message, calls.slice(0, 12));
    process.exit(1);
  }
}, 400);
