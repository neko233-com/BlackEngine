// Hardware WebGPU verification: BVH acceleration structure + compute ray-traced
// GI probes + temporal neighborhood-clamped denoising on apple metal-3.
import {spawn} from "node:child_process";
import {createServer} from "node:http";
import fs from "node:fs";
import path from "node:path";
import {fileURLToPath} from "node:url";

const root = path.resolve(fileURLToPath(new URL("..", import.meta.url)));
const html = `<!doctype html><html><body><pre id=result>pending</pre><script type=module>
try {
  const {bakedGeometry} = await import("/web/geometry.mjs");
  const {createRtAccel, packParams, destroyRtAccel} = await import("/web/rt_accel.mjs");
  const adapter = await navigator.gpu.requestAdapter();
  const device = await adapter.requestDevice();
  device.pushErrorScope("validation");
  const scene = await (await fetch("/build/scene-check.bemesh")).arrayBuffer();
  const {vertices} = bakedGeometry(new Uint8Array(scene));
  const probes = 256, rays = 16;
  const accel = await createRtAccel(device, vertices, {probes, rays});
  const probeModule = device.createShaderModule({code: await (await fetch("/web/rt_probe.wgsl")).text()});
  const denoiseModule = device.createShaderModule({code: await (await fetch("/web/temporal_gi.wgsl")).text()});
  for (const [mod, label] of [[probeModule,"rt_probe"],[denoiseModule,"temporal_gi"]]) {
    const info = await mod.getCompilationInfo();
    const errors = info.messages.filter(m => m.type === "error");
    if (errors.length) throw Error(label + ": " + errors.map(e => e.lineNum + ":" + e.message).join(" | "));
  }
  const probePipeline = await device.createComputePipelineAsync({layout:"auto", compute:{module:probeModule, entryPoint:"main"}});
  const denoisePipeline = await device.createComputePipelineAsync({layout:"auto", compute:{module:denoiseModule, entryPoint:"main"}});
  const current = device.createBuffer({size:probes*32, usage:GPUBufferUsage.STORAGE|GPUBufferUsage.COPY_DST|GPUBufferUsage.COPY_SRC});
  const history = device.createBuffer({size:probes*32, usage:GPUBufferUsage.STORAGE|GPUBufferUsage.COPY_DST|GPUBufferUsage.COPY_SRC});
  const tParams = device.createBuffer({size:16, usage:GPUBufferUsage.UNIFORM|GPUBufferUsage.COPY_DST});
  for (const [name, value] of [["paramsBuffer",accel.paramsBuffer],["nodeBuffer",accel.nodeBuffer],["indexBuffer",accel.indexBuffer],["triBuffer",accel.triBuffer],["current",current],["history",history],["tParams",tParams]]) if (!value) throw Error("missing GPU buffer: " + name);
  const probeBind = device.createBindGroup({layout:probePipeline.getBindGroupLayout(0), entries:[
    {binding:0, resource:{buffer:accel.paramsBuffer}},
    {binding:1, resource:{buffer:accel.nodeBuffer}},
    {binding:2, resource:{buffer:accel.indexBuffer}},
    {binding:3, resource:{buffer:accel.triBuffer}},
    {binding:4, resource:{buffer:current}},
  ]});
  const denoiseBind = device.createBindGroup({layout:denoisePipeline.getBindGroupLayout(0), entries:[
    {binding:0, resource:{buffer:tParams}},
    {binding:1, resource:{buffer:current}},
    {binding:2, resource:{buffer:history}},
  ]});
  const readback = device.createBuffer({size:probes*32, usage:GPUBufferUsage.COPY_DST|GPUBufferUsage.MAP_READ});
  async function readHistory() {
    const enc = device.createCommandEncoder();
    enc.copyBufferToBuffer(history, 0, readback, 0, readback.size);
    device.queue.submit([enc.finish()]);
    await readback.mapAsync(GPUMapMode.READ);
    const out = new Float32Array(readback.getMappedRange()).slice();
    readback.unmap();
    return out;
  }
  const deltas = [], means = [], dbg = [], rawDeltas = []; let prevRaw = null;
  let previous = null, alpha = 65536;
  for (let frame = 0; frame < 4; frame++) {
    const sunIntensity = frame % 2 ? 1.0 : 0.2;
    device.queue.writeBuffer(accel.paramsBuffer, 0, packParams({probes, rays, sunIntensity}));
    device.queue.writeBuffer(current, 0, new Float32Array(probes * 8));
    device.queue.writeBuffer(tParams, 0, new Uint32Array([probes, alpha, 0, 0]));
    const enc = device.createCommandEncoder();
    const p = enc.beginComputePass();
    p.setPipeline(probePipeline); p.setBindGroup(0, probeBind); p.dispatchWorkgroups(Math.ceil(probes/64)); p.end();
    const d = enc.beginComputePass();
    d.setPipeline(denoisePipeline); d.setBindGroup(0, denoiseBind); d.dispatchWorkgroups(Math.ceil(probes/64)); d.end();
    device.queue.submit([enc.finish()]);
    alpha = 16384;
    const raw = await (async () => { const e = device.createCommandEncoder(); e.copyBufferToBuffer(current,0,readback,0,readback.size); device.queue.submit([e.finish()]); await readback.mapAsync(GPUMapMode.READ); const v = new Float32Array(readback.getMappedRange()).slice(); readback.unmap(); return v; })();
    let inDelta = 0; if (prevRaw) for (let i = 0; i < probes; i++) inDelta += Math.abs((raw[i*8]+raw[i*8+1]+raw[i*8+2]) - (prevRaw[i*8]+prevRaw[i*8+1]+prevRaw[i*8+2]));
    rawDeltas.push(inDelta / probes); prevRaw = raw;
    const values = await readHistory();
    let sum = 0, delta = 0;
    for (let i = 0; i < probes; i++) {
      const l = values[i*8] + values[i*8+1] + values[i*8+2];
      sum += l;
      if (previous) delta += Math.abs(l - (previous[i*8] + previous[i*8+1] + previous[i*8+2]));
    }
    var maxDelta = 0, changed = 0;
    if (previous) for (let i = 0; i < probes; i++) { const d = Math.abs((values[i*8]+values[i*8+1]+values[i*8+2]) - (previous[i*8]+previous[i*8+1]+previous[i*8+2])); if (d > 0.0001) changed++; if (d > maxDelta) maxDelta = d; }
    means.push(sum / probes); deltas.push(delta / probes);
    dbg.push({frame, alpha, dirw:values[7], changed, maxDelta: +maxDelta.toFixed(4)});
    previous = values.slice();
  }
  const err = await device.popErrorScope();
  if (err) throw Error("validation: " + err.message);
  const ok = accel.bvh.nodes.length > 1 && accel.bvh.nodes.length <= accel.bvh.triangles * 2 &&
    means.every(m => m > 0.1) && rawDeltas[3] > 0.05 && deltas[3] < rawDeltas[3] * 0.5;
  destroyRtAccel(accel);
  document.getElementById("result").textContent = JSON.stringify({
    ok, adapter: adapter.info.vendor + " " + adapter.info.architecture,
    triangles: accel.bvh.triangles, bvhNodes: accel.bvh.nodes.length, probes, rays,
    means: means.map(v => +v.toFixed(5)), deltas: deltas.map(v => +v.toFixed(5)), rawDeltas: rawDeltas.map(v => +v.toFixed(5)), dbg,
  });
} catch (e) { document.getElementById("result").textContent = JSON.stringify({ok:false, error:String(e)}); }
</script></body></html>`;

const server = createServer((req, res) => {
  if (req.url === "/") { res.writeHead(200, {"Content-Type": "text/html"}); res.end(html); return; }
  const file = path.join(root, decodeURIComponent((req.url || "/").split("?")[0]));
  if (!file.startsWith(root) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    res.writeHead(404); res.end(); return;
  }
  const mime = {".mjs": "text/javascript", ".wgsl": "text/plain", ".bemesh": "application/octet-stream"}[path.extname(file)] || "text/plain";
  res.writeHead(200, {"Content-Type": mime}); res.end(fs.readFileSync(file));
});
await new Promise(r => server.listen(0, "127.0.0.1", r));
const port = server.address().port;
const tempDir = "/private/var/folders/65/1kr3ht5j0jg5lztngt1nq5lm0000gn/T/opencode/rt-gi-hw";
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
