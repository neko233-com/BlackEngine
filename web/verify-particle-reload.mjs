// Local trusted builds only. The three release checks run in separate Node
// processes so module caching cannot masquerade as a successful repack.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFile,readdir,writeFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {resolve} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {observe} from './verify-clock.mjs';
import {installAudioProbe} from './verify-audio.mjs';
import {serve} from './serve-reload.mjs';
import {bakedGeometry} from './geometry.mjs';

const [id,variant]=process.argv.slice(2);
assert.match(id,/^pfx-[0-9a-f]{12}$/);
const root=fileURLToPath(new URL('../build/web/',import.meta.url));
const dir=resolve(root,id);
const record=(name,value)=>writeFile(resolve(dir,name+'.json'),JSON.stringify(value,null,2));
const digest=data=>createHash('sha256').update(data).digest('hex');

async function repack() {
  assert(['on','missing','restored'].includes(variant));
  const site=resolve(dir,'site'), enabled=variant!=='missing';
  const files=await readdir(site);
  assert.equal(files.includes('particles.mjs'),enabled);
  assert(!files.includes('game-host.mjs'));
  if (enabled) {
    const bytes=await readFile(resolve(site,'particles.mjs'));
    assert.equal(digest(bytes),digest(await readFile(new URL('./particles.mjs',import.meta.url))));
  }
  const wasmBinary=await readFile(resolve(site,'gameplay.wasm'));
  const {default:load}=await import(pathToFileURL(resolve(site,'gameplay.mjs')));
  const module=await load({wasmBinary});
  module._BEGameInit();
  const exports=Object.keys(module).filter(k=>k.startsWith('_BEParticles')).sort();
  const expected=['Advance','Candidate','Create','Destroy','Draw','Hash','Mode','Space','Tick'].map(k=>'_BEParticles'+k);
  assert.deepEqual(exports,enabled?expected:[]);
  for (const key of exports) assert.equal(typeof module[key],'function');
  if (enabled) assert.equal(module._BEParticlesMode(),1);
  const {createGame}=await import(pathToFileURL(resolve(site,'game.mjs')));
  const game=await createGame(wasmBinary,false);
  try {
    assert.equal(Boolean(game.particles),enabled);
    game.frame(8,0,new Float32Array(68));
    if (enabled) assert.equal(game.particles.hash(),2065112692);
  } finally { game.close(); }
  const sha256=digest(wasmBinary);
  assert((await readFile(resolve(site,'index.html'),'utf8')).includes('data-game="'+sha256+'"'));
  const result={variant,sha256,bytes:wasmBinary.length,exports,rendererPresent:enabled};
  console.log(result);
  await record(variant,result);
  if (variant==='restored') {
    const [on,missing]=await Promise.all(['on','missing'].map(async key=>
      JSON.parse(await readFile(resolve(dir,key+'.json'),'utf8'))));
    assert.notEqual(missing.sha256,on.sha256);
    assert.notEqual(missing.sha256,sha256);
    await record('repack',[on,missing,result]);
  }
}

async function probeNode(app) {
  const sprites=app==='demo2d',site=resolve(root,'dev-'+id+'-'+app,'site');
  const {createGame}=await import(pathToFileURL(resolve(site,'game-host.mjs')));
  const game=await createGame(await readFile(resolve(site,'gameplay.wasm')),sprites);
  const fx=game.particles;
  const {uniforms}=bakedGeometry(await readFile(resolve(site,'base.bemesh')));
  const pose=uniforms.subarray(28);
  const step=(n,k=0)=>game.frame(n,k,pose);
  try {
    assert.equal(fx.mode,sprites?2:1);
    step(0);
    assert.equal(fx.draw(960,540,uniforms).length,0);
    assert.equal(fx.hash(),614020720);
    step(8);
    assert.equal(fx.tick(),8);
    assert.equal(fx.hash(),2065112692);
    const stream=fx.draw(960,540,uniforms).slice();
    assert.equal(fx.count,48);
    assert.equal(stream.length,384);
    assert(stream.every(Number.isFinite));
    step(0);
    assert.deepEqual(fx.draw(960,540,uniforms),stream);
    assert.throws(()=>game.speed(5));
    game.speed(4);
    step(2);
    assert.equal(fx.hash(),434063869);
    game.speed(0);
    step(1,128);
    assert.equal(fx.tick(),0);
    step(8);
    assert.deepEqual(fx.draw(960,540,uniforms),stream);
    // Simulate a pending cache transaction while the old game still runs.
    const changed=[1,1,234,7,48,24,0,0,0,0x12aaef];
    const abort=fx.prepare(changed);
    assert.throws(()=>fx.prepare(null));
    step(1);
    abort(false);
    assert.equal(fx.tick(),9);
    const accept=fx.prepare(changed);
    step(5);
    accept(true);
    assert.equal(fx.tick(),0);
    step(1);
    assert.equal(fx.tick(),1);
    assert.equal(fx.draw(960,540,uniforms).length,56);
    fx.prepare(changed)(true);
    assert.equal(fx.tick(),1);
    fx.prepare(null)(true);
    assert.equal(fx.mode,sprites?2:1);
    assert.equal(fx.tick(),0);
    step(1,128);
    step(8);
    assert.deepEqual(fx.draw(960,540,uniforms),stream);
    if (sprites) {
      for (let i=8;i<2064;i+=8) step(8);
      assert.equal(pose[2],1);
      assert.equal(pose[0],2057);
      assert.equal(fx.tick(),2057);
      step(8);
      step(1,16);
      assert.equal(pose[2],0);
      assert.equal(fx.hash(),1454079053);
      step(1);
      assert.equal(fx.tick(),2058);
    }
    return {app,count8:stream.length/8,mode:fx.mode,finalTick:fx.tick(),finalHash:fx.hash()};
  } finally { game.close(); }
}

async function probeBrowser(browser,app) {
  const profile=id+'-'+app;
  const file=resolve(root,'dev-'+profile,'game-1.bewang');
  const {url,server}=await serve(profile);
  const errors=[];
  const page=await browser.newPage({viewport:{width:1280,height:720}});
  try {
    page.setDefaultTimeout(15000);
    page.on('pageerror',e=>errors.push(e.message));
    page.on('console',m=>{if (m.type()==='error') errors.push(m.text());});
    await page.addInitScript(installAudioProbe);
    await page.addInitScript(observe);
    await page.addInitScript(()=>{
      const write=GPUQueue.prototype.writeBuffer;
      GPUQueue.prototype.writeBuffer=function(buffer,offset,data,...rest) {
        if ((buffer.usage & GPUBufferUsage.VERTEX) && buffer.size===4096*8*4)
          globalThis.fxBatch=Array.from(data);
        return write.call(this,buffer,offset,data,...rest);
      };
    });
    // Development builds forbid network feeds. Exercise the same candidate
    // and speed API locally, without relaxing the packaged preview's CSP.
    await page.route('**/player.mjs',async route=>{
      const response=await route.fetch();
      const original=await response.text();
      const anchor='const project = await projectControls(audio,uniforms);';
      assert(original.includes(anchor));
      const body=original.replace(anchor,anchor+`
        globalThis.overrideFx=()=>{
          const commit=project.particles.prepare([1,1,234,7,48,24,0,0,0,0x12aaef]);
          project.speed(2);
          commit(true);
        };
        globalThis.viewFx=()=>({
          tick:project.particles.tick(),hash:project.particles.hash(),
          count:project.particles.count,x:uniforms[32],state:canvas.dataset.state
        });`);
      await route.fulfill({response,body});
    });
    await page.goto(url);
    await page.waitForSelector('canvas[data-state="playing"]');
    const gpu=await page.evaluate(async()=>{
      const {vendor,architecture,isFallbackAdapter}=(await navigator.gpu.requestAdapter()).info;
      return {vendor,architecture,isFallbackAdapter};
    });
    assert.equal(gpu.isFallbackAdapter,false);
    const advance=n=>page.evaluate(n=>globalThis.advance(n),n);
    const read=()=>page.evaluate(()=>globalThis.viewFx());
    const upload=()=>page.evaluate(()=>globalThis.fxBatch);
    const initial=await read();
    assert.equal(initial.tick,0);
    await page.keyboard.down('ArrowRight');
    await advance(8);
    await page.keyboard.up('ArrowRight');
    const baked=await read();
    assert.equal(baked.count,48);
    assert.equal(baked.hash,2065112692);
    await page.evaluate(()=>globalThis.overrideFx());
    await advance(4);
    const before=await read(), batch=await upload();
    assert.equal(before.count,7);
    assert.equal(batch.length,56);
    assert.equal(before.hash,2130572604);
    const bar=page.locator('#wang-preview');
    await bar.locator('input').setInputFiles(file);
    await page.waitForSelector('#wang-preview[data-result=accepted]');
    await advance(0);
    const transferred=await read();
    assert.deepEqual(transferred,before);
    assert.deepEqual(await upload(),batch);
    await page.keyboard.down('ArrowRight');
    await advance(1);
    await page.keyboard.up('ArrowRight');
    const after=await read();
    assert.equal(after.tick,10);
    assert.equal(after.hash,112197663);
    const rate=app==='demo2d' ? 46/60 : 0.08;
    assert(Math.abs((before.x-initial.x)-8*rate)<.0001);
    assert(Math.abs((after.x-before.x)-4*rate)<.0001);
    await bar.locator('input').setInputFiles(file);
    await page.waitForSelector('#wang-preview[data-result=rejected]');
    await advance(0);
    const stale=await read();
    assert.deepEqual(stale,after);
    await advance(3);
    const recovered=await read();
    assert.equal(recovered.tick,16);
    assert.equal(recovered.hash,499523781);
    await page.screenshot({path:resolve(dir,app+'-dev.png')});
    assert.deepEqual(errors,[]);
    return {app,profile,browser:browser.version(),gpu,initial,baked,before,transferred,after,stale,recovered,
      unchangedUploadFloats:batch.length,errors};
  } finally {
    await page.close();
    server.close();
  }
}

if (variant) {
  await repack();
} else {
  const {chromium}=createRequire(import.meta.url)('playwright-core');
  const apps=['demo3d','demo2d'];
  const node=[];
  for (const app of apps) node.push(await probeNode(app));
  await record('node',node);
  const browser=await chromium.launch({channel:'msedge',headless:true});
  const checks=[];
  try {
    for (const app of apps) {
      const result=await probeBrowser(browser,app);
      await record(app+'-dev',result);
      checks.push(result);
    }
  } finally { await browser.close(); }
  await record('report',{node,checks});
  console.log('PASS: Wang reload, zero-time particle upload and stale rejection',dir);
}
