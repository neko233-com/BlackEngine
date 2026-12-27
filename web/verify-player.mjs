import {readFile,stat} from "node:fs/promises";
import {createHash} from "node:crypto";
import {join} from "node:path";
import {pathToFileURL} from "node:url";
import assert from "node:assert/strict";
import {bakedGeometry, checkAtlas, checkEmbedded, decodeTexture, geometry, material, sceneLimit, BEM3_MAX_TRIANGLES} from "./geometry.mjs";
import {decodeBank} from "./audio.mjs";
import {updateConfig} from "./updates.mjs";
import {decodeGeometry, decodePage} from "./virtual_geometry.mjs";

const dir = process.argv[2] || "dist/web";
const load = name => readFile(join(dir, name));
const html = await readFile(join(dir,"index.html"),"utf8");
const [canvas] = html.match(/<canvas [^>]*>/g) ?? [];
assert(canvas,"missing canvas");
const attr=name=>canvas.match(new RegExp(' data-'+name+'="([^"]*)"'))?.[1];
const identity={game:attr("game"),applicationId:attr("application-id"),appVersion:attr("app-version"),appBuild:attr("app-build"),updateProtocol:attr("update-protocol")};
const config=updateConfig(identity,JSON.parse(await load("updates.json")));
const presentationDigest=attr("presentation");
if(presentationDigest!==undefined) {
  const {presentationConfig}=await import("./presentation.mjs");
  const {openPresentationRuntime}=await import("./presentation-wasm.mjs");
  async function checked(name,limit,digest) {
    assert(typeof digest==="string" && /^[0-9a-f]{64}$/.test(digest),`invalid ${name} digest`);
    assert((await stat(join(dir,name))).size<=limit,`oversized ${name}`);
    const content=await load(name);
    assert.equal(createHash("sha256").update(content).digest("hex"),digest,`${name} digest mismatch`);
    return content;
  }
  const packageData=JSON.parse(await checked("presentation.json",4096,presentationDigest));
  presentationConfig(identity,packageData.feed);
  const wasm=await checked("presentation-embed.wasm",12*1024*1024,packageData.runtimeSha256);
  const archive=await checked("presentation.wanglib",2*1024*1024,packageData.archiveSha256);
  const presentation=await openPresentationRuntime(wasm,archive);
  try { assert.equal(presentation.frame(0,0,0,"en"),null); }
  finally { presentation.close(); }
}
async function initialScene() {
  if (!canvas.includes("data-base-scene")) return geometry(await load("wang_wasm.wasm"),await load("bundle.json"));
  const digest = canvas.match(/<canvas data-base-scene="([a-f0-9]{64})"/)?.[1];
  assert(digest, "invalid base.bemesh marker");
  assert((await stat(join(dir,"base.bemesh"))).size <= sceneLimit,"oversized base.bemesh");
  const bytes = await load("base.bemesh");
  assert.equal(createHash("sha256").update(bytes).digest("hex"),digest,"base.bemesh digest mismatch");
  console.log("base.bemesh: bytes=%d sha256=%s",bytes.length,digest);
  return bakedGeometry(bytes);
}
const {vertices, maxLayer, behavior} = await initialScene();
const sprites = canvas.includes(" data-sprites ");
if (identity.game) {
  assert.match(html,/<title>[^<]+<\/title>/);
  console.log("Project: %s version=%s build=%s",identity.applicationId,identity.appVersion,identity.appBuild);
  const bytes=await load("gameplay.wasm");
  assert(bytes.length<=32*1024*1024);
  assert.equal(createHash("sha256").update(bytes).digest("hex"),identity.game);
  const {createGame}=await import(pathToFileURL(join(dir,"game.mjs")));
  const session=await createGame(bytes,sprites);
  const out=new Float32Array(68);
  try {
    for (const value of [1,2,3,4,0]) session.speed(value);
    session.frame(0,0,out);
    assert(out.every(Number.isFinite));
    if (sprites) {
      const [,w,h] = canvas.match(/<canvas [^>]*width="(\d+)" height="(\d+)"/);
      const batch = new Float32Array(8192);
      const count = session.batch(Number(w),Number(h),batch);
      assert.deepEqual([...batch.slice(0,4)],[0.5,0.5,1,1],"first sprite must cover the screen");
      console.log("Wang sprites ABI OK: gameplay.wasm bytes=%d level=%d sprites=%d",bytes.length,out[3],count);
    } else console.log("Wang project ABI OK: gameplay.wasm bytes=%d score=%d targets=%d",bytes.length,out[1],out[3]);
  } finally {session.close();}
}
const embedded = decodeTexture(await load("base.betex"));
if (sprites) checkAtlas(embedded);
checkEmbedded(maxLayer, embedded, config);
const {width, height, layers} = embedded;
const clips = decodeBank(await load("base.beaudio"));
assert(vertices.length <= BEM3_MAX_TRIANGLES * 33, "too many triangles");
assert(vertices.every(value => Math.abs(value) <= 16777215), "geometry outside GPU stream bounds");
const colors = new Set();
let animated = 0;
for (let i = 0; i < vertices.length; i += 11) {
  const color = vertices[i + 6];
  assert(Number.isInteger(color) && color >= 0 && color <= 0xffffff);
  colors.add(color);
  if (material(vertices[i + 10]) & 1) animated++;
}
console.log("Wang scene OK: triangles=%d animated=%d colors=%d texture=%dx%dx%d cues=%d states=%d",
  vertices.length / 33, animated / 3, colors.size, width, height, layers, clips.length, behavior?.rows.size ?? 0);
try {
  const manifest = JSON.parse(await readFile(join(dir, "virtual-geometry.json"), "utf8"));
  assert.equal(manifest.format, "blackengine.vg/1", "virtual geometry manifest format");
  assert(Array.isArray(manifest.pages) && manifest.pages.length > 0, "virtual geometry pages");
  let clusters = 0, pageBytes = 0;
  for (const row of manifest.pages) {
    assert(Number.isInteger(row.id) && row.id >= 1, "page id");
    assert(Number.isInteger(row.clusterCount) && row.clusterCount >= 1, "page cluster count");
    const bytes = await load("page-" + row.id + ".vgp");
    assert.equal(bytes.length, row.bytes, "page byte length");
    const decoded = decodePage(new Uint8Array(bytes));
    assert.equal(decoded.page.id, row.id, "page id mismatch");
    assert.equal(decoded.page.clusterCount, row.clusterCount, "page cluster count mismatch");
    assert.equal(decoded.page.clusterStart, row.clusterStart, "page cluster start mismatch");
    assert.equal(decoded.page.triStart, row.triStart, "page triangle start mismatch");
    assert.equal(decoded.page.triEnd, row.triEnd, "page triangle end mismatch");
    clusters += decoded.clusters.length;
    pageBytes += bytes.length;
  }
  assert.equal(clusters, manifest.clusters, "virtual geometry cluster total");
  const geometry = decodeGeometry(new Uint8Array(await load("virtual-geometry.bin")));
  console.log("Virtual geometry OK: clusters=%d pages=%d bytes=%d triangles=%d vertices=%d",
    clusters, manifest.pages.length, pageBytes, geometry.indexCount / 3, geometry.vertexCount);
} catch (error) {
  if (error?.code !== "ENOENT") throw error;
}
