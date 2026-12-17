// Offline WebGL2 readback. No server or GPU platform inference. Optional argv[2]
// is a fresh evidence directory for real canvas PNGs from software Chromium.
import assert from "node:assert/strict";
import {createRequire} from "node:module";
import {readFile,mkdir,writeFile} from "node:fs/promises";
import {join} from "node:path";
import {comparePost} from "./post-reference.mjs";
import {createWebGL2} from "./webgl2.mjs";

assert.throws(()=>createWebGL2({getContext:()=>null},false,()=>{}),/unavailable/);
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_CORE||"playwright-core");
const source=await readFile(new URL("./webgl2.mjs",import.meta.url),"utf8");
const volume={format:"be.post/1",enabled:true,tonemap:true,contrast:300,brightness:15,
  bloom_threshold:30,bloom_strength:91,saturation:190,vignette_strength:170,vignette_radius:50};
const output=process.argv[2];
if (output) await mkdir(output);
const browser=await chromium.launch({headless:true,args:["--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader"]});
try {
  const page=await browser.newPage({offline:true});
  const result=await page.evaluate(async ({source,volume})=>{
    const url=URL.createObjectURL(new Blob([source],{type:"text/javascript"}));
    const {createWebGL2}=await import(url);
    URL.revokeObjectURL(url);
    const width=64,height=48;
    const errors=[];
    const frames=[];
    for (const sprites of [true,false]) for (const post of [null,volume]) {
      const canvas=document.createElement("canvas");
      canvas.width=width;canvas.height=height;
      const renderer=createWebGL2(canvas,sprites,e=>errors.push(e.message),post);
      const gl=canvas.getContext("webgl2");
      const read=(x=0,y=0,w=1,h=1)=>{
        const data=new Uint8Array(w*h*4);
        gl.readPixels(x,y,w,h,gl.RGBA,gl.UNSIGNED_BYTE,data);
        const err=gl.getError();
        if (err!==gl.NO_ERROR) throw Error("GL error "+err);
        return [...data];
      };
      const check=(x,y,want)=>{
        const pixel=read(x,y);
        if (want.some((v,i)=>Math.abs(v-pixel[i])>1))
          throw Error("Pixel "+x+","+y+" expected "+want+", observed "+pixel);
      };
      const uniforms=new Float32Array(96);
      uniforms[0]=uniforms[5]=uniforms[10]=uniforms[15]=uniforms[20]=uniforms[21]=uniforms[25]=1;
      uniforms[23]=-1;
      const input={width,height,uniforms};
      if (sprites) {
        const pixels=new Uint8Array(512*512*4);
        for(let y=0;y<32;y++) for(let x=0;x<32;x++) {
          pixels.set(x<16?[255,0,0,255]:[0,255,0,255],4*(512*y+x));
          pixels.set([0,0,255,255],4*(512*y+x+32));
        }
        input.detail=renderer.uploadTexture({width:512,height:512,layers:1,pixels});
        input.batch=Float32Array.from([0,0,0,0,0,0,0,0, .5,.5,-1,1,0,0xffffff,1,0, .5,.5,.5,.5,1,0xffffff,.5,0]);
        input.start=8;input.count=2;
        renderer.draw(input);
        input.batch=null;
        renderer.draw(input);
        if (!post) {
          check(2,3,[0,255,0]);
          check(60,3,[255,0,0]);
          check(26,24,[0,127,128]);
          check(38,24,[127,0,128]);
        }
      } else {
        const data=[];
        for(const [color,flags,z] of [[0xffffff,1288,-.25],[0xff0000,0,.25]]) {
          for(const [x,y] of [[-1,-1],[1,-1],[0,1]]) data.push(x,y,z,0,0,1,color,0,0,0,flags);
        }
        input.vbo=renderer.upload(Float32Array.from(data));
        input.detail=renderer.uploadTexture({width:1,height:1,layers:2,pixels:Uint8Array.of(255,0,0,255,0,255,0,255)});
        uniforms[35]=100;
        renderer.draw(input);
        if (!post) check(32,24,[255,0,0]);
        uniforms[35]=0;
        renderer.draw(input);
        if (!post) {
          check(32,24,[0,255,0]);
          check(0,46,[21,33,56]);
        }
      }
      const rgba=read(0,0,width,height);
      frames.push({sprites,post:!!post,rgba,png:canvas.toDataURL()});
      input.particles={mode:sprites?2:1,count:1,draw:()=>Float32Array.of(0,0,.5,1,.5,.5,0x0000ff,1)};
      renderer.draw(input);
      if (!post) check(32,24,sprites?[0,0,254]:[0,255,0]);
      input.particles.mode=2;
      renderer.draw(input);
      if (!post) check(32,24,[0,0,254]);
      canvas.width=90;canvas.height=63;
      input.view={left:11,top:5,vw:64,vh:48};
      input.particles=null;
      renderer.draw(input);
      check(2,31,[0,0,0]);
      check(43,34,rgba.slice((24*64+32)*4,(24*64+32)*4+3));
      input.detail.texture.destroy();
      input.vbo?.destroy();
      renderer.destroy();renderer.destroy();
      let rejected=false;
      try {renderer.draw(input);} catch { rejected=true; }
      if (!rejected) throw Error("Renderer used after destruction");
    }
    return {frames,errors,width,height};
  },{source,volume});
  const {frames,errors,width,height}=result;
  assert.deepEqual(errors,[]);
  const checks=[];
  for(let i=0;i<frames.length;i+=2){
    const stats=comparePost(frames[i].rgba,frames[i+1].rgba,width,height,volume);
    assert.ok(stats.changedOver4>200);
    checks.push(stats.maxChannel);
  }
  if (output) for(const frame of frames) {
    const name=(frame.sprites?"sprites":"mesh")+(frame.post?"-post":"")+".png";
    await writeFile(join(output,name),Buffer.from(frame.png.split(",")[1],"base64"),{flag:"wx"});
  }
  console.log(JSON.stringify({ok:true,renderer:"SwiftShader",frames:frames.length,postMaxError:checks,output}));
} finally {
  await browser.close();
}
