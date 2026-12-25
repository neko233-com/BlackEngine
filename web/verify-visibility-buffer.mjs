// Hardware WebGPU verification of cluster raster -> visibility buffer ->
// 8x8 tile visibility mask -> deferred resolve using the baked VG fixture.
import {spawn} from "node:child_process";
import {createServer} from "node:http";
import fs from "node:fs";
import path from "node:path";
import {fileURLToPath} from "node:url";

const root = path.resolve(fileURLToPath(new URL("..", import.meta.url)));
const html = `<!doctype html><html><body><canvas id=c width=192 height=108></canvas><pre id=result>pending</pre><script type=module>
try {
  const vgMod = await import("/web/virtual_geometry.mjs");
  const vbMod = await import("/web/visibility_buffer.mjs");
  const adapter = await navigator.gpu.requestAdapter();
  const device = await adapter.requestDevice();
  const format = navigator.gpu.getPreferredCanvasFormat();
  const canvas = document.getElementById("c");
  const context = canvas.getContext("webgpu");
  context.configure({device, format, alphaMode: "opaque"});
  const manifest = await (await fetch("/build/vg-player/virtual-geometry.json")).json();
  const loadPage = async id => new Uint8Array(await (await fetch("/build/vg-player/page-" + id + ".vgp")).arrayBuffer());
  const baked = await vgMod.loadBakedClusters(manifest, loadPage, {geometry: true});
  const geometry = vgMod.decodeGeometry(new Uint8Array(await (await fetch("/build/vg-player/virtual-geometry.bin")).arrayBuffer()));
  const cullCode = await (await fetch("/web/virtual-geometry.wgsl")).text();
  const vg = await vgMod.createVirtualGeometryPipeline(device, format, cullCode, {baked: true});
  vg.upload(baked.clusters, geometry);
  const camera = vgMod.frameCamera(baked.clusters, 192 / 108);
  const target = device.createTexture({size: [192, 108], format,
    usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC});
  const vb = await vbMod.createVisibilityBuffer(device, format, await vbMod.defaultShader("/web/visibility_buffer.wgsl"), {
    width: 192, height: 108, cameraBuffer: vg.uniform, visibleIds: vg.buffers.ids,
  });
  const encoder = device.createCommandEncoder();
  // 1. Compute cluster cull -> visibleIds + indirect draws.
  device.queue.writeBuffer(vg.buffers.params, 0, vgMod.packCamera(camera, 1.0e12, vg.count));
  device.queue.writeBuffer(vg.buffers.clusters, 0, vgMod.packClusters(vg.clusters));
  device.queue.writeBuffer(vg.buffers.count, 0, new Uint32Array([0]));
  device.queue.writeBuffer(vg.buffers.draws, 0, new Uint8Array(vg.count * 20));
  device.queue.writeBuffer(vg.uniform, 0, vgMod.frameViewProj(camera));
  const cull = encoder.beginComputePass();
  cull.setPipeline(vg.compute);
  cull.setBindGroup(0, vg.bindGroup);
  cull.dispatchWorkgroups(Math.ceil(vg.count / 64));
  cull.end();
  // 2. Cluster raster to visibility buffer + 8x8 tile mask + deferred resolve.
  vb.encode(encoder, {vg, cameraData: vgMod.frameViewProj(camera),
    targetView: target.createView(), load: false});
  device.queue.submit([encoder.finish()]);
  const mask = await vb.readMask();
  const occupied = mask.filter(v => v > 0).length;
  const total = mask.length;
  const pixels = new Uint8Array(192 * 108 * 4);
  const readback = device.createBuffer({size: pixels.length, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
  const copy = device.createCommandEncoder();
  copy.copyTextureToBuffer({texture: target}, {buffer: readback, bytesPerRow: 192 * 4}, {width: 192, height: 108});
  device.queue.submit([copy.finish()]);
  await readback.mapAsync(GPUMapMode.READ);
  pixels.set(new Uint8Array(readback.getMappedRange()));
  readback.unmap(); readback.destroy();
  const first = [pixels[0], pixels[1], pixels[2], pixels[3]];
  const bgRgb = format === "bgra8unorm" ? [56, 33, 21] : [21, 33, 56];
  let nonBackground = 0;
  for (let i = 0; i < pixels.length; i += 4) {
    if (pixels[i] !== bgRgb[0] || pixels[i + 1] !== bgRgb[1] || pixels[i + 2] !== bgRgb[2]) nonBackground++;
  }
  const clusterCount = vg.count, triCount = geometry.indexCount / 3;
  vb.destroy(); vg.destroyBuffers(); device.destroy();
  document.getElementById("result").textContent = JSON.stringify({
    ok: occupied > 0 && nonBackground > 0 && clusterCount > 0,
    adapter: adapter.info.vendor + " " + adapter.info.architecture,
    format, first, clusters: clusterCount, triangles: triCount,
    tiles: total, occupiedTiles: occupied, nonBackgroundPixels: nonBackground,
  });
} catch (e) { document.getElementById("result").textContent = JSON.stringify({ok: false, error: String(e)}); }
</script></body></html>`;

const server = createServer((req, res) => {
  if (req.url === "/") { res.writeHead(200, {"Content-Type": "text/html"}); res.end(html); return; }
  const file = path.join(root, decodeURIComponent((req.url || "/").split("?")[0]));
  if (!file.startsWith(root) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    res.writeHead(404); res.end(); return;
  }
  const mime = {".mjs": "text/javascript", ".wgsl": "text/plain", ".json": "application/json",
    ".bin": "application/octet-stream", ".vgp": "application/octet-stream"}[path.extname(file)] || "text/plain";
  res.writeHead(200, {"Content-Type": mime}); res.end(fs.readFileSync(file));
});
await new Promise(r => server.listen(0, "127.0.0.1", r));
const port = server.address().port;
const tempDir = "/private/var/folders/65/1kr3ht5j0jg5lztngt1nq5lm0000gn/T/opencode/vb-hw";
fs.rmSync(tempDir, {recursive: true, force: true}); fs.mkdirSync(tempDir, {recursive: true});
const chrome = process.env.CHROME_EXE || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const proc = spawn(chrome, ["--headless=new", "--no-sandbox", "--enable-unsafe-webgpu", "--use-angle=metal",
  "--remote-debugging-port=0", "--user-data-dir=" + tempDir, `http://127.0.0.1:${port}/`],
  {stdio: ["ignore", "ignore", "pipe"]});
let buf = "";
const wsUrl = await new Promise((res, rej) => {
  const timer = setTimeout(() => rej(new Error("Chrome DevTools timeout")), 15000);
  proc.stderr.on("data", d => { buf += d; const m = buf.match(/DevTools listening on (ws:\/\/[^\s]+)/);
    if (m) { clearTimeout(timer); res(m[1]); } });
});
const debugPort = new URL(wsUrl).port;
const targets = await (await fetch(`http://127.0.0.1:${debugPort}/json`)).json();
const ws = new WebSocket(targets.find(t => t.type === "page").webSocketDebuggerUrl);
await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
let id = 0; const pending = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); } };
const call = (method, params = {}) => new Promise(res => { const i = ++id; pending.set(i, res); ws.send(JSON.stringify({id: i, method, params})); });
await call("Runtime.enable");
let result = "pending";
for (let i = 0; i < 120; i++) {
  const r = await call("Runtime.evaluate", {expression: 'document.getElementById("result").textContent', returnByValue: true});
  result = r.result?.result?.value;
  if (result && result !== "pending") break;
  await new Promise(r => setTimeout(r, 250));
}
console.log(result);
ws.close(); proc.kill("SIGKILL"); server.close();
const parsed = JSON.parse(result);
if (!parsed.ok) process.exit(1);
