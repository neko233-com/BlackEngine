// Host-side BEAB packer shared by the WeChat exporter and tests.
import {createHash} from 'node:crypto';
const FORMAT = 'be.assetbundle/1';
const VERSION = 1;
const MAGIC = Buffer.from('BEAB', 'ascii');
const MAX_HEADER = 4 * 1024 * 1024;
const MAX_FILES = 4096;
const safePath = value => typeof value === 'string' && value.length >= 1 && value.length <= 240 &&
  /^[A-Za-z0-9._/-]+$/.test(value) && !value.startsWith('/') &&
  value.split('/').every(part => part && part !== '.' && part !== '..');
const safeName = value => typeof value === 'string' && /^[A-Za-z0-9_.-]{1,80}$/.test(value);
function check(ok, message) { if (!ok) throw Error(message || 'Invalid assetbundle'); }

export function encodeAssetBundle(name, files) {
  check(safeName(name), 'Invalid assetbundle name: ' + name);
  const entries = files instanceof Map ? [...files.entries()] : Object.entries(files || {});
  check(entries.length >= 1 && entries.length <= MAX_FILES, 'Invalid assetbundle file count');
  entries.sort((a, b) => a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0);
  const hash = createHash('sha256');
  const rows = [], payloads = [];
  let offset = 0;
  for (const [path, value] of entries) {
    check(safePath(path), 'Invalid assetbundle path: ' + path);
    const data = Buffer.isBuffer(value) ? value : Buffer.from(value);
    const sha256 = createHash('sha256').update(data).digest('hex');
    rows.push({path, offset, size: data.length, sha256});
    hash.update(Buffer.from(path + '\0' + data.length + '\0' + sha256 + '\n', 'ascii'));
    payloads.push(data);
    offset += data.length;
  }
  const header = Buffer.from(JSON.stringify({
    format: FORMAT, name, hash: hash.digest('hex'), files: rows
  }), 'ascii');
  check(header.length <= MAX_HEADER, 'Assetbundle header too large');
  const prefix = Buffer.alloc(12);
  MAGIC.copy(prefix, 0);
  prefix.writeUInt32LE(VERSION, 4);
  prefix.writeUInt32LE(header.length, 8);
  return Buffer.concat([prefix, header, ...payloads]);
}