// Hardware WebGPU verification for the compute ray-traced GI probe cache.
// Serves the repo over loopback, runs Chrome headless with Metal WebGPU,
// dispatches the compute pass and reads back probe radiance.
import {spawn} from "node:child_process";
import {createServer} from "node:http";
import fs from "node:fs";
import path from "node:path";
import {fileURLToPath} from "node:url";

const root = path.resolve(fileURLToPath(new URL("..", import.meta.url)));
const html = `<!doctype html><html><body><pre id=result>pending</pre><script type=module>
try {
  const {bakedGeometry} = await import("/web/geometry.mjs");
  const {fetchShader, createComputeGi} = await import("/web/lumen_gi.mjs");
  const adapter = await navigator.gpu.requestAdapter();
  const device = await adapter.requestDevice();
  const scene = await (await fetch("/build/scene-check.bemesh")).arrayBuffer();
  const {vertices} = bakedGeometry(new Uint8Array(scene));
  const shader = await fetchShader("/web/lumen_gi.wgsl");
  const gi = await createComputeGi(device, shader, {vertices, grid: [8, 4, 8], rays: 16});
  const encoder = device.createCommandEncoder();
  const dispatch = gi.dispatch(encoder);
  device.queue.submit([encoder.finish()]);
  const probes = await gi.readProbes();
  let nonZero = 0, min = Infinity, max = -Infinity, sum = 0;
  for (let i = 0; i < gi.probeCount; i++) {
    const r = probes[i * 8], g = probes[i * 8 + 1], b = probes[i * 8 + 2];
    const l = r + g + b;
    if (l > 0.0001) nonZero++;
    if (l < min) min = l;
    if (l > max) max = l;
    sum += l;
  }
  gi.destroy(); device.destroy();
  document.getElementById("result").textContent = JSON.stringify({
    ok: dispatch.probes === 256 && dispatch.triangles === 32 && nonZero === 256 && max > min && max > 0.05,
    adapter: adapter.info.vendor + " " + adapter.info.architecture,
    ...dispatch, nonZero, min, max, mean: sum / gi.probeCount,
  });
} catch (e) { document.getElementById("result").textContent = JSON.stringify({ok: false, error: String(e)}); }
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
const tempDir = "/private/var/folders/65/1kr3ht5j0jg5lztngt1nq5lm0000gn/T/opencode/lumen-gi-hw";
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
