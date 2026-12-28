// Interop gate: actual public key + feed from one of the reference graphs.
// Never load signing material or replace the generated updates.json in this test.
import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {createServer} from "node:http";
import {createRequire} from "node:module";
import {join} from "node:path";
import {readFile, mkdir, writeFile} from "node:fs/promises";
import {decodeBank} from "./audio.mjs";

const {chromium} = createRequire(import.meta.url)("playwright-core");
const release = process.argv[2];
if (!release) throw Error("Pass a directory containing public.der and feed/bundle.txt");
const feed = join(release,"feed");
const [,version,hash] = (await readFile(join(feed,"bundle.txt"),"ascii")).split(":");
assert.match(hash,/^[a-f0-9]{64}$/);
const lines = (await readFile(join(feed,hash+".becat"),"ascii")).split("\n");
assert.equal(lines[0],"BPK2:10000:main");
const names = new Map(lines.slice(1).filter(line=>line.startsWith("A:")).map(line=>{
  const [,id,,,hashes] = line.split(":");
  return [id,hashes.split(",").map(h=>h+".bechunk")];
}));
const array = names.has("warm") && names.has("cool");
const behavior = names.has("arena") && names.has("alternate");
// Both behavior fixtures share the same package/asset IDs.
const models = process.argv[3] === "--models";
if (models) assert(behavior,"expected the models graph");
const graph = models ? "assets/models.graph.json" : behavior ? "assets/behavior.graph.json" : array ? "assets/layers.graph.json" : "assets/player.graph.json";
const root = models ? "build/web/models" : behavior ? "build/web/behavior" : array ? "build/web/layers" : "build/web";
const profiles = behavior
  ? [["main",["sunset","arena","warm","cues"]],["night",["sunset","alternate","warm","cues"]]]
  : array
  ? [["main",["sunset","courtyard","warm","cues"]],["night",["sunset","courtyard","cool","cues"]]]
  : [["quiet",["sunset","courtyard","tile"]],["night",["moonlight","courtyard","tile","cues"]]];
const types = {mjs:"text/javascript", html:"text/html", wasm:"application/wasm", json:"application/json",
  wgsl:"text/plain", betex:"application/octet-stream", beaudio:"application/octet-stream", bemesh:"application/octet-stream"};
let dir, offline;
const requests = [];
const server = createServer(async (req,res) => {
  res.setHeader("Cache-Control","no-store");
  const file = req.url === "/" ? "index.html" : req.url.slice(1);
  try {
    if (/^feed\/(bundle\.txt|[a-f0-9]{64}\.(bechunk|becat))$/.test(file)) {
      if (offline) return res.destroy();
      requests.push(file.slice(5));
      return res.end(await readFile(join(release,file)));
    }
    const type = types[file.split(".").pop()];
    if (type && /^[a-z_-]+\.[a-z]+$/.test(file)) {
      const data = await readFile(join(dir,file));
      return res.writeHead(200,{"Content-Type":type}).end(data);
    }
  } catch { /* missing test file */ }
  res.writeHead(404).end();
});
const browser = await chromium.launch({channel:"msedge",headless:true});
try {
  await mkdir(root,{recursive:true});
  await new Promise(resolve => server.listen(0,"127.0.0.1",resolve));
  const url = "http://127.0.0.1:"+server.address().port+"/";
  const page = await browser.newPage({viewport:{width:1280,height:720},reducedMotion:"reduce"});
  const evidence = {};
  const ready = async () => {
    const states = ["","scene-","texture-","audio-"].map(k=>'[data-'+k+'version="'+version+'"]');
    await page.locator("canvas"+states.join("")).waitFor({timeout:10000});
    assert.equal(await page.evaluate(async () => (await navigator.gpu.requestAdapter()).info.isFallbackAdapter),false);
  };
  let previous;
  for (const [group,ids] of profiles) {
    dir = join(root,"published-"+group);
    execFileSync(process.env.WANG_EXE || (process.platform==="win32"?"../wang/target/release/wang.exe":"../wang/target/release/wang"),
    ["run","tools/be.wang","--","web-fixture","graph",graph,group,dir,url+"feed/",join(release,"public.der")],
      {stdio:"inherit",windowsHide:true});
    assert.equal(JSON.parse(await readFile(join(dir,"updates.json"))).assetGroup,group);
    const baseline = decodeBank(await readFile(join(dir,"base.beaudio")));
    if (group === "quiet") assert.equal(baseline[0].left.length,1);
    else assert.equal(baseline.length,2);
    requests.length = 0;
    offline = false;
    await page.goto(url);
    await ready();
    if (behavior) assert.equal(await page.locator("canvas").getAttribute("data-behavior"),group==="main"?"10":"30");
    const chunks = requests.filter(n=>n.endsWith(".bechunk"));
    assert.deepEqual(chunks,[...new Set(ids.flatMap(id=>names.get(id)))]);
    const screenshot = await page.screenshot({path:join(root,"webgpu-published-"+group+".png")});
    assert(screenshot.length > 6000);
    if (previous) assert(!screenshot.equals(previous),"named profile did not change the rendered image");
    previous = screenshot;
    offline = true;
    const failure = page.waitForEvent("console",{predicate:m=>m.text().includes("BE4 generation "+version+": Failed to fetch"),timeout:10000});
    await page.reload();
    await failure;
    await ready();
    assert(screenshot.equals(await page.screenshot()),"offline frame mismatch");
    evidence[group] = {version,ids,chunks,offline:true,baseClips:baseline.map(c=>c.left.length)};
  }
  await writeFile(join(root,"webgpu-graph-published.json"),JSON.stringify(evidence,null,2));
  console.log("Published BPK2 PASS:",graph,"distinct renders, exact selected chunks, offline parity");
} finally {
  await browser.close();
  server.close();
}
