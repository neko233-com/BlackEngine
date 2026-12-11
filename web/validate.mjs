// BlackEngine — offline + optional browser validation of a wasm web bundle.
//
// Usage:
//   node web/validate.mjs <wasm-build-dir> [checklist.txt]
//
// Checklist is the deterministic text emitted by:
//   wang run src/webgpu/webgpu_probe.wang
// Pass it explicitly, or drop it as `web-checklist.txt` inside the build dir.
// Without it the built-in defaults below are used.
//
// Exit 0 = all offline checks PASS and browser checks are PASS or SKIP.
// Exit 1 = at least one FAIL. Missing browser is SKIP, never FAIL.

import { existsSync, readFileSync } from "node:fs";
import { join, resolve } from "node:path";

const dir = resolve(process.argv[2] ?? "build/wasm");
const checklistPath = process.argv[3] ?? join(dir, "web-checklist.txt");

const DEFAULTS = {
  source: "built-in defaults (no checklist file found)",
  bundle_path: "build/wasm",
  canvas: { w: 320, h: 180 },
  files: [
    { name: "index.html", min: 1, contains: ["wang_wasm.wasm", "const bundle"] },
    { name: "wang_wasm.wasm", min: 8, magic: "0061736d" },
    { name: "bundle.json", min: 2 },
  ],
  bundle_format: "wang-bundle/1",
  gpu: ["navigator.gpu", "requestAdapter", "requestDevice", "canvasContext"],
  features: ["depth-clip-control", "texture-compression-bc", "timestamp-query"],
};

function parseChecklist(path) {
  if (!existsSync(path)) return structuredClone(DEFAULTS);
  const text = readFileSync(path, "utf8").replace(/^\uFEFF/, "");
  if (!text.includes("BE-WEBGPU-CHECKLIST=1")) {
    throw new Error(`not a BE-WEBGPU-CHECKLIST/1 file: ${path}`);
  }
  const out = {
    source: path,
    bundle_path: DEFAULTS.bundle_path,
    canvas: { ...DEFAULTS.canvas },
    files: [],
    bundle_format: DEFAULTS.bundle_format,
    gpu: [],
    features: [],
  };
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    const eq = line.indexOf("=");
    if (eq < 0) continue;
    const key = line.slice(0, eq);
    const val = line.slice(eq + 1);
    if (key === "bundle_path") out.bundle_path = val;
    else if (key === "canvas") {
      const m = /^(\d+)x(\d+)$/.exec(val);
      if (m) out.canvas = { w: Number(m[1]), h: Number(m[2]) };
    } else if (key === "file") {
      const fields = { contains: [] };
      for (const part of val.split(":")) {
        const p = part.indexOf("=");
        if (p < 0) { fields.name = part; continue; }
        const fk = part.slice(0, p);
        const fv = part.slice(p + 1);
        if (fk === "contains") fields.contains = fv.split(",").filter(Boolean);
        else if (fk === "min") fields.min = Number(fv);
        else fields[fk] = fv;
      }
      out.files.push(fields);
    } else if (key === "bundle_format") out.bundle_format = val;
    else if (key === "gpu") out.gpu.push(val);
    else if (key === "feature") out.features.push(val);
  }
  if (out.files.length === 0) out.files = structuredClone(DEFAULTS.files);
  if (out.gpu.length === 0) out.gpu = [...DEFAULTS.gpu];
  return out;
}

let failures = 0;
let passes = 0;
let skips = 0;
function report(status, name, detail = "") {
  if (status === "FAIL") failures++;
  else if (status === "PASS") passes++;
  else skips++;
  console.log(`${status.padEnd(4)} | ${name}${detail ? ` | ${detail}` : ""}`);
}

console.log(`validate: dir=${dir}`);
let exp;
try {
  exp = parseChecklist(checklistPath);
} catch (err) {
  console.error(`checklist error: ${err.message}`);
  process.exit(1);
}
console.log(`validate: expectations=${exp.source}`);
console.log(`validate: canvas=${exp.canvas.w}x${exp.canvas.h} bundle_path=${exp.bundle_path}`);

// ---- offline: three-piece bundle ----
for (const f of exp.files) {
  const p = join(dir, f.name);
  if (!existsSync(p)) { report("FAIL", `file ${f.name}`, "missing"); continue; }
  let buf;
  try { buf = readFileSync(p); } catch (err) { report("FAIL", `file ${f.name}`, err.message); continue; }
  if (buf.length === 0) { report("FAIL", `file ${f.name}`, "empty"); continue; }
  if (f.min && buf.length < f.min) {
    report("FAIL", `file ${f.name}`, `${buf.length} bytes < min ${f.min}`);
    continue;
  }
  if (f.magic) {
    const got = buf.subarray(0, 4).toString("hex");
    if (got !== f.magic) { report("FAIL", `file ${f.name} magic`, `expected ${f.magic}, got ${got}`); continue; }
  }
  let missing = [];
  if (f.contains?.length) {
    const text = buf.toString("utf8");
    missing = f.contains.filter((token) => !text.includes(token));
  }
  if (missing.length) { report("FAIL", `file ${f.name} contents`, `missing ${missing.join(", ")}`); continue; }
  report("PASS", `file ${f.name}`, `${buf.length} bytes`);
}

// ---- offline: bundle.json structure ----
let bundle = null;
try {
  bundle = JSON.parse(readFileSync(join(dir, "bundle.json"), "utf8"));
} catch (err) {
  report("FAIL", "bundle.json parse", err.message);
}
if (bundle) {
  if (bundle.format !== exp.bundle_format) {
    report("FAIL", "bundle.json format", `expected ${exp.bundle_format}, got ${String(bundle.format)}`);
  } else report("PASS", "bundle.json format", bundle.format);

  if (typeof bundle.entry !== "string" || bundle.entry.length === 0) {
    report("FAIL", "bundle.json entry", "missing or empty");
  } else report("PASS", "bundle.json entry", bundle.entry);

  if (!Array.isArray(bundle.files) || bundle.files.length === 0) {
    report("FAIL", "bundle.json files", "missing or empty array");
  } else {
    const bad = bundle.files.filter((f) => typeof f?.name !== "string" || f.name.length === 0 || typeof f?.source !== "string");
    if (bad.length) report("FAIL", "bundle.json files", `${bad.length} entry/entries with bad name/source`);
    else report("PASS", "bundle.json files", `${bundle.files.length} module(s)`);
    if (!bundle.files.some((f) => f.name === bundle.entry)) {
      report("FAIL", "bundle.json entry resolves", `${bundle.entry} not in files[]`);
    } else report("PASS", "bundle.json entry resolves", bundle.entry);
  }
}

// ---- offline: index.html inlines bundle.json ----
try {
  const html = readFileSync(join(dir, "index.html"), "utf8");
  const m = /const bundle\s*=\s*(\{[\s\S]*?\})\s*;\s*\n\s*const entry\s*=/.exec(html);
  if (!m) {
    report("FAIL", "index.html inline bundle", "no `const bundle = {...}` before `const entry`");
  } else {
    try {
      const inline = JSON.parse(m[1]);
      if (inline.format !== exp.bundle_format) {
        report("FAIL", "index.html inline format", `expected ${exp.bundle_format}, got ${String(inline.format)}`);
      } else report("PASS", "index.html inline bundle", `${inline.files?.length ?? 0} module(s), format=${inline.format}`);
      if (bundle && inline.files?.length !== bundle.files?.length) {
        report("FAIL", "index.html inline module count", `${inline.files?.length} vs bundle.json ${bundle.files?.length}`);
      }
    } catch (err) {
      report("FAIL", "index.html inline bundle", `JSON parse: ${err.message}`);
    }
  }
  if (!html.includes("wang_wasm.wasm")) {
    report("FAIL", "index.html wasm fetch", "no wang_wasm.wasm reference");
  } else report("PASS", "index.html wasm fetch", "wang_wasm.wasm referenced");
} catch (err) {
  report("FAIL", "index.html read", err.message);
}

// ---- browser: WebGPU capability checks (optional) ----
async function browserChecks() {
  let chromium = null;
  try {
    ({ chromium } = await import("playwright"));
  } catch {
    report("SKIP", "browser WebGPU", "no Playwright installed — browser checks skipped");
    for (const g of exp.gpu) report("SKIP", `gpu ${g}`, "browser unavailable");
    for (const f of exp.features) report("SKIP", `feature ${f}`, "browser unavailable");
    return;
  }
  let browser = null;
  try {
    browser = await chromium.launch({ headless: true, args: ["--enable-unsafe-webgpu"] });
    const page = await browser.newPage();
    await page.goto(`file:///${join(dir, "index.html").replaceAll("\\", "/")}`);
    const res = await page.evaluate(async () => {
      const out = { hasGpu: !!(globalThis.navigator && navigator.gpu), adapter: false, device: false, context: false, features: [], error: "" };
      try {
        if (!out.hasGpu) return out;
        const adapter = await navigator.gpu.requestAdapter();
        if (!adapter) return out;
        out.adapter = true;
        out.features = Array.from(adapter.features ?? []);
        const device = await adapter.requestDevice();
        out.device = !!device;
        out.context = !!document.createElement("canvas").getContext("webgpu");
      } catch (err) {
        out.error = String(err);
      }
      return out;
    });
    report(res.hasGpu ? "PASS" : "SKIP", "gpu navigator.gpu", res.hasGpu ? "present" : "absent in this browser");
    report(res.adapter ? "PASS" : "SKIP", "gpu requestAdapter", res.adapter ? "adapter obtained" : (res.error || "no adapter"));
    report(res.device ? "PASS" : "SKIP", "gpu requestDevice", res.device ? "device obtained" : (res.error || "no device"));
    report(res.context ? "PASS" : "SKIP", "gpu canvasContext", res.context ? "webgpu context obtained" : "no context");
    for (const f of exp.features) {
      const has = res.features.includes(f);
      report(has ? "PASS" : "SKIP", `feature ${f}`, has ? "exposed by adapter" : "not exposed (optional)");
    }
  } catch (err) {
    report("SKIP", "browser WebGPU", `launch/evaluate failed: ${err.message}`);
    for (const g of exp.gpu) report("SKIP", `gpu ${g}`, "browser unavailable");
    for (const f of exp.features) report("SKIP", `feature ${f}`, "browser unavailable");
  } finally {
    if (browser) await browser.close().catch(() => {});
  }
}

await browserChecks();

console.log(`\nSUMMARY: ${passes} PASS, ${failures} FAIL, ${skips} SKIP`);
if (failures > 0) {
  console.error("validate: FAIL");
  process.exit(1);
}
console.log("validate: OK");