// Offline asset importer, Node 22+. BTX1 images and BTX2 arrays share a 12-byte header.
import { existsSync, lstatSync, mkdirSync, readFileSync, readdirSync, renameSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { dirname, join, relative, resolve, sep } from 'node:path';
import { crc32, inflateSync } from 'node:zlib';
import { fileURLToPath, pathToFileURL } from 'node:url';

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
  // Filter type is constant per row: specialize each loop so the unfilter keeps
  // no per-pixel dispatch. Paeth and Average stay sequential by nature.
  const rowBytes = w * channels;
  let dst = offset;
  for (let row = 0, base = 0; row < h; row++, base += stride) {
    const type = raw[base];
    check(type <= 4, 'Bad PNG filter');
    const cur = base + 1, up = cur - stride, first = row > 0;
    if (type === 1) {
      for (let j = channels; j < rowBytes; j++) raw[cur+j] = (raw[cur+j] + raw[cur+j-channels]) & 255;
    } else if (type === 2) {
      if (first) { for (let j = 0; j < rowBytes; j++) raw[cur+j] = (raw[cur+j] + raw[up+j]) & 255; }
    } else if (type === 3) {
      if (first) {
        for (let j = 0; j < channels; j++) raw[cur+j] = (raw[cur+j] + (raw[up+j] >> 1)) & 255;
        for (let j = channels; j < rowBytes; j++) {
          raw[cur+j] = (raw[cur+j] + ((raw[cur+j-channels] + raw[up+j]) >> 1)) & 255;
        }
      } else {
        for (let j = channels; j < rowBytes; j++) raw[cur+j] = (raw[cur+j] + (raw[cur+j-channels] >> 1)) & 255;
      }
    } else if (type === 4) {
      if (first) {
        for (let j = 0; j < channels; j++) raw[cur+j] = (raw[cur+j] + raw[up+j]) & 255;
        for (let j = channels; j < rowBytes; j++) {
          const a = raw[cur+j-channels], b = raw[up+j], c = raw[up+j-channels];
          const p = a + b - c;
          let pa = p - a; if (pa < 0) pa = -pa;
          let pb = p - b; if (pb < 0) pb = -pb;
          let pc = p - c; if (pc < 0) pc = -pc;
          raw[cur+j] = (raw[cur+j] + (pa <= pb && pa <= pc ? a : pb <= pc ? b : c)) & 255;
        }
      } else {
        for (let j = channels; j < rowBytes; j++) raw[cur+j] = (raw[cur+j] + raw[cur+j-channels]) & 255;
      }
    }
    if (channels === 4) {
      raw.copy(out, dst, cur, cur + rowBytes);
      dst += rowBytes;
    } else {
      const end = cur + rowBytes;
      for (let s = cur; s < end; s += 3) {
        out[dst++] = raw[s]; out[dst++] = raw[s+1]; out[dst++] = raw[s+2]; out[dst++] = 255;
      }
    }
  }
  return out;
}

function sourceBytes(path) {
  const stat = lstatSync(path);
  check(stat.isFile() && stat.size <= 32*1024*1024, 'Expected regular texture source up to 32 MiB');
  const data = readFileSync(path);
  check(data.length === stat.size, 'Texture changed during import');
  return data;
}

function decodeSource(path, data) {
  return /\.png$/i.test(path) ? fromPng(data) : JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(data));
}

function source(path) {
  return decodeSource(path, sourceBytes(path));
}

const GUID_PATTERN = /^[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}$/;

function readGuidMap(root) {
  const map = new Map();
  const stack = [root];
  let count = 0;
  while (stack.length) {
    const dir = stack.pop();
    for (const name of readdirSync(dir)) {
      if (name.endsWith('~')) continue;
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
      const targets={android:"astc",ios:"astc",windows:"bc7",macos:"rgba8",linux:"rgba8",
        web:"rgba8",wechat:"rgba8",douyin:"rgba8",taptap:"rgba8"};
      const settings=doc?.texture;
      check(doc !== null && typeof doc === 'object' && !Array.isArray(doc) &&
        (Object.keys(doc).length === 2 || (Object.keys(doc).length===3 && settings &&
          typeof settings==="object" && Object.keys(settings).length &&
          Object.entries(settings).every(([p,v])=>Object.hasOwn(targets,p) && (v==="rgba8" || v===targets[p])))) &&
        doc.format === 'be.asset/1' &&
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

// Resolve every layer source of a be.layers/1 descriptor without decoding pixels.
function layerFiles(input, doc, dependencies) {
  const layers = doc.layers;
  check(Object.keys(doc).length === 2 && Array.isArray(layers) && layers.length >= 2 && layers.length <= 64,
    'Expected 2..64 texture layers');
  const root = dirname(resolve(input));
  const context = {};
  const files = [];
  for (let i=0; i<layers.length; i++) {
    const item = layers[i];
    check(item?.id === i+1 && Object.keys(item).length === 2, 'Expected ordered layer IDs 1..N');
    const file = layerPath(root, item.source, context);
    if (dependencies) dependencies.add(file);
    files.push(file);
  }
  return files;
}

function probe(input) {
  const data = sourceBytes(input);
  if (/\.png$/i.test(input)) return {files: [input], deps: []};
  const doc = JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(data));
  if (doc?.format !== 'be.layers/1') return {files: [input], deps: []};
  const deps = layerFiles(input, doc);
  return {files: [input, ...deps], deps};
}

export function cookTexture(input, dependencies = new Set()) {
  const doc = source(input);
  if (Buffer.isBuffer(doc)) return doc;
  if (doc?.format !== 'be.layers/1') return fromPalette(doc);
  const layers = doc.layers;
  const files = layerFiles(input, doc, dependencies);
  let result, width, height;
  for (let i=0; i<files.length; i++) {
    const raw = source(files[i]);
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

function sha256Hex(data) {
  return createHash('sha256').update(data).digest('hex');
}

// Content-addressed key: platform, output directory and absolute paths never
// participate, so switching export targets reuses the cooked texture.
function cacheKey(probeResult) {
  const hash = createHash('sha256');
  hash.update('texture-cook/1:');
  hash.update(sha256Hex(readFileSync(fileURLToPath(import.meta.url))));
  for (const file of probeResult.files) hash.update('\n' + sha256Hex(readFileSync(file)));
  return hash.digest('hex');
}

function readCached(cacheDir, key) {
  const entry = join(cacheDir, key + '.betex');
  const pointer = entry + '.sha256';
  try {
    if (!existsSync(entry) || !existsSync(pointer)) return null;
    const want = readFileSync(pointer, 'latin1').trim();
    const bytes = readFileSync(entry);
    const tag = bytes.toString('ascii', 0, 4);
    if ((tag !== 'BTX1' && tag !== 'BTX2') || want !== sha256Hex(bytes)) return null;
    return bytes;
  } catch { return null; }
}

function storeCached(cacheDir, key, bytes) {
  try {
    mkdirSync(cacheDir, {recursive: true});
    const entry = join(cacheDir, key + '.betex');
    const suffix = '.' + process.pid + '.' + Math.random().toString(16).slice(2) + '.tmp';
    writeFileSync(entry + suffix, bytes);
    renameSync(entry + suffix, entry);
    writeFileSync(entry + '.sha256' + suffix, sha256Hex(bytes));
    renameSync(entry + '.sha256' + suffix, entry + '.sha256');
  } catch { /* the cache is optional; the cooked output already exists */ }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    let input = null, output = null, depsOut = false, cacheDir = null, rebuild = false;
    const argv = process.argv.slice(2);
    for (let i = 0; i < argv.length; i++) {
      const arg = argv[i];
      if (arg === '--deps') depsOut = true;
      else if (arg === '--cache') { cacheDir = argv[++i]; check(typeof cacheDir === 'string' && cacheDir.length > 0, 'Missing cache directory'); }
      else if (arg === '--rebuild') rebuild = true;
      else if (input === null) input = arg;
      else if (output === null) output = arg;
      else throw new Error('Unexpected argument: ' + arg);
    }
    check(typeof input === 'string' && typeof output === 'string', 'Expected input and output paths');
    const deps = new Set();
    let bytes = null;
    if (cacheDir) {
      const shape = probe(input);
      const key = cacheKey(shape);
      if (!rebuild) bytes = readCached(cacheDir, key);
      if (bytes) {
        writeFileSync(output, bytes, {flag:'wx'});
        for (const dep of shape.deps) deps.add(dep);
      } else {
        bytes = cookTexture(input, deps);
        writeFileSync(output, bytes, {flag:'wx'});
        storeCached(cacheDir, key, bytes);
      }
    } else {
      bytes = cookTexture(input, deps);
      writeFileSync(output, bytes, {flag:'wx'});
    }
    const array = bytes.toString('ascii',0,4) === 'BTX2';
    if (depsOut) console.log(JSON.stringify([...deps]));
    else if (array) console.log('BTX2 ' + bytes.readUInt16LE(4) + 'x' + bytes.readUInt16LE(6) + 'x' + bytes.readUInt32LE(8));
    else console.log('BTX1 ' + bytes.readUInt32LE(4) + 'x' + bytes.readUInt32LE(8));
  } catch (error) {
    console.error('Texture: ' + error.message);
    process.exitCode = 1;
  }
}
