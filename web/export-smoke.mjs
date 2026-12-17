// Offline local gameplay export smoke. Supply an unused proof directory
// followed by one or more trusted output directories.
import assert from "node:assert/strict";
import {mkdir,lstat} from "node:fs/promises";
import {createRequire} from "node:module";
import {join,resolve} from "node:path";
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_CORE||"playwright-core");
const [output,...dirs]=process.argv.slice(2);
assert(output && dirs.length,"Expected OUTPUT EXPORT ...");
await mkdir(output);
const browser=await chromium.launch({headless:true,args:[
  "--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader",
  "--enable-unsafe-webgpu","--use-webgpu-adapter=swiftshader",
]});
try {
  for (const [index,path] of dirs.entries()) {
    const dir=resolve(path);
    assert((await lstat(dir)).isDirectory());
    for (const backend of ["webgpu","webgl2"]) {
      const ctx=await browser.newContext({offline:true,serviceWorkers:"block",viewport:{width:640,height:360}});
      const errors=[];
      try {
        await ctx.route("**/*",async route=>{
          const u=new URL(route.request().url());
          if (u.origin!=="https://localhost" || !/^\/[a-zA-Z0-9_-]+\.[a-z0-9]+$/.test(u.pathname))
            return route.abort();
          const file=join(dir,u.pathname.slice(1));
          if (!(await lstat(file).catch(()=>null))?.isFile()) return route.abort();
          const type={mjs:"text/javascript",wasm:"application/wasm",html:"text/html",json:"application/json",png:"image/png"};
          return route.fulfill({path:file,contentType:type[file.split(".").pop()]||"application/octet-stream"});
        });
        const page=await ctx.newPage();
        page.on("pageerror",e=>errors.push(e.message));
        if (backend==="webgl2") await page.addInitScript(()=>Object.defineProperty(navigator,"gpu",{value:undefined}));
        await page.goto("https://localhost/index.html");
        await page.waitForSelector('canvas[data-state="playing"],canvas[data-state="failed"]',{timeout:15000});
        const state=await page.locator("canvas").evaluate(c=>({...c.dataset}));
        assert.equal(state.state,"playing",await page.locator("output").textContent());
        assert.equal(state.graphics,backend);
        assert(state.game);
        if (backend==="webgl2") assert.equal(state.graphicsFallback,"WebGPU unavailable");
        await page.keyboard.press("ArrowRight");
        await page.evaluate(()=>new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(()=>done()))));
        assert.equal(await page.locator("canvas").getAttribute("data-state"),"playing");
        await page.screenshot({path:join(output,index+"-"+backend+".png")});
        assert.deepEqual(errors,[]);
        console.log(JSON.stringify({index,backend,scene:state.sprites===undefined?"3d":"2d",post:state.post!==undefined,state:state.state}));
      } finally { await ctx.close(); }
    }
  }
} finally { await browser.close(); }
