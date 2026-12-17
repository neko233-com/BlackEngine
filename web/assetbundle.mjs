// BAB1: independent authenticated chunks, encrypted directory, 40-byte footer.
// No persistent keys, plaintext cache or code execution in this module.
const BLOCK = 256 * 1024, TAG = 16, FOOT = 40, MAX_INDEX = 8 * 1024 * 1024;
const MAX_FILES = 65536, MAX_CHUNKS = 524288;
const text = new TextEncoder(), domain = text.encode("BlackEngine.assetbundle.v1");
function check(ok, message = "Invalid assetbundle") {
  if (!ok) throw Error(message);
}
function nameOK(id) {
  return typeof id === "string" && id.length <= 512 && !/[\\:\x00-\x1f]/.test(id) &&
    id.split("/").every(part => part && part !== "." && part !== "..");
}
async function derive(raw, salt) {
  check(raw instanceof Uint8Array && raw.length === 32, "Expected 32 key bytes");
  const master = await crypto.subtle.importKey("raw", raw, "HKDF", false, ["deriveKey"]);
  return crypto.subtle.deriveKey({name:"HKDF",hash:"SHA-256",salt,info:domain}, master,
    {name:"AES-GCM",length:256}, false, ["encrypt","decrypt"]);
}
async function crypt(op, key, index, bytes, aad) {
  const iv = new Uint8Array(12);
  new DataView(iv.buffer).setUint32(8, index);
  return new Uint8Array(await crypto.subtle[op]({name:"AES-GCM",iv,additionalData:aad}, key, bytes));
}
async function collect(stream, limit, signal) {
  const out = new Uint8Array(limit);
  let n = 0;
  for await (const part of stream) {
    signal?.throwIfAborted();
    check(part instanceof Uint8Array && n + part.length <= limit, "Asset size limit exceeded");
    out.set(part, n);
    n += part.length;
  }
  return out.subarray(0,n);
}
async function* blocks(entry) {
  const buf = new Uint8Array(Math.min(BLOCK,entry.size));
  let n = 0, count = 0;
  for await (const part of entry.stream()) {
    check(part instanceof Uint8Array && (count += part.length) <= entry.size, "Asset grew during packing");
    for (let i = 0; i < part.length;) {
      const length = Math.min(buf.length-n,part.length-i);
      buf.set(part.subarray(i,i+length),n);
      i += length;
      n += length;
      if (n === buf.length) { yield buf; n = 0; }
    }
  }
  check(count === entry.size, "Asset shrank during packing");
  if (n) yield buf.subarray(0,n);
}
export async function sealBundle(raw, entries, write) {
  const footer = new Uint8Array(FOOT);
  footer.set(text.encode("BAB1"));
  const key = await derive(raw,crypto.getRandomValues(footer.subarray(4,36)));
  const index = [], seen = new Set();
  let stored = 0, bytes = 0, chunks = 0, compressed = 0, nameBytes = 0;
  for await (const entry of entries) {
    const {id,size} = entry;
    check(nameOK(id) && !seen.has(id) && index.length < MAX_FILES, "Invalid or repeated asset name");
    nameBytes += text.encode(JSON.stringify(id)).length;
    check(nameBytes <= MAX_INDEX && Number.isSafeInteger(size) && size >= 0 &&
      chunks + Math.ceil(size/BLOCK) <= MAX_CHUNKS, "Asset directory limit exceeded");
    seen.add(id);
    const sizes = [];
    for await (const block of blocks(entry)) {
      const zipped = await collect(new Blob([block]).stream().pipeThrough(new CompressionStream("gzip")),BLOCK+4096);
      const use = zipped.length < block.length;
      const sealed = await crypt("encrypt",key,++chunks,use ? zipped : block,domain);
      await write(sealed);
      bytes += block.length;
      stored += sealed.length;
      if (use) compressed++;
      sizes.push(use ? -sealed.length : sealed.length);
    }
    index.push([id,size,sizes]);
  }
  const json = text.encode(JSON.stringify(index));
  check(index.length && json.length <= MAX_INDEX, "Empty or oversized directory");
  new DataView(footer.buffer).setUint32(36,json.length+TAG);
  const directory = await crypt("encrypt",key,0,json,footer);
  await write(directory);
  await write(footer);
  return {files:index.length,bytes,stored:stored+directory.length+FOOT,chunks,compressed};
}

export async function openBundle(raw, source, signal) {
  const total = source.size;
  check(Number.isSafeInteger(total) && total >= FOOT+TAG && total <= MAX_CHUNKS*(BLOCK+TAG)+MAX_INDEX+TAG+FOOT);
  async function exact(offset, length, abort) {
    abort?.throwIfAborted();
    const bytes = await source.read(offset,length,abort);
    abort?.throwIfAborted();
    check(bytes instanceof Uint8Array && bytes.length === length, "Short assetbundle read");
    return bytes;
  }
  const footer = await exact(total-FOOT,FOOT,signal);
  const view = new DataView(footer.buffer,footer.byteOffset,FOOT);
  check(view.getUint32(0) === 0x42414231);
  const length = view.getUint32(36), end = total-FOOT-length;
  check(length > TAG && length <= MAX_INDEX+TAG && end >= 0);
  const key = await derive(raw,footer.subarray(4,36));
  const directory = await crypt("decrypt",key,0,await exact(end,length,signal),footer);
  const index = JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(directory));
  check(Array.isArray(index) && index.length && index.length <= MAX_FILES);
  const entries = new Map(), files = [];
  let pos = 0, seq = 0;
  for (const row of index) {
    check(Array.isArray(row) && row.length === 3);
    const [id,size,sizes] = row;
    check(nameOK(id) && !entries.has(id) && Number.isSafeInteger(size) && size >= 0 &&
      Array.isArray(sizes) && sizes.length === Math.ceil(size/BLOCK) && seq+sizes.length <= MAX_CHUNKS);
    const start = seq+1, offsets = new Float64Array(sizes.length);
    for (let i=0; i<sizes.length; i++) {
      const n = sizes[i], full = Math.min(BLOCK,size-i*BLOCK)+TAG;
      check(Number.isInteger(n) && (n === full || (n < -TAG && -n < full)));
      offsets[i] = pos;
      pos += Math.abs(n);
      seq++;
    }
    entries.set(id,{size,sizes,start,offsets});
    files.push({id,size});
  }
  check(pos === end);
  // Half-open byte range. No read-ahead, consumers supply backpressure.
  async function* stream(id, {from=0,to,signal:abort=signal}={}) {
    const entry = entries.get(id);
    check(entry,"Unknown asset");
    const {size,sizes,offsets,start} = entry;
    if (to === undefined) to = size;
    check(Number.isSafeInteger(from) && Number.isSafeInteger(to) && from >= 0 && from <= to && to <= size,"Invalid asset range");
    if (from === to) return;
    for (let i=Math.floor(from/BLOCK); i*BLOCK<to; i++) {
      const n = sizes[i], expected = Math.min(BLOCK,size-i*BLOCK);
      const ciphertext = await exact(offsets[i],Math.abs(n),abort);
      const data = await crypt("decrypt",key,start+i,ciphertext,domain);
      const plain = n < 0 ? await collect(new Blob([data]).stream().pipeThrough(new DecompressionStream("gzip")),expected,abort) : data;
      check(plain.length === expected);
      abort?.throwIfAborted();
      yield plain.subarray(Math.max(0,from-i*BLOCK),Math.min(expected,to-i*BLOCK));
    }
  }
  // Preserve the signed Wang snapshot verbatim. Only the trusted Wang host
  // can open it, pin the publisher/audience and enforce the rollback floor.
  async function openWang(id, {recipient,epoch,openEncrypted,signal:abort=signal}) {
    const magic = text.encode("WANG.publisher.encrypted\0");
    const at = magic.length+1, header = at+16+4+32+4;
    const min = text.encode("WANG.publisher.snapshot\0").length+4+8+4+64+TAG;
    const max = min+2*63+7+8*1024*1024;
    check(typeof openEncrypted === "function" && recipient instanceof Uint8Array &&
      recipient.length === 16 && recipient.some(b=>b!==0) && Number.isInteger(epoch) &&
      epoch > 0 && epoch <= 0xffffffff, "Missing trusted Wang policy");
    const size = entries.get(id)?.size;
    check(size >= header+min && size <= header+max, "Invalid Wang envelope size");
    const wire = new Uint8Array(size);
    let n = 0;
    for await (const part of stream(id,{signal:abort})) {
      wire.set(part,n);
      n += part.length;
      if (n === part.length) {
        const view = new DataView(wire.buffer);
        check(magic.every((b,i)=>wire[i]===b) && wire[at-1]===1 &&
          recipient.every((b,i)=>wire[at+i]===b) && view.getUint32(at+16,true)===epoch &&
          view.getUint32(header-4,true)===size-header, "Unexpected Wang envelope");
      }
    }
    check(n === size);
    abort?.throwIfAborted();
    return openEncrypted(wire);
  }
  return {files,stream,openWang};
}

// Size comes from the trusted manifest. Never buffer a server's 200 response
// to a Range request. Reject whole-object content encoding and redirects.
export function httpBundle(url, size) {
  const u = new URL(url);
  check(u.protocol === "https:" && !u.username && !u.password && !u.hash,"Expected HTTPS asset URL");
  return {size,async read(offset,length,signal) {
    const end = offset+length-1;
    const r = await fetch(u,{signal,redirect:"error",credentials:"omit",headers:{Range:"bytes="+offset+"-"+end}});
    if (r.status !== 206 || r.headers.get("content-range") !== "bytes "+offset+"-"+end+"/"+size ||
        !["identity",null].includes(r.headers.get("content-encoding"))) {
      await r.body?.cancel();
      throw Error("Expected exact assetbundle byte range");
    }
    return collect(r.body,length,signal);
  }};
}
