'use strict';
// WeChat/mini-game compatible AssetBundle container ("BEAB" / be.assetbundle/1).
// Layout: magic "BEAB" | u32 version(1) | u32 headerBytes | ASCII JSON header | payload.
// The header carries sorted file entries with offset/size/SHA-256 and a
// deterministic bundle hash over path,size,file-hash. No WebCrypto,
// CompressionStream, Node or dynamic code is required; hosts only need bytes.
const {sha256Hex, toBytes} = require('./sha256.js');

const MAGIC = [0x42, 0x45, 0x41, 0x42]; // BEAB
const VERSION = 1;
const FORMAT = 'be.assetbundle/1';
const MAX_HEADER = 4 * 1024 * 1024;
const MAX_FILES = 4096;

function check(ok, message) { if (!ok) throw Error(message || 'Invalid assetbundle'); }
function safePath(value) {
  return typeof value === 'string' && value.length >= 1 && value.length <= 240 &&
    /^[A-Za-z0-9._/-]+$/.test(value) && !value.startsWith('/') &&
    value.split('/').every(part => part && part !== '.' && part !== '..');
}
function safeName(value) {
  return typeof value === 'string' && /^[A-Za-z0-9_.-]{1,80}$/.test(value);
}
function asciiEncode(text) {
  const out = new Uint8Array(text.length);
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    check(code >= 0 && code < 128, 'Assetbundle header must be ASCII');
    out[i] = code;
  }
  return out;
}
function asciiDecode(bytes) {
  let out = '';
  for (let i = 0; i < bytes.length; i++) {
    check(bytes[i] >= 0 && bytes[i] < 128, 'Assetbundle header must be ASCII');
    out += String.fromCharCode(bytes[i]);
  }
  return out;
}
function canonicalEntries(files) {
  return files.slice().sort((a, b) => a.path < b.path ? -1 : a.path > b.path ? 1 : 0);
}
function computeBundleHash(files) {
  const sorted = canonicalEntries(files);
  let text = '';
  for (const file of sorted) text += file.path + '\0' + file.size + '\0' + file.sha256 + '\n';
  return sha256Hex(asciiEncode(text));
}

function openAssetBundle(input) {
  const bytes = toBytes(input);
  check(bytes.length >= 12, 'Truncated assetbundle');
  for (let i = 0; i < 4; i++) check(bytes[i] === MAGIC[i], 'Invalid assetbundle magic');
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  check(view.getUint32(4, true) === VERSION, 'Unsupported assetbundle version');
  const headerLength = view.getUint32(8, true);
  check(headerLength > 2 && headerLength <= MAX_HEADER && 12 + headerLength <= bytes.length,
    'Invalid assetbundle header length');
  let header;
  try { header = JSON.parse(asciiDecode(bytes.subarray(12, 12 + headerLength))); }
  catch (error) { throw Error('Invalid assetbundle header JSON'); }
  check(header && header.format === FORMAT && safeName(header.name) &&
    /^[0-9a-f]{64}$/.test(header.hash || '') &&
    Array.isArray(header.files) && header.files.length >= 1 && header.files.length <= MAX_FILES,
    'Invalid assetbundle header');
  const payloadAt = 12 + headerLength;
  const payloadLength = bytes.length - payloadAt;
  const entries = new Map(), listed = [];
  let cursor = 0;
  for (const row of header.files) {
    check(row && typeof row === 'object' && !Array.isArray(row) &&
      safePath(row.path) && !entries.has(row.path) &&
      Number.isInteger(row.offset) && row.offset === cursor &&
      Number.isInteger(row.size) && row.size >= 0 &&
      typeof row.sha256 === 'string' && /^[0-9a-f]{64}$/.test(row.sha256),
      'Invalid assetbundle entry');
    cursor += row.size;
    check(cursor <= payloadLength, 'Assetbundle entry exceeds payload');
    entries.set(row.path, {path: row.path, offset: row.offset, size: row.size, sha256: row.sha256});
    listed.push({path: row.path, offset: row.offset, size: row.size, sha256: row.sha256});
  }
  check(cursor === payloadLength, 'Assetbundle payload has unreferenced bytes');
  const computed = computeBundleHash(listed);
  check(computed === header.hash, 'Assetbundle hash mismatch');
  function read(path) {
    const entry = entries.get(path);
    check(entry, 'Unknown assetbundle entry: ' + path);
    const start = payloadAt + entry.offset;
    const data = bytes.slice(start, start + entry.size);
    check(sha256Hex(data) === entry.sha256, 'Assetbundle entry checksum mismatch: ' + path);
    return data;
  }
  return {
    format: FORMAT, name: header.name, hash: header.hash, size: bytes.length,
    files: listed, has: path => entries.has(path),
    read, verify() { for (const entry of listed) read(entry.path); return true; }
  };
}

module.exports = {openAssetBundle, FORMAT, VERSION, MAGIC, MAX_HEADER, MAX_FILES, safePath, safeName};