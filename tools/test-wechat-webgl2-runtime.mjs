// Run the real exported WeChat WebGL2 package in headless Chromium with a real
// WebGL2 context (SwiftShader). Validates boot, atlas upload, shader compilation
// and non-blank pixel readback without IDE GUI.
import {createRequire} from "node:module";
import {createServer} from "node:http";
import {readFileSync, existsSync, statSync} from "node:fs";
import {join, extname, resolve} from "node:path";
import assert from "node:assert/strict";

const dir = resolve(process.argv[2] || "");
const simulatorFallback = process.argv.includes("--simulator-fallback");
assert(existsSync(join(dir, "game.js")), "missing game.js");
const require = createRequire(import.meta.url);
const {chromium} = require(process.env.PLAYWRIGHT_CORE || "playwright-core");
const mime = {".js":"text/javascript",".json":"application/json",".png":"image/png",
  ".bin":"application/octet-stream",".wav":"audio/wav"};
const server = createServer((req, res) => {
  if ((req.url || "/").split("?")[0] === "/") {
    res.writeHead(200, {"Content-Type": "text/html"}); res.end(html); return;
  }
  const path = join(dir, decodeURIComponent((req.url || "/").split("?")[0]).replace(/^\/+/, "") || "game.js");
  if (!path.startsWith(dir) || !existsSync(path) || statSync(path).isDirectory()) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, {"Content-Type": mime[extname(path)] || "application/octet-stream"});
  res.end(readFileSync(path));
});
await new Promise(r => server.listen(0, "127.0.0.1", r));
const port = server.address().port;
const html = `<!doctype html><html><body><script>
window.__modules = {};
function modRequire(spec) {
  const url = new URL(spec.endsWith('.js') ? spec : spec + '.js', location.href).href;
  if (window.__modules[url]) return window.__modules[url].exports;
  const mod = {exports:{}}; window.__modules[url] = mod;
  const code = window.__sources[url];
  if (!code) throw Error('Missing module ' + url);
  new Function('require','module','exports','window','GameGlobal','wx',code)(modRequire, mod, mod.exports, window, window, window.wx);
  return mod.exports;
}
(async () => {
  const files = ['game.js','runtime.js','webgl2.js','webgpu.js','backend_policy.js','post.js','sha256.js',
    'asset-manager.js','asset-bundle.js','gameplay.js','metal.js','project.config.json','game.json'];
  window.__sources = {};
  for (const f of files) {
    try { window.__sources[new URL(f, location.href).href] = await (await fetch(f)).text(); } catch (e) {}
  }
  window.__canvas = null;
  const listeners = {};
  window.wx = {
    platform: '${simulatorFallback ? 'devtools' : 'ios'}',
    ${simulatorFallback ? "getGPU(){throw Error('当前环境不支持 WebGPU');}," : ""}
    getSystemInfoSync(){return {platform:'${simulatorFallback ? 'devtools' : 'ios'}', model:'iPhone16,2', system:'iOS 18.0',
      windowWidth:960, windowHeight:540, pixelRatio:1, screenWidth:960, screenHeight:540,
      statusBarHeight:0, safeArea:{top:0,bottom:0,left:0,right:0}};},
    createCanvas(){const c=document.createElement('canvas'); c.width=960; c.height=540; window.__canvas=c; return c;},
    getFileSystemManager(){return {readFile({filePath,success,fail}){
      fetch(filePath.replace(/^\\//,'')).then(r=>r.arrayBuffer()).then(b=>success({data:b}))
        .catch(e=>fail({errMsg:String(e)}));
    }};},
    createInnerAudioContext(){return {play(){},stop(){},destroy(){},onError(){}};},
    onShow(f){listeners.Show=f;}, offShow(f){delete listeners.Show;},
    onHide(f){listeners.Hide=f;}, offHide(f){delete listeners.Hide;},
    onWindowResize(f){listeners.Resize=f;}, offWindowResize(f){delete listeners.Resize;},
    onTouchStart(){}, offTouchStart(){}, onTouchMove(){}, offTouchMove(){},
    onTouchEnd(){}, offTouchEnd(){}, onTouchCancel(){}, offTouchCancel(){},
    getStorageSync(){return '';}, setStorageSync(){},
    showLoading(){}, hideLoading(){}, showToast(){},
    getLaunchOptionsSync(){return {path:'',query:{}};},
  };
  window.GameGlobal = window;
  modRequire('game.js');
})().catch(e => { window.__bootError = String(e); console.error(e); });
</script></body></html>`;
const browser = await chromium.launch({headless:true, args:[
  "--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader"]});
try {
  const page = await browser.newPage({viewport:{width:960,height:540}});
  const errors = [];
  page.on("pageerror", e => errors.push(String(e)));
  page.on("console", m => { errors.push("console:"+m.type()+":"+m.text()); });
  await page.goto(`http://127.0.0.1:${port}/`, {waitUntil:"domcontentloaded"});
  await page.waitForFunction(() => window.GameGlobal && window.GameGlobal.BlackEngine && window.GameGlobal.BlackEngine.stats().gpu,
    null, {timeout:15000}).catch(async e=>{
      console.error("BOOT", JSON.stringify(await page.evaluate(()=>({bootError:window.__bootError, sources:Object.keys(window.__sources||{}), wx:!!window.wx, modReq:typeof window.modRequire,
        appError:window.GameGlobal && window.GameGlobal.BlackEngineError,
        stats:window.GameGlobal && window.GameGlobal.BlackEngine && window.GameGlobal.BlackEngine.stats()}))),
        errors.slice(0,5), e.message);
      throw e;
    });
  await page.waitForFunction(() => window.GameGlobal.BlackEngine.stats().gpu.draws >= 3, null, {timeout:15000});
  const out = await page.evaluate(() => {
    const s = window.GameGlobal.BlackEngine.stats();
    const c = window.__canvas, gl = c.getContext("webgl2");
    const p = new Uint8Array(4);
    gl.readPixels(Math.floor(c.width/2), Math.floor(c.height/2), 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, p);
    return {backend:s.backend, requested:s.requested, fallbackReason:s.fallbackReason,
      draws:s.gpu.draws, uploads:s.gpu.uploads, sprites:s.sprites, frames:s.frames,
      pixel:Array.from(p), error:window.GameGlobal.BlackEngineError || window.__bootError || ""};
  });
  assert.equal(out.backend, "webgl2", JSON.stringify(out) + " " + errors.join(" | "));
  if (simulatorFallback) {
    assert.match(out.fallbackReason, /requires WeChat iOS/);
    assert(!errors.some(e => e.includes("当前环境不支持 WebGPU")),
      "wx.getGPU invoked on devtools simulator: " + errors.join(" | "));
  }
  assert.equal(out.error, "");
  assert(out.draws >= 3);
  assert(out.pixel[0] + out.pixel[1] + out.pixel[2] > 24, "center pixel blank: " + JSON.stringify(out.pixel));
  console.log(JSON.stringify({ok:true, ...out}));
} finally { await browser.close(); server.close(); }
