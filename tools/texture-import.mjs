// Offline asset importer, Node 22+. BTX1 images and BTX2 arrays share a 12-byte header.
import { existsSync, lstatSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { dirname, join, relative, resolve, sep } from 'node:path';
import { crc32, inflateSync } from 'node:zlib';
import { pathToFileURL } from 'node:url';

function check(ok, reason) {
  if (!ok) throw new Error(reason);
}

function header(w, h) {
  check(w > 0 && h > 0 && w <= 2048 && h <= 2048, 'Dimensions must be 1..2048');
  const bytes = Buffer.alloc(12 + w * h * 4);
  bytes.write('BTX1');
  bytes.writeUInt32LE(w, 4);
  bytes.writeUInt32LE(h, 8);
  return bytes;
}

export function fromPalette(doc) {
  check(doc?.format === 'be.texture/1' && Array.isArray(doc.rows) &&
    doc.palette && typeof doc.palette === 'object' && !Array.isArray(doc.palette) &&
    Object.keys(doc).length === 3, 'Expected be.texture/1 palette and rows');
  const colors = new Map();
  for (const [k, v] of Object.entries(doc.palette)) {
    check(/^[!-~]$/.test(k) && typeof v === 'string' && /^[0-9a-fA-F]{8}$/.test(v),
      'Use one visible ASCII character and RRGGBBAA per palette entry');
    colors.set(k, Number.parseInt(v, 16));
  }
  const w = doc.rows[0]?.length;
  const out = header(w, doc.rows.length);
  let offset = 12;
  for (const row of doc.rows) {
    check(typeof row === 'string' && row.length === w, 'Inconsistent texture row');
    for (const key of row) {
      check(colors.has(key), 'Undefined palette character: ' + key);
      out.writeUInt32BE(colors.get(key), offset);
      offset += 4;
    }
  }
  return out;
}

function paeth(a, b, c) {
  const da = Math.abs(b-c), db = Math.abs(a-c), dc = Math.abs(a+b-2*c);
  return da <= db && da <= dc ? a : db <= dc ? b : c;
}

// Reject unsupported image modes rather than silently dropping transparency or animation.
export function fromPng(file) {
  return decodePng(file, header, 12);
}

// Frame evidence is not an importable texture. Keep BTX limits independent:
// captures may be 4K, but must match the reported drawable exactly.
export function readFramePixels(file, width, height) {
  return decodePng(file, (w,h) => {
    check(w === width && h === height && w > 0 && h > 0 && w <= 8192 && h <= 8192 &&
      w*h <= 16777216, 'Invalid capture dimensions');
    return Buffer.alloc(w*h*4);
  }, 0);
}

function decodePng(file, allocate, offset) {
  check(file.subarray(0,8).toString('hex') === '89504e470d0a1a0a', 'PNG signature');
  let w, h, channels, out, ended = false, pastData = false, hasPalette = false;
  const chunks = [];
  for (let p = 8; p < file.length;) {
    check(!ended && p+12 <= file.length, 'PNG trailing or truncated chunk');
    const size = file.readUInt32BE(p);
    const end = p+8+size;
    check(end + 4 <= file.length && crc32(file.subarray(p+4,end)) === file.readUInt32BE(end), 'PNG size/CRC');
    const tag = file.toString('latin1', p+4, p+8);
    check(/^[A-Za-z]{2}[A-Z][A-Za-z]$/.test(tag), 'Bad PNG tag');
    const data = file.subarray(p+8,end);
    if (p === 8) {
      check(tag === 'IHDR' && size === 13 && data[8] === 8 && [2,6].includes(data[9]) &&
        data[10] === 0 && data[11] === 0 && data[12] === 0, 'Use RGB8/RGBA8 non-interlaced PNG');
      w = data.readUInt32BE(0); h = data.readUInt32BE(4);
      channels = data[9] === 6 ? 4 : 3;
      out = allocate(w,h);
    } else if (tag === 'IDAT') {
      check(!pastData && chunks.length < 65536, 'Non-contiguous or excessive PNG data chunks');
      chunks.push(data);
    } else if (tag === 'IEND') {
      check(size === 0 && chunks.length, 'Invalid PNG end');
      ended = true;
    } else if (tag === 'PLTE') {
      check(!hasPalette && !chunks.length && size > 0 && size <= 768 && size % 3 === 0, 'Invalid PNG PLTE');
      hasPalette = true;
    } else {
      check(tag[0] >= 'a' && !['tRNS','acTL','fcTL','fdAT'].includes(tag), 'Unsupported PNG chunk: ' + tag);
      if (chunks.length) pastData = true;
    }
    p = end + 4;
  }
  check(ended, 'Missing PNG IEND');
  const stride = w * channels + 1, length = stride * h;
  const compressed = Buffer.concat(chunks);
  const {buffer: raw, engine} = inflateSync(compressed, {maxOutputLength:length, info:true});
  check(raw.length === length && engine.bytesWritten === compressed.length, 'Invalid PNG scanline length');
  let dst = offset;
  for (let row = 0; row < h; row++) {
    const type = raw[row * stride];
    check(type <= 4, 'Bad PNG filter');
    for (let j = 0, i = row * stride + 1; j < stride-1; j++, i++) {
      const a = j >= channels ? raw[i-channels] : 0;
      const b = row ? raw[i-stride] : 0;
      const c = row && j >= channels ? raw[i-stride-channels] : 0;
      const d = type === 0 ? 0 : type === 1 ? a : type === 2 ? b :
        type === 3 ? (a+b) >> 1 : paeth(a,b,c);
      out[dst++] = raw[i] = (raw[i] + d) & 255;
      if (channels === 3 && j % 3 === 2) out[dst++] = 255;
    }
  }
  return out;
}

function source(path) {
  const stat = lstatSync(path);
  check(stat.isFile() && stat.size <= 32*1024*1024, 'Expected regular texture source up to 32 MiB');
  const data = readFileSync(path);
  check(data.length === stat.size, 'Texture changed during import');
  return /\.png$/i.test(path) ? fromPng(data) : JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(data));
}

const GUID_PATTERN = /^[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}$/;

function readGuidMap(root) {
  const map = new Map();
  const stack = [root];
  let count = 0;
  while (stack.length) {
    const dir = stack.pop();
    for (const name of readdirSync(dir)) {
      const full = join(dir, name);
      const stat = lstatSync(full);
      check(!stat.isSymbolicLink(), 'Layer links are forbidden');
      const rel = relative(root, full).split(sep).join('/');
      if (stat.isDirectory()) {
        check(rel.length <= 200, 'Layer metadata path too deep');
        stack.push(full);
        continue;
      }
      check(rel.length <= 240, 'Layer metadata path too long');
      if (!name.endsWith('.meta')) continue;
      count += 1;
      check(count <= 65536, 'Too many asset metadata files');
      check(stat.isFile() && stat.size <= 1024, 'Invalid asset metadata: ' + rel);
      const text = new TextDecoder('utf-8', {fatal:true}).decode(readFileSync(full));
      let doc;
      try { doc = JSON.parse(text); } catch { throw new Error('Invalid asset metadata: ' + rel); }
      check(doc !== null && typeof doc === 'object' && !Array.isArray(doc) &&
        Object.keys(doc).length === 2 && doc.format === 'be.asset/1' &&
        typeof doc.guid === 'string' && GUID_PATTERN.test(doc.guid), 'Invalid asset metadata: ' + rel);
      check(!map.has(doc.guid), 'Duplicate asset GUID: ' + doc.guid);
      check(rel.length > 5, 'Invalid asset metadata: ' + rel);
      map.set(doc.guid, rel.slice(0, -5));
    }
  }
  return map;
}

function layerPath(root, path, context) {
  check(typeof path === 'string' && path.length > 0, 'Expected relative PNG or palette JSON');
  if (path.startsWith('guid:')) {
    const id = path.slice(5);
    check(GUID_PATTERN.test(id), 'Invalid layer GUID reference');
    if (!context.guids) context.guids = readGuidMap(root);
    check(context.guids.has(id), 'Unknown layer asset GUID: ' + id);
    path = context.guids.get(id);
  }
  check(/\.(json|png)$/i.test(path), 'Expected relative PNG or palette JSON');
  for (const part of path.split('/')) {
    check(/^[\p{L}\p{N}_-][\p{L}\p{N}_. -]*$/u.test(part) && !/[. ]$/.test(part) &&
      !/^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)/i.test(part), 'Invalid layer path');
    root = join(root, part);
    check(existsSync(root), 'Missing layer source');
    check(!lstatSync(root).isSymbolicLink(), 'Layer links are forbidden');
  }
  return root;
}

export function cookTexture(input, dependencies = new Set()) {
  const doc = source(input);
  if (Buffer.isBuffer(doc)) return doc;
  if (doc?.format !== 'be.layers/1') return fromPalette(doc);
  const layers = doc.layers;
  check(Object.keys(doc).length === 2 && Array.isArray(layers) && layers.length >= 2 && layers.length <= 64,
    'Expected 2..64 texture layers');
  let result, width, height;
  const root = dirname(resolve(input));
  const context = {};
  for (let i=0; i<layers.length; i++) {
    const item = layers[i];
    check(item?.id === i+1 && Object.keys(item).length === 2, 'Expected ordered layer IDs 1..N');
    const file = layerPath(root, item.source, context);
    dependencies.add(file);
    const raw = source(file);
    const image = Buffer.isBuffer(raw) ? raw : fromPalette(raw);
    const w = image.readUInt32LE(4), h = image.readUInt32LE(8);
    if (!i) {
      check(w*h*layers.length <= 4194304, 'Texture array exceeds 4M texels');
      width = w;
      height = h;
      result = Buffer.alloc(12+w*h*layers.length*4);
      result.write('BTX2');
      result.writeUInt16LE(w,4);
      result.writeUInt16LE(h,6);
      result.writeUInt32LE(layers.length,8);
    }
    check(w === width && h === height, 'Texture layer dimensions differ');
    image.copy(result, 12+i*w*h*4, 12);
  }
  return result;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    const [, , input, output] = process.argv;
    const deps = new Set();
    const bytes = cookTexture(input, deps);
    writeFileSync(output, bytes, {flag:'wx'});
    const array = bytes.toString('ascii',0,4) === 'BTX2';
    if (process.argv[4] === '--deps') console.log(JSON.stringify([...deps]));
    else if (array) console.log('BTX2 ' + bytes.readUInt16LE(4) + 'x' + bytes.readUInt16LE(6) + 'x' + bytes.readUInt32LE(8));
    else console.log('BTX1 ' + bytes.readUInt32LE(4) + 'x' + bytes.readUInt32LE(8));
  } catch (error) {
    console.error('Texture: ' + error.message);
    process.exitCode = 1;
  }
}
