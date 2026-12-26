// Playwright + local Chromium only. Intercept every URL, including the player
// assets, so this smoke needs no server, build, network or real project.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {mkdir,readFile} from "node:fs/promises";
import {createRequire} from "node:module";
import {join} from "node:path";

const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_CORE||"playwright-core");
const output=process.argv[2];
if (output) await mkdir(output);
const origin="https://localhost";
const scene=Buffer.from(new Float32Array([
  1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1,
  0,0,-1,0, 1,
  ...[[-1,-1],[1,-1],[0,1]].flatMap(([x,y])=>[x,y,0,0,0,1,0xff0000,0,0,0,0]),
]).buffer);
const digest=createHash("sha256").update(scene).digest("hex");
const html=(await readFile(new URL("./index.html",import.meta.url),"utf8"))
  .replace("<canvas ",'<canvas data-base-scene="'+digest+'" ');
const assets=new Map([
  ["/",["text/html",html]],
  ["/probe",["text/html","<!doctype html>"]],
  ["/updates.json",["application/json","null"]],
  ["/base.bemesh",["application/octet-stream",scene]],
  ["/base.betex",["application/octet-stream",Buffer.from("425458310100000001000000ffffffff","hex")]],
  ["/base.beaudio",["application/octet-stream",Buffer.from("42414b3180bb000001000000010000000100000000000000","hex")]],
]);
for (const name of ["player","graphics","updates","geometry","audio","behavior","webgl2","asset_cache","texture_runtime","media"]) {
  assets.set("/"+name+".mjs",["text/javascript",await readFile(new URL("./"+name+".mjs",import.meta.url))]);
}
assets.set("/player.wgsl",["text/plain",await readFile(new URL("./player.wgsl",import.meta.url))]);

const browser=await chromium.launch({headless:true,executablePath:process.env.BE_CHROME,args:[
  "--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader",
  "--enable-unsafe-webgpu","--use-webgpu-adapter=swiftshader",
]});
const results={};
try {
  const context=await browser.newContext({offline:true,viewport:{width:320,height:180}});
  const errors=[];
  await context.route("**/*",route=>{
    const url=new URL(route.request().url());
    const asset=url.origin===origin && assets.get(url.pathname);
    if (asset) return route.fulfill({contentType:asset[0],body:asset[1]});
    if (url.origin!==origin || !["/app-icon.png","/favicon.ico"].includes(url.pathname)) errors.push(url.href);
    return route.abort();
  });
  const probe=await context.newPage();
  await probe.goto(origin+"/probe");
  const available=await probe.evaluate(async()=>!!await navigator.gpu?.requestAdapter());
  await probe.close();

  async function check(name,query,disableGPU,expected) {
    const page=await context.newPage();
    page.on("pageerror",err=>errors.push(err.message));
    if (disableGPU) await page.addInitScript(()=>Object.defineProperty(navigator,"gpu",{value:undefined}));
    await page.goto(origin+"/"+query);
    await page.waitForSelector('canvas[data-state="playing"], canvas[data-state="failed"]',{timeout:6000});
    const data=await page.locator("canvas").evaluate(c=>({...c.dataset}));
    const status=await page.locator("output").textContent();
    if (!expected) {
      assert.equal(data.state,"failed");
      assert.match(status,/WebGPU unavailable/);
      results[name]="rejected";
    } else {
      assert.equal(data.state,"playing",status);
      assert.equal(data.graphics,expected);
      assert.equal(data.triangles,"1");
      assert.equal(data.graphicsFallback,disableGPU ? "WebGPU unavailable" : undefined);
      const png=await page.screenshot({path:output && join(output,name+".png")});
      const center=await page.evaluate(async bytes=>{
        const image=await createImageBitmap(new Blob([bytes],{type:"image/png"}));
        const ctx=new OffscreenCanvas(1,1).getContext("2d");
        ctx.drawImage(image,-image.width/2,-image.height/2);
        return [...ctx.getImageData(0,0,1,1).data];
      },new Uint8Array(png));
      assert.deepEqual(center,[255,0,0,255],name);
      results[name]=data.graphics;
    }
    await page.close();
  }
  await check("explicit","?graphics=webgl2",false,"webgl2");
  await check("fallback","",true,"webgl2");
  await check("strict","?graphics=webgpu",true,null);
  if (available) await check("preferred","",false,"webgpu");
  else results.preferred="skipped: no WebGPU adapter";
  assert.deepEqual(errors,[]);
  console.log(JSON.stringify({results,output}));
} finally {
  await browser.close();
}
