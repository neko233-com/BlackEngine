import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {readFile, writeFile} from "node:fs/promises";
import {join} from "node:path";
import {geometry, decodeTexture} from "./geometry.mjs";

export function textureArray(width,height,layers,pixels) {
  const header = Buffer.alloc(12);
  header.write("BTX2");
  header.writeUInt16LE(width,4);
  header.writeUInt16LE(height,6);
  header.writeUInt32LE(layers,8);
  return Buffer.concat([header,pixels]);
}

// Only touch this test's isolated browser context. Seed a correctly signed but
// incompatible offline pair to prove startup rechecks more than hashes alone.
async function seedOffline(page, generation, assets) {
  await page.evaluate(async ({index,catalog,assets}) => {
    const names = (await indexedDB.databases()).filter(x=>x.name.startsWith("blackengine-bundle-"));
    if (names.length !== 1) throw Error("expected one test profile");
    const db = await new Promise((resolve,reject) => {
      const req = indexedDB.open(names[0].name);
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
    await new Promise((resolve,reject) => {
      const tx = db.transaction("state","readwrite");
      const state = tx.objectStore("state");
      state.put(index,"index");
      state.put({index,catalog:new TextEncoder().encode(catalog),assets:assets.map(a=>Uint8Array.from(a))},"active");
      tx.oncomplete = resolve;
      tx.onabort = () => reject(tx.error);
    });
    db.close();
  }, {index:generation.manifest,catalog:generation.text,assets:assets.map(a=>Array.from(a))});
}

export async function verifyLayers({page,bundle,dir,evidence,first,texture}) {
  const load = name => readFile(join(dir,name));
  const {uniforms,vertices,maxLayer} = await geometry(await load("wang_wasm.wasm"),await load("bundle.json"));
  const codes = vertices.filter((_,i)=>i%11 === 10);
  assert.equal(maxLayer,2);
  assert.equal(codes.length,96);
  assert.equal(codes.filter(code=>code===1).length,36);
  assert.equal(codes.filter(code=>code===264).length,18);
  assert.equal(codes.filter(code=>code===0).length,42);
  assert.equal(first.depth,2);
  const mesh = Buffer.alloc(4*(21+vertices.length));
  for (let i=0; i<mesh.length/4; ++i) mesh.writeFloatLE(i<21 ? uniforms[i] : vertices[i-21],4*i);
  const path = join(evidence,"night.betex");
  execFileSync(process.env.WANG_EXE || (process.platform==="win32"?"../wang/target/release/wang.exe":"../wang/target/release/wang"),
    ["run","tools/be.wang","--","cook","texture","assets/cool.layers.json",path],
    {stdio:"inherit",windowsHide:true});
  const rgb = Buffer.from([244,91,64]), audio = await load("base.beaudio");
  const warm = await load("base.betex"), cool = await readFile(path);
  const {width,height,layers} = decodeTexture(warm);
  assert.equal(layers,2);
  assert.equal(cool.length,warm.length);
  assert.deepEqual(warm.subarray(0,12+width*height*4),cool.subarray(0,12+width*height*4));
  assert(!warm.equals(cool));
  function publish(n, name, pixels=cool, geometry=mesh) {
    const asset = (id,kind,bytes) => "A:"+id+":"+bundle.asset(kind,bytes);
    return bundle.root(n,["BPK2:10000:"+name,asset("tint","BE1",rgb),asset("scene","BE2",geometry),
      asset("warm","BE3",warm),asset("cool","BE3",pixels),asset("audio","BE5",audio),
      "P:world:tint,scene,audio","P:main:world,warm","P:night:world,cool"].join("\n"));
  }
  const event = text => page.waitForEvent("console",{predicate:m=>m.text().includes(text),timeout:10000});
  const tick = () => page.clock.fastForward(31000);
  const frame = async n => {
    const states = ["","scene-","texture-","audio-"].map(k=>'[data-'+k+'version="'+n+'"]');
    await page.locator("canvas"+states.join("")).waitFor({timeout:10000});
    const pixels = await page.evaluate(() => globalThis.captureFrame());
    assert.equal(await page.evaluate(() => globalThis.badDraws),0);
    return pixels;
  };
  const activate = async (n,publication) => {
    bundle.current = publication;
    bundle.requests.length = 0;
    await tick();
    return frame(n);
  };
  bundle.enabled = true;
  bundle.current = publish(1,"main");
  await page.reload();
  const main = await frame(1);
  assert.equal(main.hash,first.hash,"signed main differs from embedded main");
  const night = await activate(2,publish(2,"night"));
  const downloads = bundle.requests.filter(n => n.endsWith(".bechunk"));
  assert.equal(downloads.length,1,"unmodified dependencies transferred");
  assert.equal(night.uploads,main.uploads+1);
  assert.notEqual(main.hash,night.hash);
  assert.notDeepEqual(night.peak,main.peak);
  for (const k of ["hero","small","floor"]) assert.deepEqual(night[k],main[k],k+" changed with layer 2");
  await page.screenshot({path:join(evidence,"webgpu-layers-night.png")});
  const rejected = [];
  async function reject(publication, reason) {
    bundle.current = publication;
    const signal = event(reason);
    await tick();
    await signal;
    assert.deepEqual(await frame(2),night,reason);
    rejected.push(reason);
  }
  const single = texture(1,1,[255,255,255,255]);
  const mismatch = bundle.catalog(3,[rgb,mesh,single]);
  await reject(mismatch,"missing BE4 texture layer");
  await reject(publish(3,"night",single),"missing BE4 texture layer");
  const invalid = Buffer.from(mesh);
  invalid.writeFloatLE(264,31*4);
  await reject(publish(3,"night",cool,invalid),"inconsistent BE2 triangle material");
  invalid.writeFloatLE(255,31*4);
  await reject(publish(3,"night",cool,invalid),"invalid BE2 material code");
  for (const [w,h,d,reason] of [[0,2,2,"dimensions"],[1,1,1,"layers"],[2,2,65,"layers"],
    [2048,2048,2,"layers"],[4,4,2,"length"]]) {
    await reject(publish(3,"night",textureArray(w,h,d,Buffer.alloc(8))),"invalid BE3 "+reason);
  }
  bundle.current = null;
  const waitOffline = event("BE4 generation 2: Failed to fetch");
  await page.reload();
  await waitOffline;
  const offline = await frame(2);
  assert.equal(offline.hash,night.hash);
  await seedOffline(page,mismatch,[rgb,mesh,single]);
  const damaged = event("BE4 restore failed: missing BE4 texture layer");
  const fallback = event("BE4 generation 0: Failed to fetch");
  await page.reload();
  await Promise.all([damaged,fallback]);
  assert.equal((await frame(0)).hash,first.hash);
  const restored = await activate(4,publish(4,"night"));
  assert.equal(restored.hash,night.hash);
  // Build a coverage mask from the actual rendered geometry, not a guessed
  // bounding box. Compare both color variants against black/white layer 2
  // while keeping all other texels and the camera identical.
  const control = value => {
    const data = Buffer.from(warm);
    for (let i=12+width*height*4;i<data.length;i+=4) data.set([value,value,value,255],i);
    return data;
  };
  await page.evaluate(() => { globalThis.recordLayerFrames = []; });
  assert.equal((await frame(4)).hash,night.hash);
  assert.equal((await activate(5,publish(5,"main"))).hash,main.hash);
  await activate(6,publish(6,"night",control(0)));
  await activate(7,publish(7,"night",control(255)));
  const mask = await page.evaluate(() => {
    const [night,main,black,white] = globalThis.recordLayerFrames.map(a=>new Uint32Array(a.buffer));
    globalThis.recordLayerFrames = null;
    let covered=0,changed=0,outside=0;
    for (let i=0;i<night.length;i++) {
      if (black[i] !== white[i]) covered++;
      if (night[i] !== main[i]) {
        changed++;
        if (black[i] === white[i]) outside++;
      }
    }
    return {covered,changed,outside};
  });
  assert(mask.changed>1000 && mask.covered>=mask.changed && !mask.outside,JSON.stringify(mask));
  const remap = (hero,peak) => {
    const changed = Buffer.from(mesh);
    for (const [i,code] of codes.entries()) {
      if (code) changed.writeFloatLE(code===1 ? hero : peak,(31+11*i)*4);
    }
    return changed;
  };
  // Highest valid layer, no spin or tint on the peak. Only its texel is black.
  const pixels = Buffer.alloc(64*4,255);
  pixels.fill(0,63*4,63*4+3);
  const high = textureArray(1,1,64,pixels);
  const top = await activate(8,bundle.catalog(8,[rgb,remap(1,512),high,audio]));
  assert.equal(top.depth,64);
  assert.deepEqual(top.peak,[0,0,0]);
  assert.deepEqual(top.small,main.small);
  assert.deepEqual(top.floor,main.floor);
  const flags = remap(258,261); // static tint-only hero, spinning untinted layer-1 peak
  const tint = await activate(9,bundle.catalog(9,[Buffer.from([0,0,0]),flags,high,audio]));
  assert.deepEqual(tint.hero,[0,0,0]);
  assert(tint.peak.some(channel=>channel>0));
  await page.keyboard.press("Space");
  await page.waitForTimeout(300);
  await page.keyboard.press("Space");
  const rotated = await frame(9);
  assert(rotated.yaw>0);
  assert.deepEqual(rotated.hero,tint.hero);
  assert.notEqual(rotated.hash,tint.hash,"spin-only material did not animate");
  assert.equal(rotated.uploads,tint.uploads);
  await writeFile(join(evidence,"webgpu-layers.json"),
    JSON.stringify({first,main,night,mask,offline,restored,top,tint,rotated,rejected,downloads},null,2));
  console.log("BTX2 PASS: isolated layer 2 pixels, offline, incompatible pairs, layer 64, spin/tint, one draw");
}
