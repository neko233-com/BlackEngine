// Hardware WebGPU verification: two-level BLAS/TLAS compute GI probe bake
// with instance transforms and per-instance masks on apple metal-3.
import {spawn} from "node:child_process";
import {createServer} from "node:http";
import fs from "node:fs";
import path from "node:path";
import {fileURLToPath} from "node:url";

const root = path.resolve(fileURLToPath(new URL("..", import.meta.url)));
const html = `<!doctype html><html><body><pre id=result>pending</pre><script type=module>
try {
  const {bakedGeometry} = await import("/web/geometry.mjs");
  const {createRtAccel, createRtSceneAccel, packParams, destroyRtAccel, destroyRtSceneAccel} = await import("/web/rt_accel.mjs");
  const adapter = await navigator.gpu.requestAdapter();
  const device = await adapter.requestDevice();
  device.pushErrorScope("validation");
  const scene = await (await fetch("/build/scene-check.bemesh")).arrayBuffer();
  const {vertices} = bakedGeometry(new Uint8Array(scene));
  const probes = 64, rays = 8;
  const blasA = await createRtAccel(device, vertices, {probes, rays});
  const blasB = await createRtAccel(device, vertices, {probes, rays});
  const instances = [
    {blas: 0, xform: [0, 0, 0, 1, 0], mask: 1},
    {blas: 1, xform: [0.75, 0, 0.25, 0.8, 1.5707963], mask: 2}
  ];
  const sceneAccel = await createRtSceneAccel(device, [blasA, blasB], instances, {probes, rays});
  const module = device.createShaderModule({code: await (await fetch("/web/rt_scene.wgsl")).text()});
  const info = await module.getCompilationInfo();
  const errors = info.messages.filter(m => m.type === "error");
  if (errors.length) throw Error("rt_scene: " + errors.map(e => e.lineNum + ":" + e.message).join(" | "));
  const pipeline = await device.createComputePipelineAsync({layout:"auto", compute:{module, entryPoint:"main"}});
  const current = device.createBuffer({size:probes*32, usage:GPUBufferUsage.STORAGE|GPUBufferUsage.COPY_DST|GPUBufferUsage.COPY_SRC});
  const readback = device.createBuffer({size:probes*32, usage:GPUBufferUsage.COPY_DST|GPUBufferUsage.MAP_READ});
  const bind = device.createBindGroup({layout:pipeline.getBindGroupLayout(0), entries:[
    {binding:0, resource:{buffer:sceneAccel.paramsBuffer}},
    {binding:1, resource:{buffer:sceneAccel.tlasNodeBuffer}},
    {binding:2, resource:{buffer:sceneAccel.instBuffer}},
    {binding:3, resource:{buffer:sceneAccel.blasNodeBuffer}},
    {binding:4, resource:{buffer:sceneAccel.blasIndexBuffer}},
    {binding:5, resource:{buffer:sceneAccel.blasTriBuffer}},
    {binding:6, resource:{buffer:sceneAccel.offsetBuffer}},
    {binding:7, resource:{buffer:current}},
  ]});
  async function bake(mask) {
    device.queue.writeBuffer(sceneAccel.paramsBuffer, 0, packParams({probes, rays, pad0:mask}));
    device.queue.writeBuffer(current, 0, new Float32Array(probes*8));
    const enc = device.createCommandEncoder();
    const p = enc.beginComputePass();
    p.setPipeline(pipeline); p.setBindGroup(0, bind); p.dispatchWorkgroups(Math.ceil(probes/64)); p.end();
    enc.copyBufferToBuffer(current,0,readback,0,readback.size);
    device.queue.submit([enc.finish()]);
    await readback.mapAsync(GPUMapMode.READ);
    const out = new Float32Array(readback.getMappedRange()).slice(); readback.unmap();
    return out;
  }
  const all = await bake(0), onlyA = await bake(1), onlyB = await bake(2);
  const err = await device.popErrorScope();
  if (err) throw Error("validation: " + err.message);
  const mean = a => { let s=0; for (let i=0;i<probes;i++) s+=a[i*8]+a[i*8+1]+a[i*8+2]; return s/probes; };
  const delta = (a,b) => { let s=0; for (let i=0;i<probes;i++) s+=Math.abs((a[i*8]+a[i*8+1]+a[i*8+2])-(b[i*8]+b[i*8+1]+b[i*8+2])); return s/probes; };
  const ok = sceneAccel.mode === "bvh2" && sceneAccel.tlas.nodes.length >= 1 &&
    mean(all) > 0.05 && delta(all, onlyA) > 0.001 && delta(all, onlyB) > 0.001 &&
    mean(onlyA) > 0.05 && mean(onlyB) > 0.05;
  destroyRtSceneAccel(sceneAccel); destroyRtAccel(blasA); destroyRtAccel(blasB);
  document.getElementById("result").textContent = JSON.stringify({
    ok, adapter: adapter.info.vendor + " " + adapter.info.architecture,
    mode: sceneAccel.mode, tlasNodes: sceneAccel.tlas.nodes.length,
    blases: 2, instances: 2, probes, rays,
    means: [mean(all), mean(onlyA), mean(onlyB)].map(v => +v.toFixed(5)),
    deltas: [delta(all,onlyA), delta(all,onlyB)].map(v => +v.toFixed(5)),
    fallbackReason: sceneAccel.fallbackReason
  });
} catch (e) { document.getElementById("result").textContent = JSON.stringify({ok:false, error:String(e)}); }
</script></body></html>`;

const server = createServer((req, res) => {
  if (req.url === "/") { res.writeHead(200, {"Content-Type": "text/html"}); res.end(html); return; }
  const file = path.join(root, decodeURIComponent((req.url || "/").split("?")[0]));
  if (!file.startsWith(root) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); res.end(); return; }
  const mime = {".mjs": "text/javascript", ".wgsl": "text/plain", ".bemesh": "application/octet-stream"}[path.extname(file)] || "text/plain";
  res.writeHead(200, {"Content-Type": mime}); res.end(fs.readFileSync(file));
});
await new Promise(r => server.listen(0, "127.0.0.1", r));
const port = server.address().port;
const tempDir = "/private/var/folders/65/1kr3ht5j0jg5lztngt1nq5lm0000gn/T/opencode/rt-scene-hw";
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
for (let i = 0; i < 120 && result === "pending"; i++) {
  const msg = await call("Runtime.evaluate", {expression: "document.getElementById('result').textContent", returnByValue: true});
  result = msg.result.result.value || "pending";
  if (result === "pending") await new Promise(r => setTimeout(r, 250));
}
ws.close(); proc.kill(); server.close();
console.log(result);
const parsed = JSON.parse(result);
if (!parsed.ok) process.exit(1);
