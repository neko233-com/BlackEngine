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
  const nodeBuffer = device.createBuffer({size: packBvh(bvh).byteLength,
    usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(nodeBuffer, 0, packBvh(bvh));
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
    params: packParams(base),
    pack: sunDir => packParams({...base, sun: sunDir || base.sun})};
}

export function packParams({probes, rays = 16, boundsMin = [-2.5, -1, -2.5],
                            boundsMax = [2.5, 2.5, 2.5], sun = [0.35, 0.9, 0.25], bounceGain = 0.9, sunIntensity = 0.6}) {
  const buf = new ArrayBuffer(80), f = new Float32Array(buf), u = new Uint32Array(buf);
  u[0] = probes; u[1] = rays; u[2] = 0; u[3] = 0;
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
