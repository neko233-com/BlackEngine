// Integration fixtures only. Local loopback server + isolated Playwright browser context.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {writeFile} from "node:fs/promises";
import {join} from "node:path";
import {bank, inspectAudio} from "./verify-audio.mjs";

const sha = bytes => createHash("sha256").update(bytes).digest("hex");

export function bundleFixture(sign) {
  const objects = new Map();
  const requests = [];
  return {
    enabled: false, requests, unexpected:[],
    asset(kind, bytes) {
      const hashes = [];
      for (let start = 0; start < bytes.length; start += 262144) {
        const chunk = bytes.subarray(start, start + 262144);
        const hash = sha(chunk);
        objects.set(hash + ".bechunk", chunk);
        hashes.push(hash);
      }
      return kind + ":" + bytes.length + ":" + hashes.join(",");
    },
    catalog(version, assets, rollout=10000) {
      const lines = ["BPK1:" + rollout];
      for (const [i, bytes] of assets.entries())
        lines.push(this.asset(["BE1","BE2","BE3","BE5"][i], bytes));
      return this.root(version, lines.join("\n"));
    },
    root(version, text) {
      const {hash, manifest, bytes} = sign(version, Buffer.from(text), "BE4");
      objects.set(hash + ".becat", bytes);
      return {manifest, text};
    },
    respond(name, res) {
      requests.push(name);
      if (name === "bundle.txt") {
        if (!this.current) return res.destroy();
        return res.end(this.current.manifest);
      }
      if (!/^[a-f0-9]{64}\.(bechunk|becat)$/.test(name)) this.unexpected.push(name);
      if (name === this.corrupt) return res.end(Buffer.alloc(objects.get(name).length, 19));
      if (name === this.oversize) return res.end(Buffer.concat([objects.get(name),Buffer.alloc(1)]));
      if (name === this.missing || !objects.has(name)) return res.writeHead(404).end();
      res.end(objects.get(name));
    },
  };
}

// Read and deliberately damage *only* this ephemeral context's scoped bundle cache.
async function cache(page, damage) {
  return page.evaluate(async damage => {
    const names = (await indexedDB.databases()).filter(db => db.name.startsWith("blackengine-bundle-"));
    if (names.length !== 1) throw Error("expected one isolated bundle cache");
    const db = await new Promise((resolve,reject) => {
      const open = indexedDB.open(names[0].name);
      open.onsuccess = () => resolve(open.result);
      open.onerror = () => reject(open.error);
    });
    const result = {bytes:0, hashes:[]};
    await new Promise((resolve,reject) => {
      const tx = db.transaction(["state","chunks"], damage ? "readwrite" : "readonly");
      const state = tx.objectStore("state");
      const bucket = state.get("bucket");
      bucket.onsuccess = () => { result.bucket = bucket.result; };
      if (damage === "active") {
        const req = state.get("active");
        req.onsuccess = () => { req.result.assets[0][0] ^= 1; state.put(req.result,"active"); };
      }
      const cursor = tx.objectStore("chunks").openCursor();
      cursor.onsuccess = () => {
        const item = cursor.result;
        if (!item) return;
        result.hashes.push(item.key);
        result.bytes += item.value.byteLength;
        if (damage === item.key) { item.value[0] ^= 1; item.update(item.value); }
        item.continue();
      };
      tx.oncomplete = () => resolve();
      tx.onabort = () => reject(tx.error);
    });
    db.close();
    return result;
  }, damage);
}

export async function verifyBundle({page,bundle,mesh,max,tile,texture,evidence,baseline}) {
  const make = (n, assets, rollout) => bundle.catalog(n, assets, rollout);
  const old = [Buffer.from([100,230,70]), mesh, tile];
  // Two distinct full chunks, one repeated hash and a 12-byte tail.
  const large = texture(256,768,Buffer.alloc(256*768*4, 255));
  const updated = [Buffer.from([245,60,50]), max, large, bank(6144,true)];
  const v1 = make(1, old), v2 = make(2, updated);
  const hashes = v2.text.split("\n")[3].split(":")[2].split(",");
  assert.equal(hashes[1],hashes[2]);
  const tail = v2.text.split("\n")[4].split(":")[2].split(",").at(-1) + ".bechunk";
  const tick = () => page.clock.fastForward(31000);
  const event = fragment => page.waitForEvent("console", {predicate:m=>m.text().includes(fragment),timeout:10000});
  const frame = async version => {
    const v = '"' + version + '"';
    await page.locator("canvas[data-audio-version=" + v + "][data-version=" + v + "][data-scene-version=" + v +
      "][data-texture-version=" + v + "]").waitFor({timeout:10000});
    return page.evaluate(() => globalThis.captureFrame());
  };
  const chunks = () => bundle.requests.filter(s=>s.endsWith(".bechunk"));
  const start = publication => {
    bundle.current = publication;
    bundle.requests.length = 0;
  };
  const retained = async (candidate, reason, expected, version=2) => {
    start(candidate);
    const wait = event(reason);
    await tick();
    await wait;
    assert.equal((await frame(version)).hash, expected.hash, reason);
  };

  bundle.enabled = true;
  start(v1);
  await page.reload();
  const first = await frame(1);
  const initial = await cache(page);
  assert(initial.bucket >= 0 && initial.bucket < 10000);
  assert.equal(initial.hashes.length, 3);
  await page.screenshot({path:join(evidence,"webgpu-bundle-v1.png")});

  bundle.missing = tail;
  await retained(v2, "BE4 generation 1: HTTP 404", first, 1);
  const pending = await cache(page, hashes[1]);
  assert(initial.hashes.every(h=>pending.hashes.includes(h)), "failed download evicted active chunks");
  assert(pending.bytes <= 64 * 1024 * 1024 && pending.hashes.includes(hashes[1]));
  assert.equal(chunks().filter(h=>h===hashes[1]+".bechunk").length,1,"duplicate hash re-downloaded");
  bundle.missing = null;
  bundle.corrupt = tail;
  await retained(v2,"invalid BE4 chunk",first,1);
  assert.deepEqual(chunks(), [hashes[1]+".bechunk",tail], "stored bytes not reverified before reuse");

  bundle.corrupt = null;
  bundle.oversize = tail;
  await retained(v2,"oversized response",first,1);
  bundle.oversize = null;
  start(v2);
  await page.reload();
  const second = await frame(2);
  const resumed = [...chunks()];
  assert.deepEqual(resumed,[tail],"expected only final chunk after restart");
  assert.notEqual(first.hash, second.hash);
  assert.equal((await cache(page)).bucket,initial.bucket);
  await page.screenshot({path:join(evidence,"webgpu-bundle-v2.png")});
  start(null);
  const offline = event("BE4 generation 2: Failed to fetch");
  await page.reload();
  await offline;
  const restored = await frame(2);
  assert.equal(restored.hash,second.hash);
  await page.keyboard.press("2");
  const offlineCue = (await inspectAudio(page)).voices[0];
  assert.equal(offlineCue.left, 3072 / 32768, "missing bundled BE5 on offline restart");
  assert.equal(offlineCue.gain,0);

  await cache(page,"active");
  start(v2);
  const damaged = event("damaged BE4 offline chunk");
  await page.reload();
  await damaged;
  assert.equal((await frame(2)).hash,second.hash);
  assert.equal(chunks().length,0,"same-version repair should reuse verified chunks");
  await retained(make(3,old,0),"BE4 rollout deferred",second);
  assert.equal(chunks().length,0);
  await retained(v1,"stale BE4 version",second);
  await retained(make(2,old),"stale BE4 version",second);
  await retained({manifest:v2.manifest.replace("BE4:2:","BE4:3:")},"invalid BE4 signature",second);
  bundle.corrupt = sha(v1.text) + ".becat";
  await retained(make(3,old),"invalid BE4 catalog digest",second);
  bundle.corrupt = null;
  await retained(bundle.root(3,v1.text+"\n"),"invalid BE4 header",second);
  await retained(bundle.root(3,v1.text.replace("BE2:","BE3:")),"invalid BE4 dependency",second);
  await retained(bundle.root(3,v1.text.replace(/BE1:3:.+/, "BE1:3:../path")),"invalid BE4 chunk list",second);
  const invalid = Buffer.from(mesh);
  invalid.writeFloatLE(NaN, 0);
  await retained(make(3,[old[0],invalid,tile]),"invalid BE2 value",second);
  await retained(make(3,[old[0],mesh,Buffer.alloc(16)]),"invalid BE3 magic",second);
  await retained(make(3,[...old,Buffer.alloc(24)]),"invalid BE5 header",second);
  await retained(bundle.root(3,v2.text.replace("BE5:","BE4:")),"invalid BE4 dependency",second);
  const rollback = make(3,old);
  await page.evaluate(() => { globalThis.rejectUpload = true; });
  await retained(rollback,"failed to allocate BE4",second);
  assert.equal((await cache(page)).bucket, initial.bucket);
  // A new signed root may intentionally re-publish old content.
  await page.evaluate(() => { globalThis.frameLog = []; });
  await frame(2);
  start(rollback);
  await tick();
  const reverted = await frame(3);
  assert.equal(reverted.hash, first.hash);
  const draws = await page.evaluate(() => globalThis.frameLog);
  const states = [...new Set(draws.map(v=>v.join("/")))];
  assert.deepEqual(states, [
    [updated[0].readUIntBE(0,3),65536,256].join("/"),
    [old[0].readUIntBE(0,3),20,2].join("/"),
  ],"mixed generation was drawn");
  const trimmed = await cache(page);
  assert.deepEqual(trimmed, initial, "unreachable chunks were retained");
  await page.keyboard.press("Space");
  const revertedCue = (await inspectAudio(page)).voices.at(-1);
  assert.equal(revertedCue.frames,baseline[0].left.length,"four-line rollback did not restore baseline cue");
  await page.waitForTimeout(200);
  await page.keyboard.press("Space");
  await page.locator('canvas[data-state="paused"]').waitFor();
  const yaw = await page.evaluate(() => globalThis.yaw);
  assert(yaw > 0);
  start(make(4,updated));
  await tick();
  const hot = await frame(4);
  assert.equal(hot.yaw,yaw,"BE4 activation reset animation");
  await page.keyboard.press("2");
  const newCue = (await inspectAudio(page)).voices.at(-1);
  assert.equal(newCue.left,3072 / 32768);
  assert.deepEqual(bundle.unexpected,[],"bundle mode contacted an independent channel");
  await writeFile(join(evidence,"webgpu-bundle.json"),
    JSON.stringify({first,second,restored,reverted,resumed,states,pending,trimmed,yaw,hot,offlineCue,revertedCue,newCue}, null, 2));
  console.log("BE4 PASS: interrupted download, rehash + one chunk resume, offline, rollout, repair, GPU abort, atomic rollback, GC");
}
