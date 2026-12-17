// Editor activation QA: prove the exported branch is absent at the GPU,
// not just in a manifest. The paired control is served in memory only.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {createServer} from "node:http";
import {mkdir, mkdtemp, readFile, writeFile} from "node:fs/promises";
import {createRequire} from "node:module";
import {join, resolve} from "node:path";
import {bakedGeometry} from "./geometry.mjs";

const {chromium}=createRequire(import.meta.url)("playwright-core");
assert(process.argv[2],"node web/verify-scene-active.mjs <active-ui QA directory>");
const qa=resolve(process.argv[2]), dir=join(qa,"players/web");
const width=1280, height=720;
const digest=data=>createHash("sha256").update(data).digest("hex");
const base=await readFile(join(dir,"base.bemesh"));
const on=await readFile(join(qa,"on.bemesh"));
assert(base.equals(await readFile(join(qa,"world.bemesh"))),"off reference != packaged BE2");
const html=await readFile(join(dir,"index.html"),"utf8");
const marker='data-base-scene="'+digest(base)+'"';
assert(html.includes(marker),"embedded mesh digest mismatch");
const control=html.replace(marker,'data-base-scene="'+digest(on)+'"');
const {uniforms:vp,vertices}=bakedGeometry(on);
const off=bakedGeometry(base);
assert.deepEqual(off.uniforms,vp);
assert.equal(vertices.length-off.vertices.length,36*11);
assert(Buffer.from(vertices.buffer,vertices.byteOffset+36*44,off.vertices.byteLength)
  .equals(Buffer.from(off.vertices.buffer,off.vertices.byteOffset,off.vertices.byteLength)),
  "non-branch geometry changed");

// Fixture: Tip and Keep are the first two cubes, both unbound and stationary.
// Bound the allowed delta from actual projected corners, not screenshot coordinates.
function box(start,color) {
  const x=[],y=[];
  for(let i=start;i<start+36;i++) {
    const j=i*11;
    assert.equal(vertices[j+6],color);
    assert.equal(vertices[j+10],0);
    const clip=k=>vp[k]*vertices[j]+vp[k+4]*vertices[j+1]+vp[k+8]*vertices[j+2]+vp[k+12];
    assert(clip(3)>0);
    x.push(width/2+height/2*clip(0)/clip(3));
    y.push(height/2-height/2*clip(1)/clip(3));
  }
  return {left:Math.floor(Math.min(...x)),right:Math.ceil(Math.max(...x)),
    top:Math.floor(Math.min(...y)),bottom:Math.ceil(Math.max(...y))};
}
const tip=box(0,0xff9c63),keep=box(36,0x40dbc4);
const inside=(b,x,y)=>x>=b.left&&x<=b.right&&y>=b.top&&y<=b.bottom;

// Append a readback to the very first render submission. At this point the
// actual player has dt=0; the game, clock, shader and input remain untouched.
function observe() {
  let device,surface,drawCount=0,drawVertices=0;
  const configure=GPUCanvasContext.prototype.configure;
  GPUCanvasContext.prototype.configure=function(options) {
    device=options.device;
    configure.call(this,{...options,usage:GPUTextureUsage.RENDER_ATTACHMENT|GPUTextureUsage.COPY_SRC});
  };
  const get=GPUCanvasContext.prototype.getCurrentTexture;
  GPUCanvasContext.prototype.getCurrentTexture=function() {
    return surface=get.call(this);
  };
  const draw=GPURenderPassEncoder.prototype.draw;
  GPURenderPassEncoder.prototype.draw=function(n,...args) {
    drawCount++;
    drawVertices+=n;
    draw.call(this,n,...args);
  };
  const submit=GPUQueue.prototype.submit;
  GPUQueue.prototype.submit=function(commands) {
    if(!surface||globalThis.firstFrame) return submit.call(this,commands);
    const {width,height,format}=surface;
    const {vendor,architecture,isFallbackAdapter}=device.adapterInfo;
    const info={width,height,format,vendor,architecture,isFallbackAdapter,drawCount,drawVertices};
    const bytesPerRow=width*4; // 1280 * 4 is a multiple of 256.
    const buffer=device.createBuffer({size:bytesPerRow*height,usage:GPUBufferUsage.COPY_DST|GPUBufferUsage.MAP_READ});
    const encoder=device.createCommandEncoder();
    encoder.copyTextureToBuffer({texture:surface},{buffer,bytesPerRow},[width,height]);
    submit.call(this,[...commands,encoder.finish()]);
    globalThis.firstFrame=buffer.mapAsync(GPUMapMode.READ).then(()=>{
      const bytes=new Uint8Array(buffer.getMappedRange()).slice();
      if(format==="bgra8unorm") for(let i=0;i<bytes.length;i+=4) {
        const b=bytes[i]; bytes[i]=bytes[i+2]; bytes[i+2]=b;
      }
      const canvas=document.createElement("canvas");
      canvas.width=width; canvas.height=height;
      const rgba=new Uint8ClampedArray(bytes.buffer);
      canvas.getContext("2d").putImageData(new ImageData(rgba,width,height),0,0);
      return {info,raw:bytes.toBase64(),png:canvas.toDataURL().split(",")[1]};
    }).finally(()=>buffer.destroy());
  };
}

const mime={html:"text/html; charset=utf-8",mjs:"text/javascript",json:"application/json",
  wasm:"application/wasm",wgsl:"text/plain",png:"image/png",bemesh:"application/octet-stream",
  betex:"application/octet-stream",beaudio:"application/octet-stream"};
const server=createServer(async(req,res)=>{
  const file=req.url==="/"?"index.html":req.url.slice(1);
  const ext=/^[a-z0-9-]+\.([a-z]+)$/.exec(file)?.[1];
  if(!Object.hasOwn(mime,ext)) return res.writeHead(404).end();
  try {
    const data=await readFile(join(dir,file));
    res.writeHead(200,{"Content-Type":mime[ext],"Cache-Control":"no-store"}).end(data);
  } catch {res.writeHead(404).end();}
});
let evidence=join(qa,"webgpu-active");
try {await mkdir(evidence);}
catch(error) {
  if(error.code!=="EEXIST") throw error;
  evidence=await mkdtemp(evidence+"-");
}
const browser=await chromium.launch({channel:"msedge",headless:true});
try {
  await new Promise((ok,fail)=>server.once("error",fail).listen(0,"127.0.0.1",ok));
  const url="http://127.0.0.1:"+server.address().port+"/";
  async function run(enabled) {
    const page=await browser.newPage({viewport:{width,height},serviceWorkers:"block"});
    const errors=[];
    page.on("pageerror",e=>errors.push(String(e)));
    await page.addInitScript(observe);
    await page.route("**/*",route=>{
      const target=route.request().url();
      if(!target.startsWith(url)) return route.abort();
      if(enabled&&target===url) return route.fulfill({body:control,contentType:mime.html});
      if(enabled&&target===url+"base.bemesh") return route.fulfill({body:on,contentType:mime.bemesh});
      return route.continue();
    });
    await page.goto(url);
    await page.locator('canvas[data-state="playing"], canvas[data-state="failed"]').waitFor({timeout:15000});
    assert.equal(await page.locator("canvas").getAttribute("data-state"),"playing",await page.locator("output").innerText());
    const {info,raw,png}=await page.evaluate(()=>globalThis.firstFrame);
    assert.deepEqual(errors,[]);
    assert.equal(info.isFallbackAdapter,false,"hardware WebGPU required");
    assert.equal(info.width,width);assert.equal(info.height,height);
    assert.match(info.format,/^(bgra|rgba)8unorm$/);
    assert.equal(info.drawCount,1);
    assert.equal(info.drawVertices,(enabled?vertices:off.vertices).length/11);
    const data=Buffer.from(raw,"base64");
    assert.equal(data.length,width*height*4);
    await writeFile(join(evidence,enabled?"on.png":"off.png"),Buffer.from(png,"base64"));
    await page.close();
    return {data,report:{...info,scene:digest(enabled?on:base),rgba:digest(data)}};
  }
  const exported=await run(false),active=await run(true);
  let changed=0,orange=0,teal=0,outside=0,remainingOrange=0;
  for(let i=0;i<width*height;i++){
    const x=i%width,y=Math.floor(i/width),j=i*4;
    const a=active.data,b=exported.data;
    if(a.readUInt32LE(j)!==b.readUInt32LE(j)) {
      changed++;
      if(!inside(tip,x,y)) outside++;
      if(a[j]>100&&a[j]>a[j+1]*1.4&&a[j+1]>a[j+2]*1.4) orange++;
    }
    if(inside(tip,x,y)&&b[j]>100&&b[j]>b[j+1]*1.4&&b[j+1]>b[j+2]*1.4) remainingOrange++;
    if(inside(keep,x,y)&&b[j+1]>120&&b[j+2]>100&&b[j]<b[j+1]/2) teal++;
  }
  const result={edge:browser.version(),off:exported.report,on:active.report,tip,keep,
    changed,orange,teal,outside,remainingOrange};
  console.log(result);
  assert.equal(outside,0,"changed pixels beyond the disabled cube");
  assert(changed>500&&orange>=changed*0.98,"missing orange control");
  assert.equal(remainingOrange,0,"disabled branch still visible");
  assert(teal>500,"active sibling not visible");
  await writeFile(join(evidence,"report.json"),JSON.stringify(result,null,2)+"\n");
  console.log("PASS scene active WebGPU",evidence);
} finally {
  await browser.close();
  server.close();
}
