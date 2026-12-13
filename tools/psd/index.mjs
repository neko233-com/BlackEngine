import { createHash, randomUUID } from 'node:crypto';
import { closeSync, existsSync, fstatSync, fsyncSync, lstatSync, mkdirSync, openSync, readFileSync,
  renameSync, unlinkSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import psd from 'ag-psd';
import pngjs from 'pngjs';
import { validatePsd, MAX_FILE, requireValid } from './validate.mjs';

psd.initializeCanvas(() => { throw new Error('Unexpected request for Canvas'); },
  (width,height) => ({ width, height, data: new Uint8ClampedArray(width * height * 4) }));

const hash = buffer => createHash('sha256').update(buffer).digest('hex');
const MAGIC = 'be.psd/1';
function layerId(layer, parent, name, kind) {
  if (layer.id != null && layer.id !== 0) {
    requireValid(Number.isSafeInteger(layer.id) && layer.id > 0 && layer.id <= 4294967295, 'Invalid Photoshop layer ID');
    return layer.id;
  }
  // A disjoint namespace for tools which do not export lyid. Never key by stack order.
  return 4294967296 + Number.parseInt(hash(JSON.stringify([parent, kind, name])).slice(0,12),16);
}

function raster(layer, opacity) {
  const image = layer.imageData;
  requireValid(image && image.width > 0 && image.height > 0 && image.data.length === 4 * image.width * image.height,
    'Missing raster pixels: ' + layer.name);
  const data = Buffer.from(image.data);
  if (opacity !== 255) {
    for (let i=3; i<data.length; i+=4) data[i] = Math.round(data[i] * opacity / 255);
  }
  return pngjs.PNG.sync.write({ width: image.width, height: image.height, data });
}

export function parsePsd(bytes) {
  const { width, height } = validatePsd(bytes);
  const warnings = new Set();
  const doc = psd.readPsd(bytes, {
    useImageData: true, skipThumbnail: true, skipLinkedFilesData: true, skipCompositeImageData: true,
    imageResourcesWhitelist: [], totalMemoryLimit: 384 * 1024 * 1024,
    strict: true, throwForMissingFeatures: true, logMissingFeatures: true,
    log: line => warnings.add(String(line))
  });
  const layers = [], ids = new Set(), textures = new Map();
  function visit(layer, parent, depth) {
    requireValid(depth <= 24 && layers.length < 512, 'At most 24 levels and 512 layers');
    const group = Array.isArray(layer.children);
    const kind = group ? 'group' : 'image';
    const name = layer.name;
    requireValid(typeof name === 'string' && name.trim() && Buffer.byteLength(name) <= 512 &&
      !/[\u0000-\u001f\u007f]/u.test(name) && name.isWellFormed(), 'Invalid layer name');
    const id = layerId(layer, parent, name, kind);
    requireValid(!ids.has(id), 'Duplicate layer ID or ambiguous ID-less siblings: ' + name);
    ids.add(id);
    const opacity = Math.round(layer.opacity * 255);
    requireValid(layer.blendMode === 'normal' || (group && layer.blendMode === 'pass through'), 'Unsupported blend: ' + name);
    requireValid(!group || opacity === 255, 'Group opacity is not supported: ' + name);
    for (const key of ['mask','realMask','vectorMask','vectorFill','vectorStroke','effects','text','placedLayer',
      'adjustment','clipping','filter','artboard','smartObject','animationFrames']) {
      requireValid(!layer[key], 'Rasterize ' + key + ' before import: ' + name);
    }
    requireValid(layer.fillOpacity == null || layer.fillOpacity === 1, 'Unsupported fill opacity: ' + name);
    const row = { id, parent, kind, x: layer.left, y: layer.top, width: layer.right-layer.left,
      height: layer.bottom-layer.top, visible: !layer.hidden, opacity, asset: '-', name };
    layers.push(row);
    if (group) {
      requireValid(layer.children.length, 'Empty group: ' + name);
      const children = layer.children.map(child => visit(child,id,depth+1));
      row.x = Math.min(...children.map(c => c.x));
      row.y = Math.min(...children.map(c => c.y));
      row.width = Math.max(...children.map(c => c.x+c.width)) - row.x;
      row.height = Math.max(...children.map(c => c.y+c.height)) - row.y;
    } else {
      const png = raster(layer, opacity);
      row.asset = 'layers/' + hash(png) + '.png';
      textures.set(row.asset, png);
    }
    return row;
  }
  for (const child of doc.children ?? []) visit(child,0,1);
  requireValid(textures.size > 0, 'PSD contains no renderable raster layers');
  const lines = [[MAGIC,width,height], ...layers.map(l => [l.id,l.parent,l.kind,l.x,l.y,l.width,l.height,
    +l.visible,l.opacity,l.asset,l.name])];
  const prefab = lines.map(line => line.join('\t')).join('\n') + '\n';
  return { width, height, layers, textures, prefab, warnings: [...warnings] };
}

function checkNoLinks(path) {
  for (let p=resolve(path); ;p=dirname(p)) {
    requireValid(!lstatSync(p, { throwIfNoEntry:false })?.isSymbolicLink(), 'Refusing linked path: ' + p);
    if (dirname(p) === p) return;
  }
}

function read(path, limit) {
  checkNoLinks(path);
  const fd = openSync(path,'r');
  try {
    const stat = fstatSync(fd);
    requireValid(stat.isFile() && stat.size <= limit, 'Invalid or oversized file: ' + path);
    return readFileSync(fd);
  } finally { closeSync(fd); }
}

function atomic(path, data) {
  const temp = join(dirname(path), '.' + randomUUID() + '.tmp');
  const fd = openSync(temp, 'wx');
  try {
    try {
      writeFileSync(fd,data);
      fsyncSync(fd);
    } finally { closeSync(fd); }
    renameSync(temp,path);
  } finally {
    if (existsSync(temp)) unlinkSync(temp);
  }
}

// The descriptor is the only commit point. Immutable PNGs are also valid for
// open readers of earlier generations; don't delete them during an import.
export function importPsd(file, destination) {
  requireValid(typeof file === 'string' && /\.psd$/i.test(file), 'Expected a .psd file path');
  const out = resolve(destination);
  const target = join(out,'prefab.bepsd');
  checkNoLinks(out);
  mkdirSync(out,{recursive:true});
  const lock = join(out,'.psd-import.lock');
  const fd = openSync(lock,'wx');
  try {
    const old = existsSync(target) ? read(target,512*1024) : null;
    requireValid(!old || old.toString('utf8').startsWith(MAGIC+'\t'), 'Refusing to replace unrelated prefab');
    const bytes = read(file,MAX_FILE);
    const parsed = parsePsd(bytes);
    const { width, height, layers, textures, prefab, warnings } = parsed;
    checkNoLinks(join(out,'layers'));
    mkdirSync(join(out,'layers'),{recursive:true});
    let written = 0;
    for (const [asset,png] of textures) {
      const path = join(out,asset);
      checkNoLinks(path);
      if (existsSync(path) && read(path,160 * 1024 * 1024).equals(png)) continue;
      atomic(path,png);
      written++;
    }
    checkNoLinks(target);
    requireValid(read(file,MAX_FILE).equals(bytes), 'PSD changed during import');
    requireValid(old ? read(target,512*1024).equals(old) : !existsSync(target), 'Prefab changed during import');
    const changed = !old?.equals(Buffer.from(prefab));
    if (changed) atomic(target,prefab);
    return { path:target, width, height, layers:layers.length, written, reused:textures.size-written, changed, warnings };
  } finally {
    closeSync(fd);
    unlinkSync(lock);
  }
}
