// Local dev server for the ShaderGraph interactive editor and real-time WebGPU
// preview. Compiles graph edits through the current Wang Release compiler so
// preview WGSL is always identical to the engine's ShaderGraph emitter.
import {createServer} from "node:http";
import {spawn} from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import {fileURLToPath} from "node:url";

const pkg = path.resolve(fileURLToPath(new URL("..", import.meta.url)));
const root = path.resolve(pkg, "../..");
const wang = process.env.WANG_EXE || path.resolve(root, "../wang/target/release/wang");

function compile(graph, mode = "fragment") {
  return new Promise((resolve, reject) => {
    const dir = fs.mkdtempSync(path.join(pkg, "build/gui-"));
    const tmp = path.join(dir, "graph.json");
    const rel = path.relative(pkg, tmp);
    fs.writeFileSync(tmp, JSON.stringify(graph));
    const cli = mode === "pbr"
      ? [path.join(pkg, "cli/Pbr.wang"), "--", rel, "wgsl"]
      : [path.join(pkg, "cli/Main.wang"), "--", rel, "wgsl"];
    const proc = spawn(wang, ["run", ...cli], {cwd: pkg});
    let out = "", err = "";
    proc.stdout.on("data", d => out += d);
    proc.stderr.on("data", d => err += d);
    proc.on("close", code => {
      try { fs.rmSync(path.dirname(tmp), {recursive: true, force: true}); } catch {}
      if (code !== 0 || !out.includes("@fragment")) {
        reject(new Error((err || out || "compiler failed").trim().slice(0, 800)));
      } else {
        resolve({ok: true, wgsl: out, mode});
      }
    });
  });
}

export async function startEditorServer(port = 0) {
  const server = createServer(async (req, res) => {
    if (req.method === "POST" && (req.url === "/compile" || req.url === "/compile-pbr")) {
      let body = "";
      for await (const chunk of req) body += chunk;
      try {
        const graph = JSON.parse(body);
        const result = await compile(graph, req.url === "/compile-pbr" ? "pbr" : "fragment");
        res.writeHead(200, {"Content-Type": "application/json"});
        res.end(JSON.stringify(result));
      } catch (e) {
        res.writeHead(200, {"Content-Type": "application/json"});
        res.end(JSON.stringify({ok: false, error: String(e.message || e)}));
      }
      return;
    }
    const url = new URL(req.url || "/", "http://127.0.0.1");
    const rel = url.pathname === "/" ? "/web/editor.html" : url.pathname;
    const file = rel.startsWith("/examples/") ? path.join(pkg, rel) : path.join(pkg, rel);
    if (!file.startsWith(pkg) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
      res.writeHead(404); res.end(); return;
    }
    const mime = {".html": "text/html", ".mjs": "text/javascript", ".js": "text/javascript",
      ".json": "application/json", ".wgsl": "text/plain"}[path.extname(file)] || "application/octet-stream";
    res.writeHead(200, {"Content-Type": mime}); res.end(fs.readFileSync(file));
  });
  await new Promise(r => server.listen(port, "127.0.0.1", r));
  return {server, port: server.address().port, close: () => new Promise(r => server.close(r))};
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const {port} = await startEditorServer(Number(process.argv[2] || 4173));
  console.log("ShaderGraph editor: http://127.0.0.1:" + port + "/");
}
