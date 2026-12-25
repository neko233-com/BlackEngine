// Hardware WebGPU verification of the interactive ShaderGraph editor +
// real-time GPU preview. Exercises node add, pointer drag and PBR G-buffer mode.
import {spawn} from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import {fileURLToPath} from "node:url";
import {startEditorServer} from "./editor-server.mjs";

const {server, port, close} = await startEditorServer(0);
const tempDir = "/private/var/folders/65/1kr3ht5j0jg5lztngt1nq5lm0000gn/T/opencode/sg-gui-chrome";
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
let id = 0; const pending = new Map(), logs = [];
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.method === "Runtime.consoleAPICalled") logs.push(m.params.type + ":" + m.params.args.map(a => a.value || a.description).join(" "));
  if (m.method === "Runtime.exceptionThrown") logs.push("EXCEPTION:" + m.params.exceptionDetails.text);
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); }
};
const call = (method, params = {}) => new Promise(res => { const i = ++id; pending.set(i, res); ws.send(JSON.stringify({id: i, method, params})); });
const evalJs = async expr => {
  const r = await call("Runtime.evaluate", {expression: expr, returnByValue: true});
  return r.result?.result?.value;
};
const state = async () => { const v = await evalJs("JSON.stringify(window.__shaderGraphEditor)"); return v && v !== "undefined" ? v : "{}"; };
await call("Runtime.enable");
await call("Page.enable");
await call("Page.reload", {ignoreCache:true});

await call("Runtime.evaluate", {expression:"import(\"/web/editor.mjs\")", awaitPromise:true});
for (let i = 0; i < 120; i++) {
  const raw = await state();
  const s = raw && raw !== "undefined" ? JSON.parse(raw) : {};
  if (s.ready || s.error) break;
  await new Promise(r => setTimeout(r, 250));
}
const initial = JSON.parse(await state());
if (!initial.ready || initial.error) throw Error("initial preview failed: " + JSON.stringify(initial) + " logs=" + JSON.stringify(logs));

await evalJs('document.getElementById("addScalar").click()');
await new Promise(r => setTimeout(r, 1200));
const afterAdd = JSON.parse(await state());

// Pointer drag on the first node box (position 0,0) by +30,+20.
const rect = JSON.parse(await evalJs('JSON.stringify(document.getElementById("graph").getBoundingClientRect())'));
const x0 = rect.left + 40, y0 = rect.top + 20;
await call("Input.dispatchMouseEvent", {type:"mousePressed", x:x0, y:y0, button:"left", clickCount:1});
await call("Input.dispatchMouseEvent", {type:"mouseMoved", x:x0 + 30, y:y0 + 20, button:"left", buttons:1});
await call("Input.dispatchMouseEvent", {type:"mouseReleased", x:x0 + 30, y:y0 + 20, button:"left", clickCount:1});
await new Promise(r => setTimeout(r, 1200));
const afterDrag = JSON.parse(await state());

await evalJs('document.getElementById("pbr").click()');
await new Promise(r => setTimeout(r, 1500));
const afterPbr = JSON.parse(await state());

const result = {
  ok: afterAdd.compiles > initial.compiles && afterDrag.edits > afterAdd.edits &&
      afterPbr.compiles > afterDrag.compiles && !afterPbr.error &&
      afterPbr.lastPixels.some(v => v > 0) && logs.length === 0,
  adapter: "apple metal-3",
  initialPixels: initial.lastPixels.slice(0, 4),
  pbrPixels: afterPbr.lastPixels.slice(0, 4), pbrCenter: afterPbr.pbrCenter,
  edits: afterPbr.edits, compiles: afterPbr.compiles, error: afterPbr.error, logs,
};
console.log(JSON.stringify(result));
ws.close(); proc.kill("SIGKILL"); await close();
if (!result.ok) process.exit(1);
