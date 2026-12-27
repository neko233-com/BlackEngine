// Deterministic WeChat API contract test. Execute our trusted host, the real
// packaged Wang VM and the real display module. The GL sink does not test pixels.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';
import {runInNewContext} from 'node:vm';
import {brotliDecompressSync} from 'node:zlib';
import {inspect} from '../display/package.mjs';

const dir=process.argv[2];
const pkg=inspect(dir);
assert.equal(pkg.sha256,process.argv[3]);
const read=(path,encoding)=>readFileSync(join(dir,path),encoding);
const index=JSON.parse(read('display.bin'));
const callbacks={}, frames=[], groups=[], errors=[], shaders=new Set();
let created=0,draws=0,asyncReads=0,loaded=false,linked=0,uploads=0,preferred=0;
const fences=new Set();
const gl={
  ARRAY_BUFFER:1,ELEMENT_ARRAY_BUFFER:2,VERTEX_SHADER:3,COMPILE_STATUS:4,LINK_STATUS:5,
  TIMEOUT_EXPIRED:6,ALREADY_SIGNALED:7,WAIT_FAILED:8,
  getExtension:()=>null,getShaderParameter:()=>true,getShaderInfoLog:()=>'',getAttribLocation:(_,name)=>name==='position'?0:-1,
  getProgramParameter:(p,k)=>k===5?true:0,
  linkProgram(){linked++;},
  fenceSync(){const f={};fences.add(f);assert.ok(fences.size<=2);return f;},
  clientWaitSync(f,flags,timeout){assert.ok(fences.has(f));assert.equal(flags|timeout,0);return gl.ALREADY_SIGNALED;},
  deleteSync(f){assert.ok(fences.delete(f));},flush(){},
  shaderSource:(shader,source)=>{assert.ok(source.startsWith('#version 300 es'));shaders.add(source);},
  bufferData(target,data){assert.ok(data.byteLength>0);uploads++;},
  drawElementsInstanced:(mode,n,type,offset,count)=>{assert.ok(n>0 && count>0);draws++;},
  drawArrays:()=>draws++,drawArraysInstanced:()=>draws++
};
for(const name of ['createProgram','createBuffer','createShader','createTexture','createVertexArray']) gl[name]=()=>({});
for(const name of ('compileShader attachShader deleteShader bindAttribLocation useProgram bindBuffer '+
  'bindTexture texParameteri texParameterf pixelStorei texImage2D texImage3D generateMipmap deleteTexture '+
  'deleteBuffer disable depthMask clearColor clear viewport scissor enable depthFunc blendFuncSeparate '+
  'bindVertexArray deleteVertexArray vertexAttribPointer vertexAttrib4f enableVertexAttribArray vertexAttribDivisor').split(' ')) gl[name]=()=>{};
const ctx={measureText:text=>({width:24*text.length}),clearRect(){},fillText(){},
  getImageData:(x,y,w,h)=>({data:new Uint8ClampedArray(w*h*4)})};
const wx={
  createCanvas(){const type=++created===1?'webgl2':'2d';return {getContext(k){assert.equal(k,type);return k==='2d'?ctx:gl;}};},
  getSystemInfoSync:()=>({windowWidth:390,windowHeight:844,pixelRatio:3,language:'zh_CN'}),
  setPreferredFramesPerSecond(n){preferred=n;},
  getFileSystemManager:()=>({
    readFileSync:read,
    readCompressedFileSync:({filePath})=>brotliDecompressSync(read(filePath)),
    readCompressedFile({filePath,success}){asyncReads++;queueMicrotask(()=>success({data:brotliDecompressSync(read(filePath))}));}
  }),
  loadSubpackage({name,success}){groups.push(name);queueMicrotask(success);},
  createImage:()=>({width:512,height:512,set src(v){assert.ok(read(v).length);queueMicrotask(this.onload);}}),
  createInnerAudioContext:()=>({destroy(){},onError(){},onEnded(){},play(){},pause(){}}),
  showLoading(){},hideLoading(){loaded=true;},showModal({content}){errors.push(content);}
};
for(const key of ['TouchStart','TouchEnd','TouchMove','TouchCancel','Hide','Show','WindowResize']) {
  wx['on'+key]=fn=>{assert.equal(callbacks[key],undefined);callbacks[key]=fn;};
}
const wasm={instantiate:(path,imports)=>WebAssembly.instantiate(read(path),imports)};
const scope={wx,WXWebAssembly:wasm,setTimeout,clearTimeout,requestAnimationFrame:fn=>frames.push(fn),
  console:{info(){},error:e=>errors.push(String(e))}};
runInNewContext(read('game.js','utf8'),scope);
const deadline=Date.now()+15000;
while(!loaded && Date.now()<deadline) await new Promise(resolve=>setTimeout(resolve,5));
assert.deepEqual(errors,[]);
assert.ok(loaded && draws>0);
assert.equal(preferred,60);
const bootUploads=uploads;
if(index.profile.subpackages.prefetch) assert.equal(linked,Object.keys(index.shaders).length/2);
assert.deepEqual(groups,index.groups);
let now=1;
async function step(){
  assert.equal(frames.length,1);
  frames.shift()(now+=1000/60);
  await new Promise(resolve=>setImmediate(resolve));
  assert.deepEqual(errors,[]);
}
for(let i=0;i<40;++i) await step();
if(index.profile.subpackages.prefetch) {
  assert.ok(asyncReads>0);
  assert.ok(shaders.size>=2);
  assert.equal(uploads,bootUploads);
}
// An overloaded GPU must not advance Wang or enqueue another draw. Resume
// the same callback once a fence signals, with one future callback at most.
const wait=gl.clientWaitSync, before=draws, timers=[];
gl.clientWaitSync=()=>gl.TIMEOUT_EXPIRED;
scope.setTimeout=fn=>timers.push(fn);
await step();
assert.equal(draws,before);
assert.equal(frames.length,0);
assert.equal(timers.length,1);
gl.clientWaitSync=wait;
scope.setTimeout=setTimeout;
timers.shift()();
assert.ok(draws>before);
assert.equal(frames.length,1);
callbacks.Hide();
assert.equal(fences.size,0);
await step();
assert.equal(frames.length,0);
callbacks.Show();callbacks.Show();
await step();
callbacks.WindowResize({windowWidth:390,windowHeight:844});
assert.equal(frames.length,1);
// Exercise decoded and fallback clips together, including repeated updates
// to one loop, overlapping effects and release on hide.
let reads=0,started=0,stopped=0,fallback=0,destroyed=0;
const nodes=[];
const context={
  destination:{},
  decodeAudioData(data,ok,fail){if(data==='effect') fail();else ok(data);},
  createGain(){return {gain:{},connect(){},disconnect(){}};},
  createBufferSource(){
    const source={playbackRate:{},connect(){},disconnect(){},start(){started++;},stop(){stopped++;}};
    nodes.push(source);
    return source;
  }
};
const mixer=scope.createMixer({
  createWebAudioContext:()=>context,
  createInnerAudioContext:()=>({onError(){},onEnded(){},play(){fallback++;},destroy(){destroyed++;}})
},{readFileSync(url){reads++;return url;}},['engine','effect']);
await mixer.prepare();
assert.equal(started+fallback,0);
mixer.play(1,.5,true,1,1);
mixer.play(1,.25,true,1,1.5);
assert.equal(nodes[0].playbackRate.value,1.5);
assert.equal(started,1);
mixer.play(2,.8,false,0,1);
mixer.play(1,.8,false,0,1);
nodes[1].onended();
mixer.play(0,0,true,1,1);
mixer.stop();
assert.deepEqual([reads,started,stopped,fallback,destroyed],[2,2,1,1,1]);
console.log('WeChat host contract OK,',groups.length,'packages,',asyncReads,'asynchronous reads,',draws,'draws');
