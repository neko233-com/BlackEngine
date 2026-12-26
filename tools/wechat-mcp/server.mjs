// Optional local MCP server for WeChat Mini-Game DevTools on macOS.
// Zero npm dependencies: JSON-RPC 2.0 over stdio. Enable in opencode.json:
//   "mcp": {"servers": {"wechatDevtools": {"type":"local",
//     "command":["node", "<repo>/tools/wechat-mcp/server.mjs"], "enabled":true}}}
// Secrets come only from env: WECHAT_DEVTOOLS_CLI_TOKEN, WECHAT_APPID.
import {spawnSync} from "node:child_process";
import {existsSync, writeFileSync, readdirSync, readFileSync, statSync} from "node:fs";
import {join} from "node:path";
import {resolve} from "node:path";

const CLI = process.env.WECHAT_CLI || "/Applications/wechatwebdevtools.app/Contents/MacOS/cli";
const PORT = process.env.WECHAT_PORT || "9420";
const AUTO_PORT = Number(process.env.WECHAT_AUTO_PORT || 9421);
const TOKEN = process.env.WECHAT_DEVTOOLS_CLI_TOKEN || "";

function cli(args, timeout = 120000) {
  if (!existsSync(CLI)) return {ok:false, error:`WeChat CLI missing: ${CLI}`};
  const r = spawnSync(CLI, [...args, "--port", PORT], {
    encoding:"utf8", timeout, env:{...process.env, WECHAT_DEVTOOLS_CLI_TOKEN:TOKEN},
  });
  const text = ((r.stdout || "") + (r.stderr || "")).trim();
  return {ok:r.status === 0, exitCode:r.status, output:text.split("\n").filter(l => !/DeprecationWarning|punycode/.test(l)).slice(-12).join("\n")};
}

async function automation(method, params = {}, waitMs = 8000) {
  return new Promise((done) => {
    let ws;
    try { ws = new WebSocket(`ws://127.0.0.1:${AUTO_PORT}`); }
    catch (e) { return done({ok:false, error:String(e)}); }
    const timer = setTimeout(() => { try{ws.close();}catch{} done({ok:false, error:"automation timeout / no app service"}); }, waitMs);
    let id = 0;
    ws.onopen = () => ws.send(JSON.stringify({id:++id, method, params}));
    ws.onmessage = (e) => {
      const msg = JSON.parse(String(e.data));
      if (msg.id === id) { clearTimeout(timer); ws.close(); done({ok:true, response:msg}); }
    };
    ws.onerror = () => { clearTimeout(timer); done({ok:false, error:"automation websocket error"}); };
  });
}

async function collectLogs(waitMs = 3000) {
  return new Promise((done) => {
    let ws;
    try { ws = new WebSocket(`ws://127.0.0.1:${AUTO_PORT}`); }
    catch (e) { return done({ok:false, error:String(e)}); }
    const events = [];
    const timer = setTimeout(() => { try{ws.close();}catch{} done({ok:true, events}); }, waitMs);
    ws.onopen = () => ws.send(JSON.stringify({id:1, method:"App.enableLog", params:{}}));
    ws.onmessage = (e) => {
      const m = JSON.parse(String(e.data));
      if (!m.id || /log|exception|console|error/i.test(m.method || "")) events.push(m);
    };
    ws.onerror = () => { clearTimeout(timer); done({ok:false, error:"automation websocket error"}); };
  });
}

const TOOLS = [
  {name:"wechat_status", description:"Check WeChat DevTools CLI login and server status", inputSchema:{type:"object",properties:{}}},
  {name:"wechat_open", description:"Open a WeChat mini-game export in DevTools", inputSchema:{type:"object",properties:{project:{type:"string"}},required:["project"]}},
  {name:"wechat_preview", description:"Run official CLI auto-preview on an export", inputSchema:{type:"object",properties:{project:{type:"string"},device:{type:"string",enum:["mobile","pc"]}},required:["project"]}},
  {name:"wechat_auto", description:"Enable automation and start simulator session on an export", inputSchema:{type:"object",properties:{project:{type:"string"}},required:["project"]}},
  {name:"wechat_console", description:"Collect console/exception events from the running simulator", inputSchema:{type:"object",properties:{waitMs:{type:"integer"}}}},
  {name:"wechat_eval", description:"Evaluate JS in the running simulator via CDP", inputSchema:{type:"object",properties:{expression:{type:"string"}},required:["expression"]}},
  {name:"wechat_screenshot", description:"Capture simulator screenshot to a file", inputSchema:{type:"object",properties:{path:{type:"string"}},required:["path"]}},
  {name:"wechat_logs", description:"Tail the latest DevTools WeappLog errors for the active project", inputSchema:{type:"object",properties:{lines:{type:"integer"},filter:{type:"string"}}}},
  {name:"wechat_quit", description:"Quit WeChat DevTools and close all stale project windows", inputSchema:{type:"object",properties:{}}},
  {name:"wechat_reset", description:"Quit stale DevTools windows, then open one clean project (no phone QR)", inputSchema:{type:"object",properties:{project:{type:"string"}},required:["project"]}},
];

function devtoolsLogs(lines = 60, filter = "") {
  const base = join(process.env.HOME || "", "Library/Application Support/微信开发者工具");
  if (!existsSync(base)) return {ok:false, error:"DevTools support directory missing"};
  const dirs = readdirSync(base).filter(d => /^[a-f0-9]{32}$/.test(d));
  let latest = null;
  for (const d of dirs) {
    const logDir = join(base, d, "WeappLog/logs");
    if (!existsSync(logDir)) continue;
    for (const f of readdirSync(logDir)) {
      const p = join(logDir, f);
      if (!f.endsWith(".log")) continue;
      const st = statSync(p);
      if (!latest || st.mtimeMs > latest.mtimeMs) latest = {path:p, mtimeMs:st.mtimeMs};
    }
  }
  if (!latest) return {ok:false, error:"No WeappLog file found"};
  const text = readFileSync(latest.path, "utf8");
  const all = text.split("\n").filter(l => /ERROR|WARN|BlackEngine|WebGL|WebGPU|Metal|game\.js|loadSubpackage|当前环境不支持|appService|exception/i.test(l));
  const matched = filter ? all.filter(l => l.toLowerCase().includes(filter.toLowerCase())) : all;
  return {ok:true, log:latest.path, lines:matched.slice(-Math.min(200, Math.max(1, lines)))};
}

async function callTool(name, args = {}) {
  switch (name) {
    case "wechat_status": return cli(["islogin"]);
    case "wechat_open": return cli(["open","--project",resolve(args.project)]);
    case "wechat_preview": return cli(["auto-preview","--project",resolve(args.project),
      "--auto-preview-type",args.device||"mobile","--info-output",resolve(args.project)+".preview.json"]);
    case "wechat_auto": return cli(["auto-replay","--project",resolve(args.project),
      "--auto-port",String(AUTO_PORT),"--trust-project"], 180000);
    case "wechat_console": return collectLogs(Number(args.waitMs || 3000));
    case "wechat_eval": return automation("App.CDPCommand", {
      method:"Runtime.evaluate", params:{expression:args.expression, returnByValue:true}});
    case "wechat_screenshot": {
      const r = await automation("App.captureScreenshot", {}, 15000);
      if (r.ok) {
        const b64 = r.response && r.response.result && (r.response.result.data || r.response.result.base64 || r.response.result.image);
        if (typeof b64 === "string") { writeFileSync(resolve(args.path), Buffer.from(b64, "base64")); r.saved = resolve(args.path); }
      }
      return r;
    }
    case "wechat_logs": return devtoolsLogs(Number(args.lines || 60), String(args.filter || ""));
    case "wechat_quit": return cli(["quit"]);
    case "wechat_reset": {
      const q = cli(["quit"]);
      await new Promise(r => setTimeout(r, 1500));
      const o = cli(["open","--project",resolve(args.project)]);
      return {ok:o.ok, quit:q.ok, open:o};
    }
    default: return {ok:false, error:`unknown tool: ${name}`};
  }
}

let buf = "";
process.stdin.setEncoding("utf8");
process.stdin.on("data", async chunk => {
  buf += chunk;
  let nl;
  while ((nl = buf.indexOf("\n")) >= 0) {
    const line = buf.slice(0, nl).trim(); buf = buf.slice(nl + 1);
    if (!line) continue;
    let req;
    try { req = JSON.parse(line); } catch { continue; }
    if (req.id === undefined) continue;
    let result;
    if (req.method === "initialize") {
      result = {protocolVersion:"2024-11-05", capabilities:{tools:{}},
        serverInfo:{name:"blackengine-wechat-devtools", version:"1.0.0"}};
    } else if (req.method === "tools/list") {
      result = {tools:TOOLS};
    } else if (req.method === "tools/call") {
      try {
        const out = await callTool(req.params.name, req.params.arguments || {});
        result = {content:[{type:"text", text:JSON.stringify(out)}], isError:!out.ok};
      } catch (e) {
        result = {content:[{type:"text", text:JSON.stringify({ok:false, error:String(e)})}], isError:true};
      }
    } else {
      result = {error:{code:-32601, message:`Method not found: ${req.method}`}};
    }
    process.stdout.write(JSON.stringify({jsonrpc:"2.0", id:req.id, result}) + "\n");
  }
});
