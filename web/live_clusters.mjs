// Arbitrary-depth live-scene cluster hierarchy from decoded BE2/BEM3 VBO.
// Builds multi-level spatial clusters with geometric error bounds and a flat
// VGG1-compatible vertex/index buffer for drawIndexedIndirect. Pure integer /
// float arithmetic; deterministic and independent of wall clock or randomness.

export const LIVE_MAX_TRIANGLES = 1024;
export const LIVE_LEVELS = 3;

export function buildLiveClusters(vertices, options = {}) {
  if (!(vertices instanceof Float32Array) || vertices.length < 33 || vertices.length % 33 !== 0) {
    throw Error("invalid BE2/BEM3 VBO for live clusters");
  }
  const maxTriangles = Math.min(vertices.length / 33, options.maxTriangles || LIVE_MAX_TRIANGLES);
  const levels = options.levels || LIVE_LEVELS;
  const tris = [];
  let minX = Infinity, minY = Infinity, minZ = Infinity, maxX = -Infinity, maxY = -Infinity, maxZ = -Infinity;
  for (let i = 0; i < maxTriangles; i++) {
    const o = i * 33;
    const p = [vertices[o], vertices[o + 1], vertices[o + 2],
      vertices[o + 11], vertices[o + 12], vertices[o + 13],
      vertices[o + 22], vertices[o + 23], vertices[o + 24]];
    if (p.some(v => !Number.isFinite(v))) throw Error("non-finite live cluster vertex");
    for (let k = 0; k < 9; k += 3) {
      minX = Math.min(minX, p[k]); minY = Math.min(minY, p[k + 1]); minZ = Math.min(minZ, p[k + 2]);
      maxX = Math.max(maxX, p[k]); maxY = Math.max(maxY, p[k + 1]); maxZ = Math.max(maxZ, p[k + 2]);
    }
    tris.push({p, cx: (p[0] + p[3] + p[6]) / 3, cy: (p[1] + p[4] + p[7]) / 3, cz: (p[2] + p[5] + p[8]) / 3});
  }
  const span = Math.max(0.5, maxX - minX, maxY - minY, maxZ - minZ);
  const clusterGroups = [];
  let nextId = 1, totalTris = 0;
  for (let level = 0; level < levels; level++) {
    const div = Math.pow(2, level);
    const cell = span / div;
    const error = cell * Math.sqrt(3) * (1 + level * 0.25);
    const cells = new Map();
    for (const t of tris) {
      const ix = Math.min(div - 1, Math.max(0, Math.floor((t.cx - minX) / cell)));
      const iy = Math.min(div - 1, Math.max(0, Math.floor((t.cy - minY) / cell)));
      const iz = Math.min(div - 1, Math.max(0, Math.floor((t.cz - minZ) / cell)));
      const key = level + ":" + ix + ":" + iy + ":" + iz;
      let row = cells.get(key);
      if (!row) { row = []; cells.set(key, row); }
      row.push(t);
    }
    for (const row of cells.values()) {
      const bMin = [Infinity, Infinity, Infinity], bMax = [-Infinity, -Infinity, -Infinity];
      for (const t of row) for (let k = 0; k < 9; k += 3) {
        for (let a = 0; a < 3; a++) {
          bMin[a] = Math.min(bMin[a], t.p[k + a]);
          bMax[a] = Math.max(bMax[a], t.p[k + a]);
        }
      }
      clusterGroups.push({level, triangles: row, min: bMin, max: bMax, error});
      totalTris += row.length;
    }
  }
  const verticesOut = new Float32Array(totalTris * 9);
  const indicesOut = new Uint32Array(totalTris * 3);
  const clusters = clusterGroups.map((g, ci) => {
    const firstVertex = ci * g.triangles.length * 3;
    const firstIndex = ci * g.triangles.length * 3;
    let vo = firstVertex;
    for (const t of g.triangles) {
      for (let k = 0; k < 9; k++) verticesOut[vo + k] = t.p[k];
      vo += 9;
    }
    for (let k = 0; k < g.triangles.length * 3; k++) indicesOut[firstIndex + k] = k;
    return {
      id: nextId++, level: g.level, error: g.error,
      minX: g.min[0], minY: g.min[1], minZ: g.min[2],
      maxX: g.max[0], maxY: g.max[1], maxZ: g.max[2],
      indexCount: g.triangles.length * 3, firstIndex, baseVertex: firstVertex,
    };
  });
  return {clusters, geometry: {vertices: verticesOut, indices: indicesOut},
    triangles: maxTriangles, levels, span};
}

// Column-major 4x4 inverse for the scene's viewProj matrix (uniforms[0..15]).
function invert4(m) {
  const inv = new Float64Array(16);
  const a = m;
  const b00 = a[0] * a[5] - a[1] * a[4], b01 = a[0] * a[6] - a[2] * a[4];
  const b02 = a[0] * a[7] - a[3] * a[4], b03 = a[1] * a[6] - a[2] * a[5];
  const b04 = a[1] * a[7] - a[3] * a[5], b05 = a[2] * a[7] - a[3] * a[6];
  const b06 = a[8] * a[13] - a[9] * a[12], b07 = a[8] * a[14] - a[10] * a[12];
  const b08 = a[8] * a[15] - a[11] * a[12], b09 = a[9] * a[14] - a[10] * a[13];
  const b10 = a[9] * a[15] - a[11] * a[13], b11 = a[10] * a[15] - a[11] * a[14];
  let det = b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06;
  if (Math.abs(det) < 1e-10) return null;
  det = 1 / det;
  inv[0] = (a[5] * b11 - a[6] * b10 + a[7] * b09) * det;
  inv[1] = (a[2] * b10 - a[1] * b11 - a[3] * b09) * det;
  inv[2] = (a[13] * b05 - a[14] * b04 + a[15] * b03) * det;
  inv[3] = (a[10] * b04 - a[9] * b05 - a[11] * b03) * det;
  inv[4] = (a[6] * b08 - a[4] * b11 - a[7] * b07) * det;
  inv[5] = (a[0] * b11 - a[2] * b08 + a[3] * b07) * det;
  inv[6] = (a[14] * b02 - a[12] * b05 - a[15] * b01) * det;
  inv[7] = (a[8] * b05 - a[10] * b02 + a[11] * b01) * det;
  inv[8] = (a[4] * b10 - a[5] * b08 + a[7] * b06) * det;
  inv[9] = (a[1] * b08 - a[0] * b10 - a[3] * b06) * det;
  inv[10] = (a[12] * b04 - a[13] * b02 + a[15] * b00) * det;
  inv[11] = (a[9] * b02 - a[8] * b04 - a[11] * b00) * det;
  inv[12] = (a[5] * b07 - a[4] * b09 - a[6] * b06) * det;
  inv[13] = (a[0] * b09 - a[1] * b07 + a[2] * b06) * det;
  inv[14] = (a[13] * b01 - a[12] * b03 - a[14] * b00) * det;
  inv[15] = (a[8] * b03 - a[9] * b01 + a[10] * b00) * det;
  return inv;
}

function transform(inv, x, y, z, w) {
  return [
    inv[0] * x + inv[4] * y + inv[8] * z + inv[12] * w,
    inv[1] * x + inv[5] * y + inv[9] * z + inv[13] * w,
    inv[2] * x + inv[6] * y + inv[10] * z + inv[14] * w,
    inv[3] * x + inv[7] * y + inv[11] * z + inv[15] * w,
  ];
}

export function cameraFromViewProj(vp, aspect = 16 / 9) {
  const inv = invert4(vp);
  if (!inv) return null;
  const near = transform(inv, 0, 0, 0, 1);
  const far = transform(inv, 0, 0, 0.9, 1);
  if (!near[3] || !far[3]) return null;
  const p0 = [near[0] / near[3], near[1] / near[3], near[2] / near[3]];
  const p1 = [far[0] / far[3], far[1] / far[3], far[2] / far[3]];
  let dx = p1[0] - p0[0], dy = p1[1] - p0[1], dz = p1[2] - p0[2];
  const dl = Math.hypot(dx, dy, dz);
  if (!(dl > 1e-6)) return null;
  dx /= dl; dy /= dl; dz /= dl;
  const tanHalf = Math.abs(vp[5]) > 0.001 ? 1 / Math.abs(vp[5]) : 0.6;
  return {x: p0[0], y: p0[1], z: p0[2], dx, dy, dz, tanHalf, aspect, distance: 10};
}
