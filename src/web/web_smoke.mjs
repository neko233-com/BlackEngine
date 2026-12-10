// Smoke-test a `wang build --target wasm` bundle in Node, no browser, no fs/net
// access inside the Wang module. Same protocol as the wang repo's
// tests/wasm_smoke.mjs + tests/wasm_harness.mjs: instantiate the embedded
// runtime, hand over bundle.json, forward every host print to stdout/stderr,
// and exit non-zero when the bundle returns a non-zero code.
//
// Usage:
//   node src/web/web_smoke.mjs [build/wasm]
//
// Exit code: 0 = bundle ran to completion with code 0; otherwise the bundle's
// own exit code (or 1 if instantiation/loading failed).
//
// Path-label fallback: `wang build --target wasm` now writes bundle keys as
// repo-relative logical paths (no drive letter, no `\\?\` device prefix). The
// normalizer below only kicks in if a legacy/absolute label still slips through;
// the wasm runtime itself is untouched.

import { readFileSync } from "node:fs";
import { join } from "node:path";

const dir = process.argv[2] ?? "build/wasm";

function toPosix(p) {
  return p.replaceAll("\\", "/");
}

// Turn every bundle entry into a path relative to the common parent, so the
// runtime's normalize_relative() can resolve `../core/bmath.wang`-style imports.
function normalizeBundle(bundle) {
  const names = bundle.files.map((f) => toPosix(f.name));
  const isAbsolute = (n) => /^(\/\/\?\/|\/|[A-Za-z]:)/.test(n);
  if (!names.some(isAbsolute)) return bundle;

  // Longest shared directory prefix ending in '/', local (absolute) names only;
  // `<wang-stdlib>/...` entries keep their builtin label untouched.
  const local = names.filter(isAbsolute);
  let prefix = local[0];
  for (const n of local) {
    while (!n.startsWith(prefix)) {
      prefix = prefix.slice(0, prefix.lastIndexOf("/") + 1);
    }
  }
  prefix = prefix.slice(0, prefix.lastIndexOf("/") + 1);

  const strip = (n) => (isAbsolute(n) ? n.slice(prefix.length) : n);
  return {
    entry: strip(toPosix(bundle.entry)),
    files: bundle.files.map((f) => ({ name: strip(toPosix(f.name)), source: f.source })),
  };
}

let memory;
let errors = "";
const imports = {
  env: {
    wang_host_print(ptr, len, isErr) {
      const bytes = new Uint8Array(memory.buffer, ptr, len);
      const text = new TextDecoder().decode(bytes);
      if (isErr !== 0) { errors += text; process.stderr.write(text); }
      else { process.stdout.write(text); }
    },
    wang_host_now_ms() {
      return Date.now();
    },
  },
};

let code = 1;
let abi = "?";
try {
  const runtime = readFileSync(join(dir, "wang_wasm.wasm"));
  const rawBundle = JSON.parse(readFileSync(join(dir, "bundle.json"), "utf8"));
  const payload = Buffer.from(JSON.stringify(normalizeBundle(rawBundle)), "utf8");
  const { instance } = await WebAssembly.instantiate(runtime, imports);
  const wasm = instance.exports;
  memory = wasm.memory;
  const pointer = wasm.wang_alloc(payload.length);
  new Uint8Array(memory.buffer, pointer, payload.length).set(payload);
  code = wasm.wang_run_bundle(pointer, payload.length);
  wasm.wang_free(pointer, payload.length);
  abi = wasm.wang_abi_version();
} catch (err) {
  process.stderr.write(`wang wasm load failed: ${err?.message ?? err}\n`);
  process.exit(1);
}

process.stderr.write(errors);

if (code !== 0) {
  console.error(`wang wasm exited with ${code} (abi ${abi})`);
  process.exit(code);
}
console.error(`wang wasm ok (abi ${abi})`);
