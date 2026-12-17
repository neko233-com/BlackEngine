// Run against component_ui.ps1, move_ui.ps1 or material_ui.ps1 with -Players.
// Observe the real player's first submission without modifying its export,
// clock, inputs, scene bytes, shaders or draw calls.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {createServer} from "node:http";
import {readFile,writeFile} from "node:fs/promises";
import {createRequire} from "node:module";
import {join,resolve} from "node:path";

const {chromium}=createRequire(import.meta.url)("playwright-core");
const move=process.argv[3]==="--move";
const material=process.argv[3]==="--material";
assert(process.argv[2] && process.argv.length===(move||material?4:3),
  "node tests/component_web.mjs <evidence directory> [--move|--material]");
const out=resolve(process.argv[2]), dir=join(out,"players/web");
const fixture=material?"material":move?"move":"component";
const project=join(out,material?"材质 QA":move?"移动 QA":"组件 QA");
assert.equal(await readFile(join(project,".editor-disposable"),"utf8"),fixture+"-ui");
const hash=bytes=>createHash("sha256").update(bytes).digest("hex");
const exported=await readFile(join(dir,"base.bemesh"));
const reference=material?exported:await readFile(join(out,"world.bemesh"));
const width=1280,height=720,triangles=material?21678:move?21702:21708;
assert.equal(reference.length,21*4+triangles*3*44);
if(!material) assert(reference.equals(exported),"BE2 differs from flattened reference");
const vertexHash=hash(reference.subarray(21*4));
const texture=material?await materialFixture():null;

async function materialFixture(){
  const report=JSON.parse(await readFile(join(out,"players.json"),"utf8"));
  const bytes=await readFile(join(dir,"base.betex"));
  for(const [proof,format,data] of [[report.mesh,"BE2",reference],[report.texture,"BTX2",bytes]]){
    assert.equal(proof.format,format);assert.equal(proof.copies,4);
    assert.equal(proof.sha256.toLowerCase(),hash(data),format+" differs from verified exports");
  }
  const deck=JSON.parse(await readFile(join(project,"assets/main.scene"),"utf8")).nodes[0];
  assert.deepEqual([deck.id,deck.rgb,deck.layer,deck.tint,deck.spin],[0,"1E3D60",1,true,true]);
  assert.equal(report.tint,"FF6247");
  for(let i=0;i<36;i++){
    const offset=84+i*44;
    assert.equal(reference.readFloatLE(offset+24),0xff6247,"deck must use group color");
    assert.equal(reference.readFloatLE(offset+40),1,"expected layer 1 + spin + tint");
  }
  assert.equal(bytes.toString("ascii",0,4),"BTX2");
  assert.deepEqual([bytes.readUInt16LE(4),bytes.readUInt16LE(6),bytes.readUInt32LE(8)],[8,8,2]);
  const {rows,palette}=JSON.parse(await readFile(join(project,"assets/player.texture.json"),"utf8"));
  const plane=Buffer.from([...rows.join("")].map(k=>palette[k]).join(""),"hex");
  assert.deepEqual(bytes.subarray(12,12+8*8*4),plane,"wrong first texture plane");
  return plane;
}

// Add COPY_SRC to the vertex buffer and swap chain, then append copies
// after the exact draw. Hash the actual bound VBO, not the JS upload.
function observe(material) {
  let device,surface,bound,mesh,angle;
  const draws=[];
  const canvas=GPUCanvasContext.prototype,pass=GPURenderPassEncoder.prototype;
  const {configure,getCurrentTexture}=canvas;
  const {createBuffer}=GPUDevice.prototype;
  const {setVertexBuffer,draw}=pass;
  const {submit,writeBuffer}=GPUQueue.prototype;
  if(material) GPUQueue.prototype.writeBuffer=function(buffer,offset,data,...rest){
    // Read the player's actual camera uniform; never set the clock or input.
    if((buffer.usage & GPUBufferUsage.UNIFORM) && data instanceof Float32Array && data.length===96)
      angle=data[22];
    return writeBuffer.call(this,buffer,offset,data,...rest);
  };
  canvas.configure=function(options){
    device=options.device;
    configure.call(this,{...options,usage:GPUTextureUsage.RENDER_ATTACHMENT|GPUTextureUsage.COPY_SRC});
  };
  canvas.getCurrentTexture=function(){return surface=getCurrentTexture.call(this);};
  GPUDevice.prototype.createBuffer=function(options){
    if(options.usage & GPUBufferUsage.VERTEX) options={...options,usage:options.usage|GPUBufferUsage.COPY_SRC};
    return createBuffer.call(this,options);
  };
  pass.setVertexBuffer=function(slot,buffer,...args){
    if(slot===0) bound=buffer;
    setVertexBuffer.call(this,slot,buffer,...args);
  };
  pass.draw=function(n,...args){
    const spun=material && !globalThis.spunFrame && angle>=0.15 && angle<1.24;
    if(!globalThis.firstFrame || spun){mesh=bound;draws.push(n);}
    draw.call(this,n,...args);
  };
  GPUQueue.prototype.submit=function(commands){
    if(!surface || !mesh) return submit.call(this,commands);
    const {width,height,format}=surface;
    const {vendor,architecture,isFallbackAdapter}=device.adapterInfo;
    const staging=size=>device.createBuffer({size,usage:GPUBufferUsage.MAP_READ|GPUBufferUsage.COPY_DST});
    const bytesPerRow=width*4; // 1280 pixels, aligned to 256 bytes
    const pixels=staging(bytesPerRow*height),vertices=staging(mesh.size);
    const encoder=device.createCommandEncoder();
    encoder.copyTextureToBuffer({texture:surface},{buffer:pixels,bytesPerRow},[width,height]);
    encoder.copyBufferToBuffer(mesh,0,vertices,0,mesh.size);
    submit.call(this,[...commands,encoder.finish()]);
    mesh=undefined;
    const key=globalThis.firstFrame?"spunFrame":"firstFrame";
    const frame={draws:draws.splice(0),...(material?{angle}:{})};
    globalThis[key]=Promise.all([pixels,vertices].map(b=>b.mapAsync(GPUMapMode.READ))).then(async()=>{
      const digest=await crypto.subtle.digest("SHA-256",vertices.getMappedRange());
      const rgba=new Uint8Array(pixels.getMappedRange()).slice();
      if(format==="bgra8unorm") for(let i=0;i<rgba.length;i+=4){
        const b=rgba[i];rgba[i]=rgba[i+2];rgba[i+2]=b;
      }
      if(material){
        const image=new OffscreenCanvas(width,height);
        image.getContext("2d").putImageData(new ImageData(new Uint8ClampedArray(rgba.buffer),width,height),0,0);
        frame.png=new Uint8Array(await (await image.convertToBlob()).arrayBuffer()).toBase64();
      }
      return {gpu:{vendor,architecture,isFallbackAdapter},width,height,format,...frame,
        vertexHash:new Uint8Array(digest).toHex(),rgba:rgba.toBase64()};
    }).finally(()=>{pixels.destroy();vertices.destroy();});
  };
}

// Intersect pixel centers with the deck (y=0). Demo3D starts with a fixed
// camera and no orbit input. Stay between the grid seams, clear of actors.
// Undo the observed spin, then bilinearly sample the authored RGBA palette.
function verifyDeck(pixels,angle,initial){
  const vp=i=>reference.readFloatLE(i*4);
  const light=Math.min(1,vp(20)+Math.max(0,-vp(17))*vp(19));
  const s=Math.sin(angle),c=Math.cos(angle);
  const tint=[255,98,71];
  const read=(i,j,k)=>texture[((j&7)*8+(i&7))*4+k];
  const mix=(a,b,t)=>a+(b-a)*t;
  let samples=0,changed=0,maxError=0;
  for(let y=height/2;y<height;y++){
    const ny=(height-2*y-1)/height;
    const z=(vp(13)-ny*vp(15))/(ny*vp(11)-vp(9));
    if(z<2.05 || z>2.95) continue;
    for(let x=width/2;x<width;x++){
      const nx=(2*x+1-width)/height;
      const worldX=(nx*(vp(11)*z+vp(15))-vp(8)*z-vp(12))/vp(0);
      if(worldX<0.05 || worldX>0.95) continue;
      const u=(c*worldX-s*z)*8-0.5,v=(s*worldX+c*z)*8-0.5;
      const i=Math.floor(u),j=Math.floor(v);
      const sample=k=>mix(
        mix(read(i,j,k),read(i+1,j,k),u-i),
        mix(read(i,j+1,k),read(i+1,j+1,k),u-i),v-j)/255;
      const expected=tint.map((channel,k)=>Math.round(light*channel*mix(1,sample(k),sample(3))));
      const offset=4*(y*width+x);
      const error=Math.max(...expected.map((n,k)=>Math.abs(n-pixels[offset+k])));
      assert(error<=3,"deck pixel "+[x,y]+" expected "+expected+" got "+[...pixels.subarray(offset,offset+3)]);
      maxError=Math.max(maxError,error);
      if(initial && expected.some((_,k)=>Math.abs(initial[offset+k]-pixels[offset+k])>12)) changed++;
      samples++;
    }
  }
  assert(samples>1000,"insufficient visible deck samples");
  if(initial) assert(changed>samples/4,"no visible deck rotation");
  return {name:"deck",angle,samples,changed,maxError,frameHash:hash(pixels)};
}

// Component and movement fixtures are stationary and untextured. Check each
// world pivot, Y extent and color, then predict the lit color and position
// of an interior point of a visible face in the actual first render.
function verifyObject(rgba,name,first,count,pivot,yRange,face,color="FF9C63") {
  const packed=parseInt(color,16);
  const vp=i=>reference.readFloatLE(i*4);
  const v=(index,slot)=>vp(21+11*index+slot);
  const ys=[];
  for(let i=first;i<first+count;i++){
    assert.equal(v(i,6),packed,name+" RGB");
    assert.deepEqual([v(i,7),v(i,8),v(i,9)],pivot,name+" world pivot");
    assert.equal(v(i,10),0,name+" material flags");
    // Both moved cubes have half-unit sides after parent scaling, and
    // yaw is a multiple of 90 degrees, so corners stay axis-aligned.
    if(move) for(let j=0;j<3;j++)
      assert.equal(Math.abs(v(i,j)-pivot[j]),0.25,name+" corner "+i+" axis "+j);
    ys.push(v(i,1));
  }
  assert.deepEqual([Math.min(...ys),Math.max(...ys)],yRange);
  const normal=[3,4,5].map(slot=>v(face,slot));
  const diffuse=Math.max(0,-normal.reduce((sum,n,i)=>sum+n*vp(16+i),0));
  const light=Math.min(1,vp(20)+diffuse*vp(19));
  const expected=[...Buffer.from(color,"hex")].map(c=>Math.round(light*c));
  const center=[0,1,2].map(slot=>(v(face,slot)+v(face+1,slot)+v(face+2,slot))/3);
  const clip=i=>center.reduce((sum,c,j)=>sum+vp(i+4*j)*c,vp(i+12));
  assert(clip(3)>0);
  const x=Math.floor(width/2+height/2*clip(0)/clip(3));
  const y=Math.floor(height/2-height/2*clip(1)/clip(3));
  for(let dy=-1;dy<=1;dy++) for(let dx=-1;dx<=1;dx++){
    const offset=4*((y+dy)*width+x+dx);
    const rgb=[...rgba.subarray(offset,offset+3)];
    assert(expected.every((c,i)=>Math.abs(c-rgb[i])<=1),
      name+" lit pixel "+[x+dx,y+dy]+" expected "+expected+" got "+rgb);
  }
  const offset=4*(y*width+x);
  return {name,first,count,pivot,yRange,color,x,y,expected,rgb:[...rgba.subarray(offset,offset+3)]};
}

const mime={html:"text/html; charset=utf-8",mjs:"text/javascript",json:"application/json",
  wasm:"application/wasm",wgsl:"text/plain",png:"image/png",bemesh:"application/octet-stream",
  betex:"application/octet-stream",beaudio:"application/octet-stream"};
const server=createServer(async(req,res)=>{
  const file=req.url==="/"?"index.html":req.url.slice(1);
  const ext=/^[a-z0-9-]+\.([a-z]+)$/.exec(file)?.[1];
  if(!Object.hasOwn(mime,ext)) return res.writeHead(404).end();
  try {
    const bytes=await readFile(join(dir,file));
    res.writeHead(200,{"Content-Type":mime[ext],"Cache-Control":"no-store"}).end(bytes);
  } catch {res.writeHead(404).end();}
});
const browser=await chromium.launch({channel:"msedge",headless:true});
try {
  await new Promise((ok,fail)=>server.once("error",fail).listen(0,"127.0.0.1",ok));
  const url="http://127.0.0.1:"+server.address().port+"/";
  const page=await browser.newPage({viewport:{width,height},serviceWorkers:"block"});
  const errors=[];
  page.on("pageerror",e=>errors.push(String(e)));
  await page.route("**/*",r=>r.request().url().startsWith(url)?r.continue():r.abort());
  await page.addInitScript(observe,material);
  await page.goto(url);
  const canvas=page.locator("canvas");
  await page.locator('canvas[data-state="playing"], canvas[data-state="failed"]').waitFor({timeout:15000});
  assert.equal(await canvas.getAttribute("data-state"),"playing",await page.locator("output").innerText());
  assert.equal(await canvas.getAttribute("data-triangles"),String(triangles));
  assert.equal(await canvas.getAttribute("data-base-scene"),hash(reference));
  const {rgba,png,...frame}=await page.evaluate(()=>globalThis.firstFrame);
  assert.equal(frame.gpu.isFallbackAdapter,false,"hardware WebGPU required");
  assert.doesNotMatch(frame.gpu.vendor+" "+frame.gpu.architecture,/swiftshader|llvmpipe|software|warp/i);
  assert.equal(frame.width,width);assert.equal(frame.height,height);
  assert.match(frame.format,/^(bgra|rgba)8unorm$/);
  assert.deepEqual(frame.draws,[triangles*3]);
  assert.equal(frame.vertexHash,vertexHash,"draw VBO differs from verified geometry");
  const pixels=Buffer.from(rgba,"base64");
  assert.equal(pixels.length,width*height*4);
  const objects=material?[verifyDeck(pixels,frame.angle)]:move?[
    verifyObject(pixels,"Follower",0,36,[-2,1.75,1.25],[1.5,2],24),
    verifyObject(pixels,"Active",36,36,[1,1.75,1.25],[1.5,2],60,"89A5FC"),
  ]:[
    verifyObject(pixels,"Sample",0,36,[-2,1,0],[0.75,1.25],24),
    verifyObject(pixels,"Receiver",36,36,[2,2,0],[1.5,2.5],60),
    verifyObject(pixels,"Accent",72,18,[1,1.5,0],[1.25,1.75],78),
  ];
  if(material){
    assert.equal(frame.angle,0);
    await writeFile(join(out,"material-first.png"),Buffer.from(png,"base64"));
    await page.waitForFunction(()=>!!globalThis.spunFrame,null,{timeout:10000});
    const spun=await page.evaluate(()=>globalThis.spunFrame);
    assert.deepEqual(spun.gpu,frame.gpu);
    assert.deepEqual(spun.draws,frame.draws);
    assert.equal(spun.vertexHash,vertexHash);
    assert.equal(spun.width,width);assert.equal(spun.height,height);
    const rotated=Buffer.from(spun.rgba,"base64");
    assert.equal(rotated.length,pixels.length);
    await writeFile(join(out,"material-spin.png"),Buffer.from(spun.png,"base64"));
    objects.push(verifyDeck(rotated,spun.angle,pixels));
  }
  await page.screenshot({path:join(out,fixture+"-web.png")});
  assert.equal(await canvas.getAttribute("data-state"),"playing");
  assert.deepEqual(errors,[]);
  const report={edge:browser.version(),...frame,triangles,meshHash:hash(reference),firstFrameHash:hash(pixels),objects};
  await writeFile(join(out,fixture+"-web.json"),JSON.stringify(report,null,2)+"\n");
  console.log(JSON.stringify(report));
} finally {
  await browser.close();
  server.close();
}
