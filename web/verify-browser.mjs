// Local integration gate. Requires playwright-core + installed Edge, never skips WebGPU.
import assert from "node:assert/strict";
import {createHash, generateKeyPairSync, sign} from "node:crypto";
import {createServer} from "node:http";
import {mkdir, readFile, writeFile} from "node:fs/promises";
import {join} from "node:path";
import {createRequire} from "node:module";
import {geometry} from "./geometry.mjs";
import {bundleFixture, verifyBundle} from "./verify-bundle.mjs";
import {verifyGraph} from "./verify-graph.mjs";
import {textureArray, verifyLayers} from "./verify-layers.mjs";
import {verifyBehavior, verifyIndependentBehavior} from "./verify-behavior.mjs";
import {verifyModels, rejectBrokenEmbeddedScenes} from "./verify-models.mjs";
import {verifyGame} from "./verify-game.mjs";
import {verifySprites} from "./verify-sprites.mjs";
import {installAudioProbe, inspectAudio, verifyAudio} from "./verify-audio.mjs";
import {decodeBank} from "./audio.mjs";

const {chromium} = createRequire(import.meta.url)("playwright-core");
const dir = process.argv[2] || "dist/web";
const markup=await readFile(join(dir,"index.html"),"utf8");
const projectId=markup.match(/<canvas [^>]* data-application-id="([^"]+)"/)?.[1];
const evidence = process.argv[3] || "build/web";
await mkdir(evidence, {recursive:true});
const {publicKey, privateKey} = generateKeyPairSync("ec", {namedCurve:"P-256"});
const spki = publicKey.export({type:"spki", format:"der"}).toString("base64");
function release(version, color, kind = "BE1", applicationId=projectId) {
  const bytes = Buffer.from(color);
  const hash = createHash("sha256").update(bytes).digest("hex");
  const payload = kind + ":" + version + ":" + hash;
  const signed=applicationId ? "BEP1:"+applicationId+":"+payload : payload;
  const signature = sign("sha256", Buffer.from(signed), {key:privateKey, dsaEncoding:"ieee-p1363"});
  return {manifest: payload + ":" + signature.toString("base64"), bytes, hash};
}
function texture(width, height, pixels) {
  const header = Buffer.alloc(12);
  header.write("BTX1");
  header.writeUInt32LE(width, 4);
  header.writeUInt32LE(height, 8);
  return Buffer.concat([header, Buffer.from(pixels)]);
}
let testFeed = null, sceneFeed = null, textureFeed = null, audioFeed = null;
const types = {png:"image/png",mjs:"text/javascript", html:"text/html", wasm:"application/wasm", json:"application/json",
  wgsl:"text/plain", betex:"application/octet-stream", beaudio:"application/octet-stream", bemesh:"application/octet-stream"};
let feedRequests = 0;
const bundle = bundleFixture(release);
const server = createServer(async (req, res) => {
  const name = req.url === "/" ? "index.html" : req.url.slice(1);
  res.setHeader("Cache-Control", "no-store");
  if (name.endsWith(".txt")) feedRequests++;
  if (testFeed && name === "updates.json")
    return res.end(JSON.stringify({spki, url, bundle:bundle.enabled, assetGroup:bundle.assetGroup}));
  if (bundle.enabled && /\.(txt|becat|bechunk)$/.test(name)) return bundle.respond(name, res);
  if (testFeed && name === "manifest.txt") return res.end(testFeed.manifest);
  if (testFeed && name === testFeed.hash + ".rgb") return res.end(testFeed.bytes);
  if (name === "scene.txt") {
    if (sceneFeed === "offline") return res.destroy();
    if (!sceneFeed) return res.writeHead(204).end();
    return res.end(sceneFeed.manifest);
  }
  if (sceneFeed && name === sceneFeed.hash + ".bemesh") return res.end(sceneFeed.bytes);
  if (name === "texture.txt") {
    if (textureFeed === "offline") return res.destroy();
    if (!textureFeed) return res.writeHead(204).end();
    return res.end(textureFeed.manifest);
  }
  if (textureFeed && name === textureFeed.hash + ".betex") return res.end(textureFeed.bytes);
  if (name === "audio.txt") {
    if (audioFeed === "offline") return res.destroy();
    if (!audioFeed) return res.writeHead(204).end();
    return res.end(audioFeed.manifest);
  }
  if (audioFeed && name === audioFeed.hash + ".beaudio") return res.end(audioFeed.bytes);
  const type = types[name.split(".").pop()];
  if (type && /^[a-z_-]+\.[a-z]+$/.test(name)) {
    try {
      const data = await readFile(join(dir, name));
      return res.writeHead(200, {"Content-Type":type}).end(data);
    } catch { /* fall through */ }
  }
  res.writeHead(404).end();
});

const browser = await chromium.launch({channel:"msedge", headless:true});
await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
const url = "http://127.0.0.1:" + server.address().port + "/";
async function verifyPlayer() {
  const sprites = /<canvas [^>]* data-sprites /.test(markup);
  const page = await browser.newPage({viewport:{width:1280,height:720}, hasTouch:sprites, reducedMotion:"no-preference"});
  const errors = [];
  page.on("pageerror", e => errors.push(e.message));
  page.on("console", m => {
    if (m.type() === "error") errors.push(m.text());
    if (["error","warning"].includes(m.type())) console.log(m.type(), m.text());
  });
  await page.addInitScript(installAudioProbe);
  const geometryRequests = [];
  page.on("request", request => {
    const path = new URL(request.url()).pathname;
    if (/^\/(?:base\.bemesh|bundle\.json|wang_wasm\.wasm)$/.test(path)) geometryRequests.push(path.slice(1));
  });
  // Instrument this test context only. Count actual queue submissions, not RAF callbacks.
  await page.addInitScript(() => {
    if (!globalThis.GPUQueue) return;
    const submit = GPUQueue.prototype.submit;
    const write = GPUQueue.prototype.writeBuffer;
    const configure = GPUCanvasContext.prototype.configure;
    const current = GPUCanvasContext.prototype.getCurrentTexture;
    const upload = GPUQueue.prototype.writeTexture;
    // Record the actual tint, triangle count and texture dimensions used by
    // each draw, rather than trusting three DOM attributes set after submit.
    const bind = GPURenderPassEncoder.prototype.setBindGroup;
    const draw = GPURenderPassEncoder.prototype.draw;
    const createGroup = GPUDevice.prototype.createBindGroup;
    const groups = new WeakMap();
    globalThis.drawCount = 0;
    const vertexBytes = new WeakMap();
    globalThis.vertexWrites = 0;
    const bindVertex = GPURenderPassEncoder.prototype.setVertexBuffer;
    GPURenderPassEncoder.prototype.setVertexBuffer = function (slot,buffer,...rest) {
      globalThis.boundBytes = vertexBytes.get(buffer);
      bindVertex.call(this,slot,buffer,...rest);
    };
    globalThis.badDraws = 0;
    globalThis.textureDepth = 0;
    let detail, bound, tint;
    GPUDevice.prototype.createBindGroup = function (desc) {
      const group = createGroup.call(this, desc);
      groups.set(group, detail);
      return group;
    };
    GPURenderPassEncoder.prototype.setBindGroup = function (index, group, ...args) {
      bound = groups.get(group);
      bind.call(this, index, group, ...args);
    };
    GPURenderPassEncoder.prototype.draw = function (n, ...args) {
      globalThis.lastTriangles = n/3;
      if (globalThis.spriteWords) {
        if (n !== 6 || !args[0] || args[0]>1024 || args[0]*8!==globalThis.spriteWords || bound!==512)
          globalThis.badDraws++;
        globalThis.spriteCount = args[0];
      }
      globalThis.drawCount++;
      globalThis.frameLog?.push([tint, n / 3, bound]);
      draw.call(this, n, ...args);
    };
    let device, surface, capture;
    globalThis.uploads = 0;
    GPUQueue.prototype.writeTexture = function (...args) {
      if (globalThis.rejectUpload) {
        globalThis.rejectUpload = false;
        throw Error("simulated GPU allocation failure");
      }
      detail = args[0].texture.width;
      if (document.querySelector("canvas[data-sprites]")) globalThis.atlas = args[1];
      globalThis.textureDepth = args[0].texture.depthOrArrayLayers;
      globalThis.uploads++;
      return upload.apply(this, args);
    };
    GPUCanvasContext.prototype.configure = function (options) {
      device = options.device;
      configure.call(this, {...options, usage:GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC});
    };
    GPUCanvasContext.prototype.getCurrentTexture = function () {
      surface = current.call(this);
      return surface;
    };
    // Arm a copy of the *next* submitted frame before the browser presents it.
    // Force one redraw even in paused mode. No readbacks in the shipped player.
    globalThis.captureFrame = () => new Promise((resolve, reject) => {
      capture = async () => {
        const {width, height, format} = surface;
        const transform = {yaw:globalThis.yaw, tint, lift:globalThis.lift};
        const bytesPerRow = Math.ceil(width * 4 / 256) * 256;
        const buffer = device.createBuffer({size:height*bytesPerRow, usage:GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
        try {
          const encoder = device.createCommandEncoder();
          encoder.copyTextureToBuffer({texture:surface}, {buffer,bytesPerRow}, [width,height]);
          submit.call(device.queue, [encoder.finish()]);
          await buffer.mapAsync(GPUMapMode.READ);
          const bytes = new Uint8Array(buffer.getMappedRange());
          if (globalThis.recordLayerFrames) globalThis.recordLayerFrames.push(bytes.slice());
          const pixel = (x,y) => {
            const i = y * bytesPerRow + x * 4;
            const rgb = Array.from(bytes.subarray(i, i+3));
            return format.startsWith("bgra") ? rgb.reverse() : rgb;
          };
          if (document.querySelector("canvas[data-game]:not([data-sprites])") && width===1280 && height===720) {
            // Standalone default project's first collectible, including its gold pad.
            let gold=0;
            for (let y=290;y<420;y++) for (let x=755;x<865;x++) {
              const [r,g,b]=pixel(x,y);
              if (r>175 && g>135 && b<145) gold++;
            }
            transform.gold=gold;
          }
          const hash = await crypto.subtle.digest("SHA-256", bytes);
          resolve({width,height,format,hero:pixel(470,330),peak:pixel(720,270),
            small:pixel(710,406),floor:pixel(565,536),depth:globalThis.textureDepth,
            hash:Array.from(new Uint8Array(hash), v=>v.toString(16).padStart(2,"0")).join(""),
            uploads:globalThis.uploads, ...transform});
        } catch (err) { reject(err); }
        finally { buffer.destroy(); }
      };
      dispatchEvent(new Event("resize"));
    });
    GPUQueue.prototype.writeBuffer = function (buffer, offset, data, ...rest) {
      if (buffer.usage & GPUBufferUsage.VERTEX) {
        if (data.length===8192 && rest[0]===0) globalThis.spriteWords=rest[1];
        vertexBytes.set(buffer, data);
        globalThis.vertexWrites++;
      }
      if (buffer.usage & GPUBufferUsage.UNIFORM) {
        globalThis.yaw = data[22];
        tint = data[23];
        globalThis.lift = data[24];
        globalThis.pose = data.slice(28);
      }
      write.call(this, buffer, offset, data, ...rest);
    };
    globalThis.drawTimes = [];
    GPUQueue.prototype.submit = function (commands) {
      if (globalThis.drawCount !== 1) globalThis.badDraws++;
      globalThis.drawCount = 0;
      submit.call(this, commands);
      globalThis.drawTimes.push(performance.now());
      if (capture) { const copy = capture; capture = null; copy(); }
    };
  });
  await page.goto(url);
  const canvas = page.locator("canvas");
  const state = s => page.locator('canvas[data-state="' + s + '"]').waitFor({timeout:10000});
  const version = async n => {
    await page.locator('canvas[data-version="' + n + '"]').waitFor({timeout:10000});
    await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
  };
  assert.equal(page.url(), url);
  if (await canvas.getAttribute("data-game") !== null) {
    assert(await page.title());
    assert(await canvas.getAttribute("data-application-id"));
  } else assert.match(await page.title(), /BlackEngine.*WebGPU/);
  await state("playing");
  assert(await page.locator("output").isHidden());
  const info = await page.evaluate(async () => {
    const adapter = await navigator.gpu.requestAdapter();
    return [adapter.info.vendor, adapter.info.architecture, adapter.info.isFallbackAdapter];
  });
  console.log(url, "Edge", browser.version(), "GPU", info, "triangles", await canvas.getAttribute("data-triangles"));
  assert.equal(info[2], false, "native GPU required for verification");
  const frame = await page.screenshot({path:join(evidence,"webgpu.png")});
  assert(frame.length > 6000, "blank frame");
  await page.evaluate(() => { globalThis.drawTimes.length = 0; });
  await page.waitForTimeout(3000);
  const times = await page.evaluate(() => globalThis.drawTimes);
  assert(times.length > 1, "WebGPU queue stalled");
  const ms = times.at(-1) - times[0];
  console.log("1280x720: %d submissions in %s ms, %s submissions/s",
    times.length, ms.toFixed(1), ((times.length - 1) * 1000 / ms).toFixed(1));
  assert(!frame.equals(await page.screenshot()), "animation did not advance");
  assert.equal(await page.evaluate(() => globalThis.uploads), 1, "re-uploaded white fallback during animation");
  const baseline = decodeBank(await readFile(join(dir,"base.beaudio")));
  assert.deepEqual(await inspectAudio(page),{contexts:[],voices:[]});
  if (await canvas.getAttribute("data-game") !== null) {
    assert.deepEqual(geometryRequests,["base.bemesh"]);
    assert.equal(feedRequests,0);
    const verify = sprites ? verifySprites : verifyGame;
    await verify({page,browser,url,dir,bundle,evidence,project:process.argv[4]??(sprites?"build/game2d":"build/game3d"),
      enable:()=>{testFeed=true;bundle.enabled=true;}});
    assert.deepEqual(errors,[]);
    return;
  }
  if (await canvas.getAttribute("data-base-scene") !== null) {
    assert.deepEqual(geometryRequests,["base.bemesh"]);
    assert.equal(feedRequests,0);
    await rejectBrokenEmbeddedScenes({browser,url,dir});
    testFeed = true;
    await verifyModels({page,bundle,dir,evidence,geometryRequests});
    assert.deepEqual(errors,[]);
    return;
  }
  if (await canvas.getAttribute("data-behavior") !== "0") {
    assert.equal(feedRequests,0);
    testFeed = true;
    await verifyBehavior({page,bundle,dir,evidence,baseline});
    assert.deepEqual(errors,[]);
    return;
  }
  await canvas.click();
  await state("paused");
  const primary = (await inspectAudio(page)).voices[0];
  assert.equal(primary.frames, baseline[0].left.length);
  assert.equal(primary.gain,0);
  const still = await page.screenshot();
  await page.waitForTimeout(250);
  assert(still.equals(await page.screenshot()), "pause did not stop drawing");
  await page.keyboard.press("Space");
  await state("playing");
  await page.keyboard.press("2");
  const embeddedVoices = (await inspectAudio(page)).voices;
  assert.equal(embeddedVoices.length, baseline[1]?.id === 2 ? 3 : 2);
  if (baseline[1]?.id === 2) assert.equal(embeddedVoices[2].frames,baseline[1].left.length);
  await page.setViewportSize({width:390,height:844});
  await page.screenshot({path:join(evidence,"webgpu-mobile.png")});
  await page.setViewportSize({width:1280,height:720});

  // First launch, no feed: compare the packaged texture with white at identical pose.
  await page.emulateMedia({reducedMotion:"reduce"});
  const whiteBytes = texture(1,1,[255,255,255,255]);
  const embedded = !(await readFile(join(dir,"base.betex"))).equals(whiteBytes);
  async function firstFrame() {
    await page.reload();
    await state("paused");
    await version(0);
    return page.evaluate(() => globalThis.captureFrame());
  }
  const first = await firstFrame();
  await page.screenshot({path:join(evidence,"webgpu-embedded.png")});
  assert.equal(await page.evaluate(() => globalThis.badDraws),0,"expected one draw per submitted frame");
  assert.equal(feedRequests, 0, "standalone build unexpectedly contacted an update server");
  if (first.depth > 1) {
    await page.clock.install();
    testFeed = true;
    await verifyLayers({page,bundle,dir,evidence,first,texture});
    assert.deepEqual(errors,[]);
    // Tamper only with an isolated browser profile. Startup must fail before
    // any update endpoint can supply a replacement for a bad embedded set.
    const bad = await browser.newPage();
    const loaded = feedRequests;
    await bad.route("**/base.betex", route => route.fulfill({body:whiteBytes,contentType:types.betex}));
    await bad.goto(url);
    await bad.locator('canvas[data-state="failed"]').waitFor({timeout:10000});
    assert.match(await bad.locator("output").innerText(),/missing embedded texture layer/);
    await bad.unroute("**/base.betex");
    bundle.enabled = false;
    await bad.reload();
    await bad.locator('canvas[data-state="failed"]').waitFor({timeout:10000});
    assert.match(await bad.locator("output").innerText(),/cannot use independent feeds/);
    assert.equal(feedRequests,loaded);
    await bad.close();
    return;
  }
  await page.route("**/base.betex", route => route.fulfill({body:whiteBytes, contentType:types.betex}));
  const plain = await firstFrame();
  await page.unroute("**/base.betex");
  assert.equal(first.hash !== plain.hash, embedded, "embedded reference texture did not match expected visibility");
  assert.deepEqual(first.peak, plain.peak);
  assert.equal(feedRequests, 0, "standalone build unexpectedly contacted an update server");
  console.log("No-feed GPU readback:", first.hash, "white:", plain.hash);

  // The test feed replaces only updates.json; no secrets or test keys are shipped.
  testFeed = release(2, [50,240,140]);
  await page.reload();
  await state("paused");
  await version(2);
  const green = await page.screenshot({path:join(evidence,"webgpu-v2.png")});
  async function rejected(feed, reason) {
    testFeed = feed;
    const warning = page.waitForEvent("console", {predicate: m => m.text().includes(reason), timeout:10000});
    await page.reload();
    await warning;
    await version(2);
    assert(green.equals(await page.screenshot()), reason);
  }
  const v3 = release(3, [100,10,240]);
  await rejected(release(3,v3.bytes,"BE1","com.example.foreign"),"invalid BE1 signature");
  await rejected({...v3, bytes:Buffer.alloc(3)}, "invalid RGB digest");
  await rejected({...v3, bytes:Buffer.alloc(2)}, "invalid RGB");
  await rejected({...v3, bytes:Buffer.alloc(4)}, "oversized response");
  await rejected({...v3, manifest:v3.manifest.replace("BE1:3:", "BE1:9:")}, "invalid BE1 signature");
  await rejected({...v3, manifest:v3.manifest + "\n"}, "invalid BE1 manifest");
  await rejected(release(2147483648, [255,255,255]), "invalid BE1 manifest");
  await page.route("**/manifest.txt", route => route.abort("internetdisconnected"));
  const offline = page.waitForEvent("console", {predicate:m=>m.text().includes("Keeping BlackEngine asset version 2")});
  await page.reload();
  await offline;
  await version(2);
  assert(green.equals(await page.screenshot()), "offline cache");
  await page.unroute("**/manifest.txt");
  testFeed = release(1, [255,255,255]);
  const received = page.waitForResponse(url + "manifest.txt");
  await page.clock.install();
  await page.reload();
  await received;
  await version(2);
  assert(green.equals(await page.screenshot({path:join(evidence,"webgpu-rollback.png")})), "older manifest must not activate");
  testFeed = v3;
  await page.clock.fastForward(31000);
  await version(3);
  assert(!green.equals(await page.screenshot({path:join(evidence,"webgpu-v3.png")})), "hot update did not change pixels");
  // Damage only the cache bytes: do not promote an older signed manifest on restart.
  await page.evaluate(() => new Promise((resolve, reject) => {
    const open = indexedDB.open("blackengine-player-v1");
    open.onsuccess = () => {
      const tx = open.result.transaction("assets", "readwrite");
      const req = tx.objectStore("assets").openCursor();
      req.onsuccess = () => req.result.update({...req.result.value, bytes:new Uint8Array(3)});
      tx.oncomplete = () => { open.result.close(); resolve(); };
      tx.onabort = () => reject(tx.error);
    };
    open.onerror = () => reject(open.error);
  }));
  testFeed = release(2, [50,240,140]);
  const damaged = page.waitForEvent("console", {predicate:m=>m.text().includes("Ignoring damaged cached asset")});
  const older = page.waitForResponse(url + "manifest.txt");
  await page.reload();
  await Promise.all([damaged, older]);
  await version(0);
  assert.equal(await canvas.getAttribute("data-version"), "0");
  testFeed = v3;
  await page.reload();
  await version(3);
  const repeated = release(4, [100,10,240]);
  let downloads = 0;
  await page.route("**/*.rgb", route => { downloads++; return route.abort(); });
  testFeed = repeated;
  await page.reload();
  await version(4);
  assert.equal(downloads, 0, "same content should reuse verified bytes");
  await page.unroute("**/*.rgb");

  // Change projection and drop the 12 triangles of the last cube; BE1 tint survives.
  const {uniforms, vertices} = await geometry(await readFile(join(dir,"wang_wasm.wasm")),
    await readFile(join(dir,"bundle.json")));
  assert.equal(vertices.length / 33, 32);
  assert.equal(vertices.filter((v,i) => i % 11 === 10 && v === 1).length, 36);
  assert.equal(new Set(vertices.filter((v,i) => i % 11 === 6)).size, 4);
  const mesh = Buffer.alloc((21 + vertices.length - 12 * 33) * 4);
  uniforms[0] *= 0.8;
  for (let i = 0; i < mesh.length / 4; ++i) mesh.writeFloatLE(i < 21 ? uniforms[i] : vertices[i - 21], i * 4);
  const scene = async n => {
    await page.locator('canvas[data-scene-version="' + n + '"]').waitFor({timeout:10000});
    await version(4);
  };
  const before = await page.screenshot();
  sceneFeed = release(1, mesh, "BE2");
  await page.clock.fastForward(31000);
  await scene(1);
  assert.equal(await canvas.getAttribute("data-triangles"), "20");
  const changed = await page.screenshot({path:join(evidence,"webgpu-scene.png")});
  assert(!changed.equals(before), "hot scene did not change pixels");
  async function rejectScene(candidate, reason, expected = changed) {
    sceneFeed = candidate;
    const warning = page.waitForEvent("console", {predicate:m=>m.text().includes(reason), timeout:10000});
    await page.clock.fastForward(31000);
    await warning;
    await scene(1);
    assert(expected.equals(await page.screenshot()), reason);
  }
  await rejectScene(release(2, mesh), "invalid BE2 manifest");
  await rejectScene({...release(2, mesh.subarray(4), "BE2"), bytes: Buffer.alloc(4)}, "invalid scene digest");
  await rejectScene(release(2, mesh.subarray(4), "BE2"), "invalid BE2 length");
  for (const [slot, bad, reason] of [[0,NaN,"value"],[1,16777216,"value"],[27,3.5,"color"],[31,7,"material code"]]) {
    const corrupted = Buffer.from(mesh);
    corrupted.writeFloatLE(bad, slot * 4);
    await rejectScene(release(2, corrupted, "BE2"), "invalid BE2 " + reason);
  }
  const layered = Buffer.from(mesh);
  for (const i of [31,42,53]) layered.writeFloatLE(264,i*4);
  await rejectScene(release(2,layered,"BE2"),"multi-layer BE2 requires BE4");
  sceneFeed = "offline";
  await page.reload();
  await scene(1);
  assert(changed.equals(await page.screenshot()), "offline scene cache");
  sceneFeed = null;
  const textureFrame = async n => {
    await page.locator('canvas[data-texture-version="' + n + '"]').waitFor({timeout:10000});
    await scene(1);
    return page.evaluate(() => globalThis.captureFrame());
  };
  const swapTexture = async (n, bytes) => {
    textureFeed = release(n, bytes, "BE3");
    await page.clock.fastForward(31000);
    return textureFrame(n);
  };
  const packaged = await textureFrame(0);
  await page.route("**/base.betex", route => route.fulfill({body:whiteBytes, contentType:types.betex}));
  await page.reload();
  const fallback = await textureFrame(0);
  await page.unroute("**/base.betex");
  await page.reload();
  assert.deepEqual(await textureFrame(0), packaged, "embedded texture did not reload");
  assert.equal(packaged.hash !== fallback.hash, embedded);
  const alpha0 = await swapTexture(1, texture(1,1,[0,0,0,0]));
  assert.equal(alpha0.hash, fallback.hash, "transparent texture changed the scene");
  const alpha128 = await swapTexture(2, texture(1,1,[0,0,0,128]));
  assert.notEqual(alpha128.hash, fallback.hash);
  assert.deepEqual(alpha128.peak, fallback.peak, "texture applied to static node");
  assert(fallback.hero.every((c,i) => c > 0 && Math.abs(alpha128.hero[i] - c * 127/255) < 1.1),
    "alpha blend mismatch: " + JSON.stringify([fallback,alpha128]));
  const tile = texture(2,2,[255,255,255,255, 80,255,0,255, 15,0,10,128, 230,180,100,255]);
  const checker = await swapTexture(3, tile);
  assert.notEqual(checker.hash, fallback.hash);
  assert.notEqual(checker.hash, alpha128.hash);
  assert.deepEqual(checker.peak, fallback.peak);
  assert.equal(checker.uploads, 4);
  await page.screenshot({path:join(evidence,"webgpu-texture.png")});
  async function rejectTexture(candidate, reason) {
    textureFeed = candidate;
    const warning = page.waitForEvent("console", {predicate:m=>m.text().includes(reason), timeout:10000});
    await page.clock.fastForward(31000);
    await warning;
    assert.deepEqual(await textureFrame(3), checker, reason);
  }
  const solid = texture(1,1,[0,0,0,255]);
  const next = release(4, solid, "BE3");
  await rejectTexture(release(4, solid, "BE2"), "invalid BE3 manifest");
  await rejectTexture({...next, manifest:next.manifest.replace("BE3:4:", "BE3:5:")}, "invalid BE3 signature");
  await rejectTexture(release(2, solid, "BE3"), "stale BE3 version");
  await rejectTexture(release(3, solid, "BE3"), "stale BE3 version");
  await rejectTexture({...next, bytes:tile}, "invalid texture digest");
  const magic = Buffer.from(solid);
  magic[0] = 0;
  for (const [bytes, reason] of [[magic, "magic"],[solid.subarray(0,8),"header"],
    [texture(0,1,[]),"dimensions"],[texture(1,2049,[]),"dimensions"],
    [solid.subarray(0,15),"length"],[Buffer.concat([solid,Buffer.alloc(1)]),"length"]]) {
    await rejectTexture(release(4,bytes,"BE3"), "invalid BE3 " + reason);
  }
  textureFeed = "offline";
  const offlineTexture = page.waitForEvent("console", {predicate:m=>m.text().includes("BE3 Failed to fetch")});
  await page.reload();
  await offlineTexture;
  const cached = await textureFrame(3);
  assert.equal(cached.hash, checker.hash, "offline texture differs");
  assert.equal(cached.uploads, 2, "unexpected texture upload count on restart");
  await writeFile(join(evidence,"webgpu-texture.json"),
    JSON.stringify({info,first,plain,packaged,fallback,alpha0,alpha128,checker,cached},null,2));
  console.log("BE3 GPU readback:", checker.hash, "offline:", cached.hash);
  textureFeed = null;
  // Probe the maximum stream length. Padding uses zero-area triangles to avoid
  // turning a transfer test into a fill-rate stress test.
  const max = Buffer.alloc((21 + 33 * 65536) * 4);
  mesh.copy(max);
  await page.keyboard.press("Space");
  await state("playing");
  await page.waitForTimeout(200);
  await page.keyboard.press("Space");
  await state("paused");
  const yaw = await page.evaluate(() => globalThis.yaw);
  assert(yaw > 0);
  const replacement = await swapTexture(4, solid);
  assert.equal(replacement.yaw, yaw, "texture swap reset animation");
  assert.deepEqual(replacement.hero, [0,0,0], "opaque black failed");
  assert.deepEqual(await swapTexture(5, solid), replacement, "same hash caused a redundant texture upload");
  const largest = texture(2048,2048,Buffer.alloc(2048*2048*4,255));
  const white = await swapTexture(6, largest);
  assert.equal(white.yaw, yaw);
  assert.equal(white.uploads, replacement.uploads + 1);
  assert.notDeepEqual(white.hero, replacement.hero);
  const oversized = page.waitForEvent("console", {predicate:m=>m.text().includes("BE3 oversized response"),timeout:10000});
  textureFeed = release(7, Buffer.concat([largest, Buffer.alloc(1)]), "BE3");
  await page.clock.fastForward(31000);
  await oversized;
  assert.deepEqual(await textureFrame(6), white, "oversize texture was not rejected");
  const array = textureArray(1,1,64,Buffer.alloc(64*4,255));
  array.fill(0,12,15);
  const multi = await swapTexture(7,array);
  assert.equal(multi.depth,64);
  assert.deepEqual(multi.hero,[0,0,0]);
  assert.deepEqual(multi.peak,white.peak);
  await rejectScene(release(2,layered,"BE2"),"multi-layer BE2 requires BE4",await page.screenshot());
  textureFeed = null;
  sceneFeed = release(2, max, "BE2");
  await page.clock.fastForward(31000);
  await scene(2);
  assert.equal(await canvas.getAttribute("data-triangles"), "65536");
  assert.equal(await page.evaluate(() => globalThis.yaw), yaw, "scene swap reset animation");
  await verifyAudio({page, release, feed:data => { audioFeed = data; }, evidence, embeddedVoices});
  await page.evaluate(() => { globalThis.audioProbe.reject = false; });
  await verifyIndependentBehavior({page,mesh,tile,release,evidence,setScene:data=>{ sceneFeed = data; },
    updateOthers:(rgb,detail,bank)=>{ testFeed = rgb; textureFeed = detail; audioFeed = bank; }});
  await verifyBundle({page, bundle, mesh, max, tile, texture, evidence, baseline});
  await verifyGraph({page, bundle, mesh, tile, evidence, baseline});
  assert.deepEqual(errors.filter(e => !e.includes("ERR_INTERNET_DISCONNECTED")), []);
  console.log("PASS: legacy BE1+BE2 (65536 triangles)+BE3, GPU readback, rollback, corruption, offline feed");
}
try {
  await verifyPlayer();
  const unsupported = await browser.newPage();
  await unsupported.addInitScript(() => Object.defineProperty(navigator, "gpu", {value:undefined}));
  await unsupported.goto(url);
  await unsupported.locator('canvas[data-state="failed"]').waitFor();
  assert.match(await unsupported.locator("output").innerText(), /WebGPU/);
  console.log("PASS: hardware WebGPU, interaction, explicit missing GPU");
} finally {
  await browser.close();
  server.close();
}
