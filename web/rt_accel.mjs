// WebGPU BVH acceleration structure builder matching src/render/RayTracingAccel.wang.
// Deterministic longest-axis median split; uploads node + index storage buffers
// for compute ray traversal. No wall clock or random source.
function sceneTriangles(vertices, maxTriangles = 4096) {
  if (!(vertices instanceof Float32Array) || vertices.length < 33 || vertices.length % 33 !== 0) {
    throw Error("invalid BE2/BEM3 VBO for GI triangles");
  }
  const count = Math.min(vertices.length / 33, maxTriangles);
  const out = new Float32Array(count * 16);
  for (let i = 0; i < count; i++) {
    const o = i * 33, d = i * 16;
    for (const [src, dst] of [[0, 0], [11, 4], [22, 8]]) {
      for (let k = 0; k < 3; k++) out[d + dst + k] = vertices[o + src + k];
      out[d + dst + 3] = 1;
    }
    const rgb = vertices[o + 6];
    out[d + 12] = (Math.floor(rgb / 65536) % 256) / 255;
    out[d + 13] = (Math.floor(rgb / 256) % 256) / 255;
    out[d + 14] = (rgb % 256) / 255;
    out[d + 15] = 1;
  }
  return {data: out, count};
}

export function buildBvh(tris) {
  const count = tris.length / 16;
  if (count < 1 || count > 4096) throw Error("BVH triangle count out of range");
  const indices = new Uint32Array(count);
  for (let i = 0; i < count; i++) indices[i] = i;
  const nodes = [];
  const bounds = (t) => {
    const o = t * 16;
    const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (const v of [0, 4, 8]) for (let k = 0; k < 3; k++) {
      min[k] = Math.min(min[k], tris[o + v + k]);
      max[k] = Math.max(max[k], tris[o + v + k]);
    }
    return {min, max};
  };
  function build(first, len, depth, maxDepth) {
    const idx = nodes.length;
    const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (let i = first; i < first + len; i++) {
      const b = bounds(indices[i]);
      for (let k = 0; k < 3; k++) { min[k] = Math.min(min[k], b.min[k]); max[k] = Math.max(max[k], b.max[k]); }
    }
    nodes.push({min, max, left: -1, right: -1, firstTri: first, count: len});
    if (len <= 2 || depth >= maxDepth || nodes.length >= 8190) return idx;
    const span = [max[0] - min[0], max[1] - min[1], max[2] - min[2]];
    let axis = 0;
    if (span[1] > span[0] && span[1] >= span[2]) axis = 1;
    else if (span[2] > span[0] && span[2] > span[1]) axis = 2;
    const midpoint = (p) => (bounds(p).min[axis] + bounds(p).max[axis]) * 0.5;
    const mid = midpoint(indices[first]);
    let lo = first, hi = first + len - 1;
    while (lo <= hi) {
      if (midpoint(indices[lo]) <= mid) lo++;
      else {
        const tmp = indices[lo]; indices[lo] = indices[hi]; indices[hi] = tmp;
        hi--;
      }
    }
    if (lo === first || lo === first + len) return idx;
    const left = build(first, lo - first, depth + 1, maxDepth);
    const right = build(lo, first + len - lo, depth + 1, maxDepth);
    nodes[idx].left = left; nodes[idx].right = right; nodes[idx].count = 0;
    return idx;
  }
  build(0, count, 0, 12);
  return {nodes, indices, triangles: count};
}

// 48-byte RtNode: min(4), max(4), left, right, firstTri, count.
export function packBvh(bvh) {
  const buffer = new ArrayBuffer(Math.max(1, bvh.nodes.length) * 48);
  const f = new Float32Array(buffer), u = new Uint32Array(buffer);
  bvh.nodes.forEach((n, i) => {
    const o = i * 12;
    f.set([n.min[0], n.min[1], n.min[2], 0], o);
    f.set([n.max[0], n.max[1], n.max[2], 0], o + 4);
    u[o + 8] = n.left < 0 ? 0xffffffff : n.left;
    u[o + 9] = n.right < 0 ? 0xffffffff : n.right;
    u[o + 10] = n.firstTri;
    u[o + 11] = n.count;
  });
  return buffer;
}

export async function createRtAccel(device, vertices, options = {}) {
  const {data} = sceneTriangles(vertices, options.maxTriangles || 4096);
  const bvh = buildBvh(data);
  const packedNodes = packBvh(bvh);
  const nodeBuffer = device.createBuffer({size: packedNodes.byteLength,
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(nodeBuffer, 0, packedNodes);
  const indexBuffer = device.createBuffer({size: Math.max(4, bvh.indices.byteLength),
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(indexBuffer, 0, bvh.indices);
  const triBuffer = device.createBuffer({size: Math.max(64, data.byteLength),
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(triBuffer, 0, data);
  const paramsBuffer = device.createBuffer({size: 80, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
  const base = {probes: options.probes || 256, rays: options.rays || 16,
    boundsMin: options.boundsMin || [-2.5, -1, -2.5], boundsMax: options.boundsMax || [2.5, 2.5, 2.5],
    sun: options.sun || [0.35, 0.9, 0.25], bounceGain: 0.9};
  return {bvh, nodeBuffer, indexBuffer, triBuffer, paramsBuffer,
    _packedNodes: packedNodes, _packedTris: data.buffer,
    params: packParams(base),
    pack: sunDir => packParams({...base, sun: sunDir || base.sun})};
}

export function packParams({probes, rays = 16, pad0 = 0, pad1 = 0, boundsMin = [-2.5, -1, -2.5],
                            boundsMax = [2.5, 2.5, 2.5], sun = [0.35, 0.9, 0.25], bounceGain = 0.9, sunIntensity = 0.6}) {
  const buf = new ArrayBuffer(80), f = new Float32Array(buf), u = new Uint32Array(buf);
  u[0] = probes; u[1] = rays; u[2] = pad0; u[3] = pad1;
  f.set([...boundsMin, 0], 4);
  f.set([...boundsMax, 0], 8);
  f.set([...sun, sunIntensity], 12);
  f.set([rays, bounceGain, 0.12, 0.28], 16);
  return buf;
}

export function destroyRtAccel(accel) {
  accel.nodeBuffer.destroy(); accel.indexBuffer.destroy();
  accel.triBuffer.destroy(); accel.paramsBuffer.destroy();
}

// Two-level BLAS/TLAS support. Instances reference BLAS entries built with
// createRtAccel(); every instance carries a translation, uniform scale, yaw
// (radians) and visibility mask. All splits are deterministic and identical
// in spirit to src/render/RtSceneAccel.wang.
export function probeRtCaps(device) {
  const features = device && device.features ? device.features : new Set();
  const hardwareExtension = features.has("experimental-ray-tracing") || features.has("ray-tracing");
  return {
    backend: "webgpu",
    hardware_extension: hardwareExtension,
    hardware_rt: false,
    driver_status: "WebGPU hardware BLAS/TLAS not exposed; software bvh2 active",
    max_instances: 1024,
    max_blas_triangles: 4096
  };
}

export function selectRtMode(caps, requested = "auto") {
  if (requested === "hardware") throw Error("hardware RT BLAS/TLAS unavailable: " + caps.driver_status);
  if (requested !== "auto" && requested !== "software") throw Error("unknown RT mode: " + requested);
  return {mode: "bvh2", fallback_reason: caps.driver_status};
}

function instanceBounds(blas, xform) {
  const [tx, ty, tz, scale, yaw] = xform;
  const c = Math.cos(yaw), s = Math.sin(yaw);
  const root = blas.bvh.nodes[0];
  const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
  for (let k = 0; k < 8; k++) {
    const x = (k & 1) ? root.max[0] : root.min[0];
    const y = (k & 2) ? root.max[1] : root.min[1];
    const z = (k & 4) ? root.max[2] : root.min[2];
    const p = [tx + (c * x + s * z) * scale, ty + y * scale, tz + (-s * x + c * z) * scale];
    for (let a = 0; a < 3; a++) { min[a] = Math.min(min[a], p[a]); max[a] = Math.max(max[a], p[a]); }
  }
  return {min, max};
}

export function buildTlas(blases, instances, maxDepth = 8) {
  if (!Array.isArray(blases) || !Array.isArray(instances) || instances.length < 1 || instances.length > 1024) {
    throw Error("TLAS instance count out of range");
  }
  const bounds = instances.map(inst => {
    const b = blases[inst.blas];
    if (!b || !b.bvh || !b.bvh.nodes.length) throw Error("invalid BLAS reference");
    if (!inst.xform || inst.xform.length !== 5 || !(inst.xform[3] > 0) || !Number.isFinite(inst.xform[3])) {
      throw Error("invalid instance scale");
    }
    if (!inst.mask) throw Error("invalid instance mask");
    return instanceBounds(b, inst.xform);
  });
  const order = instances.map((_, i) => i);
  const nodes = [];
  function build(first, len, depth) {
    const idx = nodes.length;
    const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (let i = first; i < first + len; i++) {
      const b = bounds[order[i]];
      for (let a = 0; a < 3; a++) { min[a] = Math.min(min[a], b.min[a]); max[a] = Math.max(max[a], b.max[a]); }
    }
    nodes.push({min, max, left: -1, right: -1, first, count: len});
    if (len <= 2 || depth >= maxDepth || nodes.length >= 2046) return idx;
    const span = [max[0] - min[0], max[1] - min[1], max[2] - min[2]];
    let axis = 0;
    if (span[1] > span[0] && span[1] >= span[2]) axis = 1;
    else if (span[2] > span[0] && span[2] > span[1]) axis = 2;
    let loC = Infinity, hiC = -Infinity;
    for (let i = first; i < first + len; i++) {
      const b = bounds[order[i]];
      loC = Math.min(loC, b.min[axis] + b.max[axis]);
      hiC = Math.max(hiC, b.min[axis] + b.max[axis]);
    }
    const mid = (loC + hiC) * 0.5;
    let lo = first, hi = first + len - 1;
    while (lo <= hi) {
      const b = bounds[order[lo]];
      if (b.min[axis] + b.max[axis] <= mid) lo++;
      else { const t = order[lo]; order[lo] = order[hi]; order[hi] = t; hi--; }
    }
    if (lo === first || lo === first + len) return idx;
    const left = build(first, lo - first, depth + 1);
    const right = build(lo, first + len - lo, depth + 1);
    nodes[idx].left = left; nodes[idx].right = right; nodes[idx].count = 0;
    return idx;
  }
  build(0, instances.length, 0);
  return {nodes, order, instances, bounds};
}

// 48-byte TLAS node + 64-byte RtInstance (3x4 inverse matrix + meta).
export function packTlas(tlas) {
  const nodeBuffer = new ArrayBuffer(Math.max(1, tlas.nodes.length) * 48);
  const f = new Float32Array(nodeBuffer), u = new Uint32Array(nodeBuffer);
  tlas.nodes.forEach((n, i) => {
    const o = i * 12;
    f.set([n.min[0], n.min[1], n.min[2], 0], o);
    f.set([n.max[0], n.max[1], n.max[2], 0], o + 4);
    u[o + 8] = n.left < 0 ? 0xffffffff : n.left;
    u[o + 9] = n.right < 0 ? 0xffffffff : n.right;
    u[o + 10] = n.first;
    u[o + 11] = n.count;
  });
  const instBuffer = new ArrayBuffer(Math.max(1, tlas.instances.length) * 64);
  const inf = new Float32Array(instBuffer), inu = new Uint32Array(instBuffer);
  tlas.instances.forEach((inst, i) => {
    const [tx, ty, tz, scale, yaw] = inst.xform;
    const c = Math.cos(yaw), s = Math.sin(yaw), inv = 1 / scale;
    const o = i * 16;
    inf.set([c * inv, 0, -s * inv, (-c * tx + s * tz) * inv], o);
    inf.set([0, inv, 0, -ty * inv], o + 4);
    inf.set([s * inv, 0, c * inv, (-s * tx - c * tz) * inv], o + 8);
    inu[o + 12] = inst.blas;
    inu[o + 13] = inst.mask;
    inu[o + 14] = new Uint32Array(new Float32Array([scale]).buffer)[0];
    inu[o + 15] = 0;
  });
  return {nodeBuffer, instBuffer};
}

export async function createRtSceneAccel(device, blases, instances, options = {}) {
  const caps = probeRtCaps(device);
  const mode = selectRtMode(caps, options.requested || "auto");
  const tlas = buildTlas(blases, instances);
  const packed = packTlas(tlas);
  const tlasNodeBuffer = device.createBuffer({size: packed.nodeBuffer.byteLength,
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(tlasNodeBuffer, 0, packed.nodeBuffer);
  const instBuffer = device.createBuffer({size: packed.instBuffer.byteLength,
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(instBuffer, 0, packed.instBuffer);
  // Concatenate BLAS storage with per-BLAS base offsets so one compute
  // dispatch can traverse TLAS -> instance BLAS without dynamic bind groups.
  let nodeWords = 0, indexWords = 0, triWords = 0;
  for (const b of blases) {
    nodeWords += b.nodeBuffer.size / 4;
    indexWords += b.indexBuffer.size / 4;
    triWords += b.triBuffer.size / 4;
  }
  const allNodes = new Uint32Array(nodeWords), allIndices = new Uint32Array(indexWords), allTris = new Uint32Array(triWords);
  const offsets = new Uint32Array(Math.max(1, blases.length) * 4);
  let nOff = 0, iOff = 0, tOff = 0;
  blases.forEach((b, id) => {
    const bn = new Uint32Array(b._packedNodes || packBvh(b.bvh));
    const bi = new Uint32Array(b.bvh.indices.buffer, b.bvh.indices.byteOffset, b.bvh.indices.length);
    const bt = new Uint32Array(b._packedTris || new ArrayBuffer(0));
    allNodes.set(bn, nOff);
    allIndices.set(bi, iOff);
    if (b._packedTris) allTris.set(bt, tOff);
    offsets[id * 4] = nOff / 12;
    offsets[id * 4 + 1] = iOff;
    offsets[id * 4 + 2] = tOff / 16;
    nOff += bn.length; iOff += bi.length; tOff += bt.length;
  });
  const blasNodeBuffer = device.createBuffer({size: Math.max(48, allNodes.byteLength),
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(blasNodeBuffer, 0, allNodes);
  const blasIndexBuffer = device.createBuffer({size: Math.max(4, allIndices.byteLength),
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(blasIndexBuffer, 0, allIndices);
  const blasTriBuffer = device.createBuffer({size: Math.max(64, allTris.byteLength),
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(blasTriBuffer, 0, allTris);
  const offsetBuffer = device.createBuffer({size: offsets.byteLength,
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(offsetBuffer, 0, offsets);
  const paramsBuffer = device.createBuffer({size: 80, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
  const base = {probes: options.probes || 256, rays: options.rays || 16,
    boundsMin: options.boundsMin || [-2.5, -1, -2.5], boundsMax: options.boundsMax || [2.5, 2.5, 2.5],
    sun: options.sun || [0.35, 0.9, 0.25], bounceGain: 0.9};
  return {tlas, caps, mode: mode.mode, fallbackReason: mode.fallback_reason,
    tlasNodeBuffer, instBuffer, blasNodeBuffer, blasIndexBuffer, blasTriBuffer,
    offsetBuffer, paramsBuffer, params: packParams(base),
    pack: sunDir => packParams({...base, sun: sunDir || base.sun})};
}

export function destroyRtSceneAccel(scene) {
  scene.tlasNodeBuffer.destroy(); scene.instBuffer.destroy();
  scene.blasNodeBuffer.destroy(); scene.blasIndexBuffer.destroy();
  scene.blasTriBuffer.destroy(); scene.offsetBuffer.destroy();
  scene.paramsBuffer.destroy();
}
