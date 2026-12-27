// Real headless browser + GPU readback: opt-in ?watch=assets refreshes the
// uploaded base.betex after the served bytes change, and the visible center
// pixel changes with it. Uses mocked HTTP routes and local Chromium only.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {readFile} from "node:fs/promises";
import {createRequire} from "node:module";

const {chromium} = createRequire(import.meta.url)(process.env.PLAYWRIGHT_CORE || "playwright-core");
const origin = "https://localhost";
// Vertex layout: pos3 normal3 color pivot3 material. White material layer 1
// samples the 1x1 base.betex, so replacing that texture changes the pixel.
const scene = Buffer.from(new Float32Array([
  1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1,
  0,0,-1,0, 1,
  ...[[-1,-1],[1,-1],[0,1]].flatMap(([x,y]) => [x,y,0, 0,0,1, 0xffffff, 0,0,0, 1]),
]).buffer);
const digest = createHash("sha256").update(scene).digest("hex");
const html = (await readFile(new URL("./index.html", import.meta.url), "utf8"))
  .replace("<canvas ", '<canvas data-base-scene="' + digest + '" ');
const white = Buffer.from("425458310100000001000000ffffffff", "hex");
const green = Buffer.from("42545831010000000100000000ff00ff", "hex");
let servedTexture = white;
const assets = new Map([
  ["/", ["text/html", html]],
  ["/probe", ["text/html", "<!doctype html>"]],
  ["/updates.json", ["application/json", "null"]],
  ["/base.bemesh", ["application/octet-stream", scene]],
  ["/base.betex", ["application/octet-stream", () => servedTexture]],
  ["/base.beaudio", ["application/octet-stream", Buffer.from("42414b3180bb000001000000010000000100000000000000", "hex")]],
]);
for (const name of ["player","graphics","updates","geometry","audio","behavior","webgl2","asset_cache","texture_runtime","media"]) {
  assets.set("/" + name + ".mjs", ["text/javascript", await readFile(new URL("./" + name + ".mjs", import.meta.url))]);
}
assets.set("/player.wgsl", ["text/plain", await readFile(new URL("./player.wgsl", import.meta.url))]);

async function centerPixel(page) {
  const png = await page.screenshot();
  return page.evaluate(async bytes => {
    const image = await createImageBitmap(new Blob([bytes], {type:"image/png"}));
    const ctx = new OffscreenCanvas(1,1).getContext("2d");
    ctx.drawImage(image, -image.width/2, -image.height/2);
    return [...ctx.getImageData(0,0,1,1).data];
  }, new Uint8Array(png));
}

const browser = await chromium.launch({headless:true, args:[
  "--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader",
  "--enable-unsafe-webgpu","--use-webgpu-adapter=swiftshader",
]});
const results = {};
try {
  const context = await browser.newContext({offline:true, viewport:{width:320,height:180}});
  const errors = [];
  await context.route("**/*", route => {
    const url = new URL(route.request().url());
    const asset = url.origin === origin && assets.get(url.pathname);
    if (!asset) {
      if (url.origin !== origin || !["/app-icon.png","/favicon.ico"].includes(url.pathname)) errors.push(url.href);
      return route.abort();
    }
    const body = typeof asset[1] === "function" ? asset[1]() : asset[1];
    return route.fulfill({contentType:asset[0], body});
  });
  const probe = await context.newPage();
  await probe.goto(origin + "/probe");
  const hasGpu = await probe.evaluate(async () => !!await navigator.gpu?.requestAdapter());
  await probe.close();
  async function check(name, query) {
    servedTexture = white;
    const page = await context.newPage();
    page.on("pageerror", err => errors.push(err.message));
    await page.goto(origin + "/" + query);
    await page.waitForSelector('canvas[data-state="playing"], canvas[data-state="failed"]', {timeout:8000});
    const state = await page.locator("canvas").evaluate(c => ({...c.dataset}));
    assert.equal(state.state, "playing", await page.locator("output").textContent());
    const before = await centerPixel(page);
    assert(before[0] > 20 && before[1] > 20 && before[2] > 20, "initial texture should be bright grayscale: " + before);
    assert(Math.abs(before[0] - before[1]) < 12 && Math.abs(before[1] - before[2]) < 12, "initial expected white-ish: " + before);
    servedTexture = green;
    await page.waitForFunction(() => document.querySelector("canvas").dataset.textureVersion !== "0", null, {timeout:6000});
    await page.waitForTimeout(120);
    const after = await centerPixel(page);
    assert(after[1] > after[0] + 40 && after[1] > after[2] + 40, "texture swap should turn center green: " + after);
    const version = await page.locator("canvas").evaluate(c => c.dataset.textureVersion);
    results[name] = {before, after, version, graphics: state.graphics};
    await page.close();
  }
  await check("webgl2", "?graphics=webgl2&watch=assets");
  if (hasGpu) await check("webgpu", "?graphics=webgpu&watch=assets");
  else results.webgpu = "skipped: no adapter";
  assert.deepEqual(errors, []);
  console.log(JSON.stringify(results));
} finally {
  await browser.close();
}
