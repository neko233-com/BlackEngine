// Edge integration over the same origin/feed/key as the BPK1 regression.
// The only configuration change between profiles is the package selector.
import assert from "node:assert/strict";
import {writeFile} from "node:fs/promises";
import {join} from "node:path";
import {bank, inspectAudio} from "./verify-audio.mjs";

const chunkNames = asset => asset.split(":")[2].split(",").map(hash => hash + ".bechunk");

async function checkRecord(page, manifest, expected, damage = false) {
  const records = await page.evaluate(async ({manifest, damage}) => {
    const records = [];
    for (const {name} of await indexedDB.databases()) {
      if (!name.startsWith("blackengine-bundle-")) continue;
      const db = await new Promise((resolve, reject) => {
        const req = indexedDB.open(name);
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => reject(req.error);
      });
      const record = await new Promise((resolve, reject) => {
        const tx = db.transaction(["state","chunks"], damage ? "readwrite" : "readonly");
        const state = tx.objectStore("state");
        const index = state.get("index");
        const active = state.get("active");
        const pins = tx.objectStore("chunks").getAllKeys();
        index.onsuccess = () => {
          if (damage && index.result === manifest) state.delete("active");
        };
        tx.oncomplete = () => resolve(index.result === manifest ? {
          assets:active.result.assets.length, catalogBytes:active.result.catalog.length, pins:pins.result,
        } : null);
        tx.onabort = () => reject(tx.error);
      });
      db.close();
      if (record) records.push(record);
    }
    return records;
  }, {manifest, damage});
  assert.equal(records.length,1,"profile must have an isolated commit");
  const [record] = records;
  assert.deepEqual(record.pins, [...new Set(expected.flatMap(chunkNames).map(n => n.slice(0,-8)))].sort());
  assert.equal(record.assets,expected.length,"stored an unselected asset");
  assert(record.catalogBytes > 131072, "large catalog not exercised");
  return record;
}

export async function verifyGraph({page, bundle, mesh, tile, evidence, baseline}) {
  const sunset = bundle.asset("BE1", Buffer.from([245,76,42]));
  const moonlight = bundle.asset("BE1", Buffer.from([33,110,250]));
  const scene = bundle.asset("BE2", mesh);
  const detail = bundle.asset("BE3", tile);
  const cues = bundle.asset("BE5", bank(10240,true));
  const unusedPixels = Buffer.alloc(12 + 1024*512*4,255);
  unusedPixels.write("BTX1");
  unusedPixels.writeUInt32LE(1024,4);
  unusedPixels.writeUInt32LE(512,8);
  const unused = bundle.asset("BE3", unusedPixels);
  const nodes = [
    "A:courtyard:" + scene, "A:tile:" + detail, "P:world:tile,courtyard",
    "A:sunset:" + sunset, "A:moonlight:" + moonlight, "P:lit:courtyard,sunset", "P:quiet:lit,world",
    "A:cues:" + cues, "P:main:cues,quiet", "P:night:world,cues,moonlight",
    ...Array.from({length:256}, (_,i) => "A:spare" + i + ":" + unused),
  ];
  const graph = (n, name="main", rows=nodes) => bundle.root(n, ["BPK2:10000:" + name, ...rows].join("\n"));
  const first = graph(1);
  const selected = [sunset,scene,detail];
  const chunks = () => bundle.requests.filter(n=>n.endsWith(".bechunk"));
  const serve = publication => {
    bundle.current = publication;
    bundle.requests.length = 0;
  };
  const signal = reason => page.waitForEvent("console", {predicate:m=>m.text().includes(reason),timeout:10000});
  const tick = () => page.clock.fastForward(31000);
  async function frame(n) {
    const attrs = ["version","scene-version","texture-version","audio-version"].map(k=>'[data-'+k+'="'+n+'"]');
    await page.locator("canvas"+attrs.join("")).waitFor({timeout:10000});
    return page.evaluate(() => globalThis.captureFrame());
  }

  bundle.assetGroup = "quiet";
  serve(first);
  await page.reload();
  const quiet = await frame(1);
  const downloads = chunks();
  assert.deepEqual(downloads,selected.flatMap(chunkNames), "selected transfer order or closure");
  const quietCache = await checkRecord(page,first.manifest,selected);
  await page.screenshot({path:join(evidence,"webgpu-graph-quiet.png")});
  serve(null);
  const offline = signal("BE4 generation 1: Failed to fetch");
  await page.reload();
  await offline;
  assert.equal((await frame(1)).hash,quiet.hash);
  await page.keyboard.press("2");
  const silent = (await inspectAudio(page)).voices;
  assert.equal(silent.length,baseline[1]?.id === 2 ? 1 : 0);
  if (silent.length) assert.equal(silent[0].frames,baseline[1].left.length);
  const rejected = [];
  async function reject(candidate, reason, expected=[]) {
    serve(candidate);
    const wait = signal(reason);
    await tick();
    await wait;
    assert.equal((await frame(1)).hash,quiet.hash,reason);
    assert.deepEqual(chunks(),expected,reason);
    rejected.push(reason);
  }
  await reject(bundle.catalog(2,[Buffer.from([2,3,4]),mesh,tile]),"named package requires BPK2");
  await reject(graph(2,"night",nodes.filter(s => !s.startsWith("P:quiet:") && !s.startsWith("P:main:"))),
    "missing or incomplete BPK2 package");
  await reject(graph(2,"world"),"missing or incomplete BPK2 package");
  await reject(graph(2,"main",[...nodes,"P:dupe:night,quiet"]),"conflicting BPK2 assets");
  await reject(graph(2,"main",[...nodes,"P:forward:next","P:next:main"]),"unknown BPK2 reference");
  await reject(graph(2,"main",[...nodes,"A:bad:BE3:16:"+sunset.split(":")[2]]),"conflicting BE4 chunk lengths");
  await reject(bundle.root(2,first.text+"\n"),"invalid BE4 header");
  await reject(bundle.root(2,first.text.padEnd(262145,".")),"oversized response");
  await reject(graph(1,"night"),"stale BE4 version");
  const v2 = graph(2,"main",nodes.map(s => s === "P:lit:courtyard,sunset" ? "P:lit:courtyard,moonlight" : s));
  bundle.corrupt = chunkNames(moonlight)[0];
  await reject(v2,"invalid BE4 chunk",[bundle.corrupt]);
  bundle.corrupt = null;
  await checkRecord(page,first.manifest,selected);
  serve(v2);
  await tick();
  const switched = await frame(2);
  assert.notEqual(switched.hash,quiet.hash,"selected tint not visible on GPU");
  assert.deepEqual(chunks(),chunkNames(moonlight));

  // Simulate a lost offline record. The separate signed floor must still
  // reject rollback, and a retry at the same digest can reuse verified pins.
  await checkRecord(page,v2.manifest,[moonlight,scene,detail],true);
  serve(first);
  const stale = signal("stale BE4 version");
  await page.reload();
  await stale;
  await frame(0);
  assert.deepEqual(chunks(),[]);
  serve(v2);
  await tick();
  assert.equal((await frame(2)).hash,switched.hash);
  assert.deepEqual(chunks(),[]);

  // Return to the pre-existing BPK1 profile (generation 4), then follow two
  // signed defaults without changing the installed configuration.
  bundle.assetGroup = "";
  const main = graph(5);
  serve(main);
  await page.reload();
  assert.equal((await frame(5)).hash,quiet.hash);
  await page.keyboard.press("2");
  const remote = (await inspectAudio(page)).voices.at(-1);
  assert.equal(remote.left,5120/32768);
  assert.equal(remote.gain,0);
  await checkRecord(page,main.manifest,[...selected,cues]);
  const night = graph(6,"night");
  serve(night);
  await tick();
  const latest = await frame(6);
  assert.equal(latest.hash,switched.hash);
  const incremental = chunks();
  assert.deepEqual(incremental,chunkNames(moonlight), "unchanged shared chunks transferred");
  const nightCache = await checkRecord(page,night.manifest,[moonlight,scene,detail,cues]);
  await page.screenshot({path:join(evidence,"webgpu-graph-night.png")});
  serve(null);
  const restore = signal("BE4 generation 6: Failed to fetch");
  await page.reload();
  await restore;
  assert.equal((await frame(6)).hash,latest.hash);
  bundle.assetGroup = "quiet";
  const old = signal("BE4 generation 2: Failed to fetch");
  await page.reload();
  await old;
  assert.equal((await frame(2)).hash,switched.hash);
  assert.deepEqual(bundle.unexpected,[]);
  await writeFile(join(evidence,"webgpu-graph.json"), JSON.stringify({
    quiet,switched,latest,downloads,incremental,quietCache,nightCache,silent,remote,rejected,
  }, null, 2));
  console.log("BPK2 PASS: large signed graph, selector isolation, selective transfer, offline, repair, default upgrade");
}
