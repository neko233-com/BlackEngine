// GPU evidence from the unchanged Web exports made by test-post-volume.ps1.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {lstat,mkdtemp,readFile,writeFile} from "node:fs/promises";
import {createRequire} from "node:module";
import {basename,dirname,join,resolve} from "node:path";
import {fileURLToPath} from "node:url";
import {comparePost} from "./post-reference.mjs";

const {chromium}=createRequire(import.meta.url)("playwright-core");
const root=resolve(process.argv[2]??"");
assert.equal(dirname(root),fileURLToPath(new URL("../build/web",import.meta.url)));
assert.match(basename(root),/^post-[a-f0-9]{32}$/);
assert((await lstat(root)).isDirectory());
const proof=await mkdtemp(join(root,"proof-"));
console.log("WebGPU post captures:",proof);
const sha=data=>createHash("sha256").update(data).digest("hex");
const json=async file=>JSON.parse(await readFile(file,"utf8"));
const initial={width:960,height:540},resized={width:688,height:387};
const mime={mjs:"text/javascript",html:"text/html; charset=utf-8",wgsl:"text/plain",
  json:"application/json",wasm:"application/wasm",png:"image/png"};

// Pause the player's rAF loop and read its own swap texture immediately
// after each submission. No second simulation, shader or test draw.
function observe() {
  let render,device,context,passes,created=0;
  const targets=new Set();
  const request=window.requestAnimationFrame;
  window.requestAnimationFrame=function(callback) {
    if (callback.name!=="render") return request.call(this,callback);
    render=callback;
    window.readyForFrame=true;
    return 1;
  };
  const configure=GPUCanvasContext.prototype.configure;
  GPUCanvasContext.prototype.configure=function(options) {
    device=options.device;
    context=this;
    const usage=(options.usage??GPUTextureUsage.RENDER_ATTACHMENT)|GPUTextureUsage.COPY_SRC;
    return configure.call(this,{...options,usage});
  };
  const create=GPUDevice.prototype.createTexture;
  GPUDevice.prototype.createTexture=function(options) {
    const texture=create.call(this,options);
    if ((texture.usage&GPUTextureUsage.RENDER_ATTACHMENT) && !texture.format.startsWith("depth")) {
      created++;
      targets.add(texture);
    }
    return texture;
  };
  const destroy=GPUTexture.prototype.destroy;
  GPUTexture.prototype.destroy=function() {
    targets.delete(this);
    return destroy.call(this);
  };
  const begin=GPUCommandEncoder.prototype.beginRenderPass;
  GPUCommandEncoder.prototype.beginRenderPass=function(options) {
    passes.push([]);
    return begin.call(this,options);
  };
  const draw=GPURenderPassEncoder.prototype.draw;
  GPURenderPassEncoder.prototype.draw=function(vertices,count=1,...rest) {
    passes.at(-1).push([vertices,count]);
    return draw.call(this,vertices,count,...rest);
  };
  window.capture=async now=>{
    const canvas=document.querySelector("canvas");
    const next=render;
    render=undefined;
    passes=[];
    next(now);
    if (!render || canvas.dataset.state!=="playing") throw Error(document.querySelector("output").textContent);
    const texture=context.getCurrentTexture();
    const {width,height,format}=texture;
    const bytesPerRow=Math.ceil(width/64)*256;
    const buffer=device.createBuffer({size:bytesPerRow*height,usage:GPUBufferUsage.COPY_DST|GPUBufferUsage.MAP_READ});
    try {
      const encoder=device.createCommandEncoder();
      encoder.copyTextureToBuffer({texture},{buffer,bytesPerRow},[width,height]);
      device.queue.submit([encoder.finish()]);
      await buffer.mapAsync(GPUMapMode.READ);
      const data=new Uint8Array(buffer.getMappedRange()),rgba=new Uint8Array(width*height*4);
      for (let y=0;y<height;y++)
        rgba.set(data.subarray(y*bytesPerRow,y*bytesPerRow+4*width),y*4*width);
      if (format==="bgra8unorm") for (let i=0;i<rgba.length;i+=4) {
        const b=rgba[i]; rgba[i]=rgba[i+2]; rgba[i+2]=b;
      }
      const image=new OffscreenCanvas(width,height);
      image.getContext("2d").putImageData(new ImageData(new Uint8ClampedArray(rgba.buffer),width,height),0,0);
      const png=new Uint8Array(await (await image.convertToBlob()).arrayBuffer());
      return {width,height,format,passes,created,live:[...targets].map(t=>[t.width,t.height]),
        raw:rgba.toBase64(),png:png.toBase64()};
    } finally { buffer.destroy(); }
  };
  window.info=()=>{
    const {vendor,architecture,description,isFallbackAdapter}=device.adapterInfo;
    const {post,game,sprites}=document.querySelector("canvas").dataset;
    return {adapter:{vendor,architecture,description,isFallbackAdapter},
      post:post===undefined ? null : JSON.parse(post),game,sprites:sprites!==undefined};
  };
}

async function verify(browser,id,mode,baseline) {
  const dir=join(root,id,mode),enabled=mode==="enabled";
  for (const folder of [join(root,id),dir]) assert((await lstat(folder)).isDirectory());
  assert.equal(await json(join(dir,"updates.json")),null);
  const errors=[],frames=[];
  const page=await browser.newPage({viewport:initial,deviceScaleFactor:1,serviceWorkers:"block"});
  page.on("pageerror",error=>errors.push(error.message));
  page.on("console",msg=>{if (msg.type()==="error") errors.push(msg.text());});
  try {
    // Serve only regular package files through Playwright. No listener,
    // external requests, modified responses or networking dependencies.
    const url="http://127.0.0.1/";
    await page.route("**/*",async route=>{
      const req=route.request();
      if (!req.url().startsWith(url) || req.method()!=="GET") return route.abort();
      const name=req.url().slice(url.length)||"index.html";
      const ext=/^[a-z0-9_-]+\.([a-z]+)$/.exec(name)?.[1];
      if (!ext) return route.abort();
      const path=join(dir,name);
      if (!(await lstat(path).catch(()=>null))?.isFile()) return route.fulfill({status:404});
      return route.fulfill({path,contentType:mime[ext]??"application/octet-stream"});
    });
    await page.addInitScript(observe);
    await page.goto(url);
    await page.waitForFunction(()=>window.readyForFrame || document.querySelector("canvas").dataset.state==="failed",
      null,{polling:40,timeout:20000});
    assert.deepEqual(errors,[]);
    const info=await page.evaluate(()=>window.info());
    assert.equal(info.adapter.isFallbackAdapter,false,"Hardware WebGPU required");
    assert(info.adapter.vendor && !/swiftshader|software|llvmpipe|warp/i.test(JSON.stringify(info.adapter)));
    assert.equal(info.sprites,id==="demo2d");
    assert.equal(info.game,sha(await readFile(join(dir,"gameplay.wasm"))));
    assert.deepEqual(info.post,enabled ? await json(join(root,id,"enabled.json")) : null);
    for (const [tag,now,size] of [["initial",0,initial],["particles",134,initial],["resize",134,resized]]) {
      if (size===resized) {
        await page.setViewportSize(size);
        await page.waitForFunction(({width,height})=>{
          const canvas=document.querySelector("canvas");
          return canvas.width===width && canvas.height===height;
        },size,{polling:30,timeout:5000});
      }
      const {raw,png,...sample}=await page.evaluate(time=>window.capture(time),now);
      const {width,height,passes}=sample;
      assert.deepEqual({width,height},size);
      assert.match(sample.format,/^(rgba|bgra)8unorm$/);
      assert.equal(sample.created,enabled ? (size===resized ? 2 : 1) : 0);
      assert.deepEqual(sample.live,enabled ? [[width,height]] : []);
      assert.equal(passes.length,enabled ? 2 : 1);
      assert.equal(passes[0].length,now ? 2 : 1);
      const [vertices,count]=passes[0][0];
      assert(info.sprites ? vertices===6 && count>0 : vertices>1000 && count===1);
      if (now) assert(passes[0][1][0]===6 && passes[0][1][1]>0,"Missing particle draw");
      if (enabled) assert.deepEqual(passes[1],[[3,1]]);
      const data=Buffer.from(raw,"base64");
      assert.equal(data.length,width*height*4);
      const file=id+"-"+mode+"-"+tag+".png";
      await writeFile(join(proof,file),Buffer.from(png,"base64"));
      const row={tag,file,rgba:sha(data),...sample};
      if (mode==="missing") {
        baseline.set(tag,{data,draws:passes[0],adapter:info.adapter});
      } else {
        const ref=baseline.get(tag);
        assert.deepEqual(info.adapter,ref.adapter);
        assert.deepEqual(passes[0],ref.draws);
        if (!enabled) assert(data.equals(ref.data),"Disabled volume changed "+file);
        else {
          row.rgb=comparePost(ref.data,data,width,height,info.post);
          const {brightPixels,pixels,changedOver4}=row.rgb;
          assert(brightPixels>0 && brightPixels<pixels && changedOver4>pixels/4,"Insufficient post coverage");
        }
      }
      frames.push(row);
    }
    assert.notEqual(frames[0].rgba,frames[1].rgba);
    assert.deepEqual(errors,[]);
    console.log("PASS",id,mode,info.adapter.vendor,frames.length,"frames");
    return {id,mode,...info,frames};
  } catch (error) {
    console.error(id,mode,errors);
    throw error;
  } finally { await page.close(); }
}

const browser=await chromium.launch({channel:"msedge",headless:true,args:["--mute-audio"]});
try {
  const runs=[];
  for (const id of ["demo2d","demo3d"]) {
    const baseline=new Map();
    for (const mode of ["missing","disabled","enabled"]) runs.push(await verify(browser,id,mode,baseline));
  }
  const report={format:"be.web-post-test/1",edge:browser.version(),runs};
  await writeFile(join(proof,"report.json"),JSON.stringify(report,null,2)+"\n");
  console.log("Verified:",join(proof,"report.json"));
} finally { await browser.close(); }
