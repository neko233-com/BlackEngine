import {readBehavior, VERTEX_OFFSET} from "./behavior.mjs";

// Trusted package and signed BE3 overrides use the same bounded raw layout.
export function decodeTexture(bytes) {
  if (bytes.length < 12) throw Error("invalid BE3 header");
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const magic = view.getUint32(0);
  const array = magic === 0x42545832; // BTX2
  if (!array && magic !== 0x42545831) throw Error("invalid BE3 magic"); // BTX1
  const width = array ? view.getUint16(4, true) : view.getUint32(4, true);
  const height = array ? view.getUint16(6, true) : view.getUint32(8, true);
  const layers = array ? view.getUint32(8, true) : 1;
  if (width < 1 || width > 2048 || height < 1 || height > 2048) throw Error("invalid BE3 dimensions");
  if (array && (layers < 2 || layers > 64 || layers * width * height > 4194304))
    throw Error("invalid BE3 layers");
  if (bytes.length !== 12 + width * height * layers * 4) throw Error("invalid BE3 length");
  return {width, height, layers, pixels: bytes.subarray(12)};
}

// Legacy 0/1 and extended codes share exactly the same GPU lane.
export function material(code) {
  if (code === 0) return 0;
  if (code === 1) return 7;
  const surface = code % 1024;
  if (!Number.isInteger(code) || code > 16 * 1024 + 515 || surface < 256 || surface > 515)
    throw Error("invalid BE2 material code");
  return surface - 256;
}

export const BE2_MAX_TRIANGLES = 65536;
export const BEM3_MAX_TRIANGLES = 1048576;
export const sceneLimit = (21 + 33 * BEM3_MAX_TRIANGLES) * 4 + 65536 * 4 + 24;

function isBem3(bytes) {
  return bytes instanceof Uint8Array && bytes.length >= 24 &&
    bytes[0] === 66 && bytes[1] === 69 && bytes[2] === 77 && bytes[3] === 51;
}

function validateScene(values, maxTriangles = BE2_MAX_TRIANGLES) {
  const behavior = readBehavior(values);
  const start = behavior ? VERTEX_OFFSET : 21;
  const triangles = (values.length - start) / 33;
  if (!Number.isInteger(triangles) || triangles < 1 || triangles > maxTriangles) throw Error("invalid BE2 length");
  let maxLayer = 0;
  for (let i = 0; i < values.length; ++i) {
    if (i >= 21 && i < start) continue;
    const value = values[i];
    if (!Number.isFinite(value) || Math.abs(value) > 16777215) throw Error("invalid BE2 value");
    if (i < 21) continue;
    const slot = (i - start) % 11;
    if (slot === 6 && (!Number.isInteger(value) || value < 0)) throw Error("invalid BE2 color");
    if (slot === 10) {
      const flags = material(value);
      if ((i - start - 10) % 33 && value !== values[i - 11]) throw Error("inconsistent BE2 triangle material");
      maxLayer = Math.max(maxLayer, flags >> 2);
    }
  }
  return {maxLayer,behavior,start};
}

function decodeBem3Values(bytes) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (view.getUint32(4, true) !== 1) throw Error("unsupported BEM3 version");
  const flags = view.getUint32(8, true);
  if (flags & ~1) throw Error("invalid BEM3 flags");
  const chunkCount = view.getUint32(12, true), triangleCount = view.getUint32(16, true);
  if (view.getUint32(20, true) !== 0) throw Error("invalid BEM3 reserved");
  if (chunkCount < 1 || chunkCount > 65536 || triangleCount < 1 || triangleCount > BEM3_MAX_TRIANGLES) {
    throw Error("invalid BEM3 counts");
  }
  const prefix = flags & 1 ? 120 : 21;
  const headerBytes = 24 + prefix * 4;
  if (bytes.length < headerBytes + chunkCount * 4 + triangleCount * 132) throw Error("short BEM3 file");
  const values = new Float32Array(prefix + triangleCount * 33);
  for (let i = 0; i < prefix; ++i) values[i] = view.getFloat32(24 + i * 4, true);
  let at = headerBytes, done = 0;
  for (let c = 0; c < chunkCount; c++) {
    const count = view.getUint32(at, true); at += 4;
    if (count < 1 || count > 65536 || done + count > triangleCount) throw Error("invalid BEM3 chunk");
    for (let k = 0; k < count * 33; ++k) {
      values[prefix + done * 33 + k] = view.getFloat32(at + k * 4, true);
    }
    at += count * 132;
    done += count;
  }
  if (done !== triangleCount || at !== bytes.length) throw Error("invalid BEM3 length");
  return {values, maxTriangles: BEM3_MAX_TRIANGLES};
}

function decodeValues(bytes) {
  if (isBem3(bytes)) return decodeBem3Values(bytes);
  if (bytes.byteLength % 4 || bytes.byteLength > (21 + 33 * BE2_MAX_TRIANGLES) * 4) throw Error("invalid BE2 length");
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const values = new Float32Array(bytes.byteLength / 4);
  for (let i = 0; i < values.length; ++i) values[i] = view.getFloat32(i * 4, true);
  return {values, maxTriangles: BE2_MAX_TRIANGLES};
}

export function decodeScene(bytes, pairedLayers) {
  const {values, maxTriangles} = decodeValues(bytes);
  const {maxLayer} = validateScene(values, maxTriangles);
  if (pairedLayers === undefined && maxLayer > 1) throw Error("multi-layer BE2 requires BE4");
  if (maxLayer > pairedLayers) throw Error("missing BE4 texture layer");
  return values;
}

export function checkAtlas({width, height, layers}) {
  if (width !== 512 || height !== 512 || layers !== 1) throw Error("sprites require a single 512x512 BTX1 atlas");
}

export function checkEmbedded(maxLayer, texture, config) {
  if (maxLayer > texture.layers) throw Error("missing embedded texture layer");
  if (config && !config.bundle && maxLayer > 1) throw Error("multi-layer scene cannot use independent feeds");
}

// Web-only bridge for Wang's wasm bundle ABI. WebGPU consumes the scene once.
export async function geometry(runtime, payload) {
  const decoder = new TextDecoder();
  let memory, output = "", error = "";
  const {instance} = await WebAssembly.instantiate(runtime, {
    env: {
      wang_host_now_ms: Date.now,
      wang_host_print(ptr, n, isError) {
        const text = decoder.decode(new Uint8Array(memory.buffer, ptr, n));
        if (isError) error += text;
        else output += text;
      },
    },
  });
  const wasm = instance.exports;
  memory = wasm.memory;
  const ptr = wasm.wang_alloc(payload.length);
  try {
    new Uint8Array(memory.buffer, ptr, payload.length).set(payload);
    const status = wasm.wang_run_bundle(ptr, payload.length);
    if (status || error) throw Error(error || "Wang exited " + status);
  } finally {
    wasm.wang_free(ptr, payload.length);
  }

  const [format, ...fields] = output.trim().split(/\s+/);
  const values = Float32Array.from(fields, Number);
  // VP matrix, light vector/intensity, ambient, optional table, then triangles.
  if (format !== "BE-WEBGPU/1") throw Error("Invalid Wang scene stream");
  return initial(values);
}

// Package data and Wang-generated primitives converge before any GPU upload.
// Both must pass checkEmbedded against the actual texture and feed mode.
export function bakedGeometry(bytes) {
  const {values, maxTriangles} = decodeValues(bytes);
  return initial(values, maxTriangles);
}

function initial(values, maxTriangles = BE2_MAX_TRIANGLES) {
  const {maxLayer,behavior,start} = validateScene(values, maxTriangles);
  // 28 camera words, then the Wang project ABI (17 aligned vec4 slots).
  // All-zero poses are the identity for presentation-only players.
  const uniforms = new Float32Array(28 + 68);
  uniforms.set(values.subarray(0, 21));
  uniforms[23] = -1; // use the scene's own albedo until authenticated
  return {uniforms, vertices: values.subarray(start), maxLayer, behavior};
}
