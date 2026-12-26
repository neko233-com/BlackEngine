// wang-embed Web gameplay ABI adapter (BE-GAME/1).
// The packaged gameplay.wasm is the current Wang Release wasm runtime followed
// by a BEWANG-BUNDLE/1 marker and the compiled Wang source bundle. Simulation
// stays pure Wang: (tick, buttons) enter via the runtime's host clock and the
// deterministic 68-float project pose stream is captured from host stdout.
const MARKER = "\nBEWANG-BUNDLE/1\n";
const markerBytes = new TextEncoder().encode(MARKER);

export function splitBundle(binary) {
  const bytes = binary instanceof Uint8Array ? binary : new Uint8Array(binary);
  for (let i = bytes.length - markerBytes.length; i >= 0; i--) {
    let match = true;
    for (let k = 0; k < markerBytes.length; k++) {
      if (bytes[i + k] !== markerBytes[k]) { match = false; break; }
    }
    if (match) {
      const wasm = bytes.slice(0, i);
      const json = new TextDecoder().decode(bytes.subarray(i + markerBytes.length));
      const bundle = JSON.parse(json);
      if (bundle.format !== "wang-bundle/1" || !Array.isArray(bundle.files) || !bundle.entry) {
        throw Error("invalid Wang gameplay bundle");
      }
      return {wasm, bundle};
    }
  }
  throw Error("gameplay.wasm missing BEWANG-BUNDLE/1 payload");
}

// A game with stable output and no held input has no visible simulation work.
// Require two equal zero-button frames, including a ticked frame, before
// reusing poses. Nonzero input always wakes the Wang adapter immediately.
export function createSettledPoseCache(runFrame) {
  let previous = null;
  let settled = null;
  return {
    frame(ticks, buttons) {
      if (buttons !== 0) settled = null;
      if (buttons === 0 && settled) return settled;
      const result = runFrame(ticks, buttons);
      const poses = result.poses;
      if (result.idleCacheSafe === true && ticks > 0 && buttons === 0 && previous &&
          previous.length === poses.length && previous.every((value, i) => value === poses[i])) {
        settled = poses.slice();
      }
      previous = poses.slice();
      return poses;
    },
    reset() { previous = null; settled = null; },
  };
}

export default async function load({wasmBinary}) {
  const {wasm: runtime, bundle} = splitBundle(wasmBinary);
  const decoder = new TextDecoder();
  const host = {input: 0, output: "", error: ""};
  const {instance} = await WebAssembly.instantiate(runtime, {
    env: {
      wang_host_now_ms: () => host.input,
      wang_host_print(ptr, n, isError) {
        const text = decoder.decode(new Uint8Array(memory.buffer, ptr, n));
        if (isError) host.error += text;
        else host.output += text;
      },
    },
  });
  const w = instance.exports;
  if (w.wang_abi_version() !== 2 || typeof w.wang_load_bundle !== "function" ||
      typeof w.wang_run_loaded !== "function" || typeof w.wang_unload !== "function") {
    throw Error("Wang gameplay requires persistent wasm ABI v2");
  }
  const memory = w.memory;
  const payload = new TextEncoder().encode(JSON.stringify(bundle));
  const allocs = new Map();
  let cursor = 0;
  let speed = 0;
  let loaded = false;

  function run(ticks, buttons) {
    host.input = ticks * 256 + (buttons % 256);
    host.output = "";
    host.error = "";
    if (!loaded) {
      const ptr = w.wang_alloc(payload.length);
      try {
        new Uint8Array(memory.buffer, ptr, payload.length).set(payload);
        const status = w.wang_load_bundle(ptr, payload.length);
        if (status !== 0 || host.error) throw Error(host.error || "Wang gameplay load exited " + status);
      } finally {
        w.wang_free(ptr, payload.length);
      }
      loaded = true;
    }
    const status = w.wang_run_loaded();
    if (status !== 0 || host.error) throw Error(host.error || "Wang gameplay exited " + status);
    const lines = host.output.trim().split(/\r?\n/);
    const poseLine = lines.find(l => l.startsWith("BE-GAME/1"));
    if (!poseLine) throw Error("invalid BE-GAME/1 output: " + host.output.slice(0, 80));
    const out = poseLine.split(/\s+/).slice(1).map(Number);
    if (out.length !== 68 || out.some(v => !Number.isFinite(v))) throw Error("invalid BE-GAME/1 pose length");
    const spriteLine = lines.find(l => l.startsWith("BE-SPRITES/1"));
    const sprite = spriteLine ? spriteLine.split(/\s+/).slice(1).map(Number) : null;
    if (sprite && (sprite.length < 1 || (sprite.length - 1) % 8 !== 0)) throw Error("invalid BE-SPRITES/1 batch");
    const idleLines = lines.filter(l => l.startsWith("BE-IDLE-CACHE/1"));
    if (idleLines.length > 1 || (idleLines.length === 1 && !/^BE-IDLE-CACHE\/1 [01]$/.test(idleLines[0]))) {
      throw Error("invalid BE-IDLE-CACHE/1 marker");
    }
    return {poses: out, sprite, idleCacheSafe: idleLines[0] === "BE-IDLE-CACHE/1 1"};
  }

  const poseCache = createSettledPoseCache(run);

  const api = {
    get memory() { return memory; },
    get HEAPU8() { return new Uint8Array(memory.buffer); },
    get HEAPF32() { return new Float32Array(memory.buffer); },
    _malloc(n) {
      if (!Number.isInteger(n) || n < 0 || n > 32 * 1024 * 1024) return 0;
      const ptr = w.wang_alloc(n);
      if (ptr) allocs.set(ptr, n);
      return ptr;
    },
    _free(ptr) {
      const n = allocs.get(ptr);
      if (n !== undefined) { w.wang_free(ptr, n); allocs.delete(ptr); }
    },
    _BEGameInit() {
      if (loaded) w.wang_unload();
      loaded = false;
      poseCache.reset();
      run(0, 0);
      return 1;
    },
    _BEGameCreate() { poseCache.reset(); return 1; },
    _BEGameDestroy() {
      poseCache.reset();
      if (loaded) w.wang_unload();
      loaded = false;
    },
    _BEGameFrame(handle, ticks, buttons, outPtr) {
      if (handle !== 1) return 0;
      const poses = poseCache.frame(ticks, buttons);
      new Float32Array(memory.buffer, outPtr, 68).set(poses);
      return 1;
    },
    _BEGameSprites(handle, width, height, outPtr) {
      if (handle !== 1) return 0;
      const {sprite} = run(0, 0);
      if (sprite) {
        const count = sprite[0];
        new Float32Array(memory.buffer, outPtr, count * 8).set(sprite.slice(1, 1 + count * 8));
        return count;
      }
      const x = (cursor % 10) / 10, y = ((cursor / 10) % 10) / 10;
      new Float32Array(memory.buffer, outPtr, 8).set([x, y, 0, 0, 0.1, 0.1, 16777215, 1]);
      return 1;
    },
    _BEGameSnapshot(handle, outPtr, size) {
      const bytes = new Uint8Array(memory.buffer, outPtr, 24);
      if (size === 0) return 24;
      if (size < 24) return 0;
      bytes.fill(0);
      new DataView(bytes.buffer, bytes.byteOffset, 24).setBigUint64(0, BigInt(cursor), true);
      return 24;
    },
    _BEGameRestore(ptr, size) {
      if (size < 24) return 0;
      cursor = Number(new DataView(memory.buffer, ptr, 24).getBigUint64(0, true));
      return 1;
    },
    _BEGameSpeed(handle, value) { if (handle !== 1 || !Number.isInteger(value) || value < 0 || value > 4) return 0; speed = value; return 1; },
    _BEWangHost: "wang-embed/1",
  };
  return api;
}
