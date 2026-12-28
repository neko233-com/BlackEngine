// Run only against fresh, trusted Demo2D gameplay exports. This is an ABI
// and host check, not proof of an official IDE build or of device support.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {createHash} from 'node:crypto';
import vm from 'node:vm';
import {platform} from './host.mjs';

const args=process.argv.slice(2);
const allowWasm=args.includes("--allow-wasm");
const [root,target,option,output]=args.filter(a=>a!=="--allow-wasm");
const gl=option==='--webgl2' && target==='wechat';
if (process.argv.length>(gl?(allowWasm?7:6):(allowWasm?6:5)) || !root || !['wechat','douyin'].includes(target) || (option && !gl && option!=='--webgpu' && option!=='--arcade'))
  throw Error('Usage: node minigame/tests/verify-package.mjs <package> <wechat|douyin> [--webgpu|--arcade|--webgl2 [first.png]]');
const sha=bytes=>createHash('sha256').update(bytes).digest('hex');
const dir=resolve(root);
function load(file) {
  assert(/^(?:game(?:play)?\.js|runtime\.js|sha256\.js|asset-manager\.js|asset-bundle\.js|webgpu\.js|webgl2\.js|post\.js|backend_policy\.js|metal\.js|assets\/(?:sprites\.(?:png|bin)|[0-9]+\.wav)|pkg[1-9][0-9]?\/assets\/[0-9]+\.wav)$/.test(file),file);
  return readFileSync(join(dir,file));
}
const wx=target==='wechat';
const host=platform({load,wx});
const logs=[];
// Keep application diagnostics out of the verifier's JSON stdout.
const counts={debug:0,info:0,warn:0};
const context=vm.createContext({
  [wx?'wx':'tt']:host.api,GameGlobal:{},...host.clock,
  console:{log(){counts.info++;},debug(){counts.debug++;},info(){counts.info++;},warn(){counts.warn++;},error:(...args)=>logs.push(args.join(' '))},
  setTimeout,clearTimeout,performance:{now:()=>performance.now()}
},{codeGeneration:{strings:false,wasm:allowWasm}});
vm.runInContext(allowWasm?'globalThis.WebAssembly=WebAssembly;':'globalThis.WebAssembly=undefined;',context);
const cache=new Map();

function localRequire(name) {
  assert(/^\.\/(?:game(?:play)?|runtime|sha256|asset-manager|asset-bundle|webgpu|webgl2|post|backend_policy|metal)\.js$/.test(name),'unexpected require: '+name);
  if (cache.has(name)) return cache.get(name).exports;
  const mod={exports:{}};
  cache.set(name,mod);
  const source=load(name.slice(2)).toString('utf8');
  const run=vm.runInContext('(function(module,exports,require){\n'+source+'\n})',context,{filename:name});
  run(mod,mod.exports,localRequire);
  return mod.exports;
}

const config=JSON.parse(load('game.js').toString('utf8').match(/^const config=(.+);$/m)[1]);
const {post}=config;
localRequire('./game.js');
const waitStart=Date.now();
while(!context.GameGlobal.BlackEngine && !logs.length && Date.now()-waitStart<10000)
  await new Promise(resolve=>setTimeout(resolve,10));
assert.deepEqual(logs,[]);
const app=context.GameGlobal.BlackEngine;
assert(app,'package did not start');
const step=ms=>{
  host.pump(ms);
  const state=app.stats();
  const {left,top,vw,vh}=state.viewport;
  assert.equal(state.backend,'webgpu');
  assert.equal(state.gpu.source,'api.gpu');
  assert.equal(state.gpu.draws,host.draws.length);
  assert.equal(state.gpu.postDraws,host.postDraws.length);
  assert.equal(state.gpu.postDraws,post?.enabled ? state.gpu.draws : 0);
  assert.equal(state.gpu.uploads,host.uploads.length);
  assert.equal(state.gpu.lost,false);
  assert.equal(host.draws.at(-1),state.sprites);
  assert.deepEqual(host.viewports.at(-1),[left,top,vw,vh]);
  assert.equal(host.uploads.at(-1).byteLength,state.sprites*32);
  return state;
};
const hit=(phase,u,v,view)=>host.touch(phase,view.x+u*view.width,view.y+v*view.height);
let report;
try {
  const start=step(0);
  assert.deepEqual(host.contexts,['webgpu']);
  assert.equal(start.pose[4],64);
  assert(start.sprites>50 && start.sprites<=1024);
  const first=host.uploads[0];
  assert.deepEqual(Array.from(new Float32Array(first.buffer,first.byteOffset,4)),[.5,.5,1,1]);
  hit('Start',.3,.4,start.viewport);hit('Move',.6,.4,start.viewport);
  const moved=step(1000);
  assert(moved.pose[4]>64 && moved.pose[0]>0 && moved.pose[0]<=32);
  assert.equal(moved.buttons,2);
  assert.notEqual(sha(host.uploads[0]),sha(host.uploads.at(-1)));
  host.emit('Hide');host.stopped();host.emit('Show');
  const resume=step(30000);
  assert.equal(resume.buttons,0);assert.deepEqual(resume.pose,moved.pose);
  host.resize(480,850);
  const view=app.stats().viewport;
  assert.equal(view.bw,960);assert.equal(view.bh,1700);
  hit('Start',.95,.05,view);hit('End',.95,.05,view);
  const reset=step(30017);
  assert.equal(reset.buttons,128);assert.deepEqual(reset.pose,start.pose);
  assert.deepEqual(host.played,[config.audio['2']]);
  assert.equal(reset.audio.errors,0);
  assert.equal(step(30034).buttons,0);
  report={target,host:'simulated',backend:start.backend,gameplay:sha(load('gameplay.js')),atlas:sha(load('assets/sprites.png')),
    ticks:moved.pose[0],x:[start.pose[4],moved.pose[4],resume.pose[4],reset.pose[4]],
    sprites:[start.sprites,moved.sprites],audio:host.played};
  if (option==='--arcade') {
    let now=30034;
    const advance=(ms=134)=>step(now+=ms);
    report.cards=[];
    // Replay each choice from the same session reset. No direct state writes:
    // the only input is a platform touch expressed in the fitted viewport.
    for(let slot=0;slot<3;slot++){
      hit('Start',.95,.05,view);hit('End',.95,.05,view);
      let state=advance(17);
      assert.equal(state.pose[0],0);
      for(let frame=0;frame<400 && !state.pose[2];frame++) state=advance();
      assert.equal(state.pose[2],1,'upgrade was not reached');
      assert.deepEqual(Array.from(state.pose.slice(15,19)),[3,7,8,9]);
      assert.deepEqual(advance().pose,state.pose,'card screen did not pause');
      const u=(slot+.5)/3;
      hit('Start',u,.5,view);hit('End',u,.5,view);
      const picked=advance(17);
      assert.equal(picked.buttons,16<<slot);
      assert.equal(picked.pose[2],0);
      const next=advance();
      assert(next.pose[0]>state.pose[0]);
      report.cards.push({tick:state.pose[0],buttons:picked.buttons,batch:sha(host.uploads.at(-1))});
    }
    assert.equal(new Set(report.cards.map(x=>x.batch)).size,3,'identical weapon feedback');
  }
  report.draws=host.draws.length;
  report.postDraws=host.postDraws.length;
} finally { app.close();host.clean(); }
assert.deepEqual(logs,[]);

if (option==='--webgpu') {
  const {verifyWebGPU}=await import('./gpu-replay.mjs');
  report.webgpu=await verifyWebGPU(load,report);
}
if (gl) {
  const {verifyWebGL2}=await import('./gpu-replay.mjs');
  report.webgl2=await verifyWebGL2(load,report,output);
}
report.logCounts=counts;
console.log(JSON.stringify(report));
