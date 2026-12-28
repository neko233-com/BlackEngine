import {Logger} from "./logger.mjs";
// Browser-owned BEPRES1 transport and durable acceptance for one application
// and channel. The frame owner pulls complete staged generations from here.
import {download, importKey, sha256, updateConfig} from "./updates.mjs";

const limits = [1048576, 1048576, 4096];
const decoder = new TextDecoder("utf-8", {fatal:true, ignoreBOM:true});
const encoder = new TextEncoder();
const channelName = /^[a-z][a-z0-9_-]{0,31}$/;
const pattern = /^(BEPRES1:([a-z][a-z0-9_-]{0,31}):([1-9][0-9]{0,9}):([1-9][0-9]{0,6}):([0-9a-f]{64}):([1-9][0-9]{0,6}):([0-9a-f]{64}):([1-9][0-9]{0,3}):([0-9a-f]{64})):([A-Za-z0-9+/]{86}==)$/;

export function presentationConfig(dataset, value) {
  updateConfig(dataset, null); // Require the existing trusted packaged ID.
  if (!dataset.game || !value || Object.keys(value).length !== 3 ||
      typeof value.url !== "string" || value.url.length > 1024 ||
      typeof value.spki !== "string" || value.spki.length > 344 ||
      typeof value.channel !== "string" || !channelName.test(value.channel)) {
    throw Error("invalid packaged presentation channel");
  }
  const url = new URL(value.url);
  if (url.protocol !== "https:" || !url.hostname || url.username || url.password || url.search || url.hash ||
      value.url !== url.href || !url.pathname.endsWith("/")) {
    throw Error("invalid presentation HTTPS root");
  }
  return {url:url.href, spki:value.spki, channel:value.channel, applicationId:dataset.applicationId};
}

async function authenticate(key, head, config) {
  const m = typeof head === "string" && head.length <= 512 && pattern.exec(head);
  if (!m || m[0] !== head || m[2] !== config.channel || +m[3] > 2147483647) {
    throw Error("invalid BEPRES1 project or channel head");
  }
  const descriptors = limits.map((limit, i) => {
    const length = +m[4+2*i];
    if (length > limit) throw Error("BEPRES1 file exceeds its bound");
    return {length, digest:m[5+2*i]};
  });
  const binary = atob(m[10]);
  const signature = Uint8Array.from(binary, c=>c.charCodeAt(0));
  if (signature.length !== 64 || btoa(binary) !== m[10] || !await crypto.subtle.verify(
    {name:"ECDSA", hash:"SHA-256"}, key, signature, encoder.encode(`BEP1:${config.applicationId}:${m[1]}`),
  )) throw Error("invalid BEPRES1 signature");
  return {head, version:+m[3], descriptors};
}

async function decode(candidate, files) {
  if (!Array.isArray(files) || files.length !== limits.length) throw Error("missing BEPRES1 payload");
  const texts = await Promise.all(candidate.descriptors.map(async ({length,digest}, i) => {
    const bytes = files[i];
    if (!(bytes instanceof Uint8Array) || bytes.length !== length || await sha256(bytes) !== digest) {
      throw Error("invalid BEPRES1 payload length or digest");
    }
    return decoder.decode(bytes);
  }));
  return {version:candidate.version, timeline:texts[0], director:texts[1], post:texts[2]};
}

function openStore(config) {
  return new Promise((resolve,reject) => {
    const req = indexedDB.open(`blackengine-presentation-BEPRES1:${config.applicationId}:${config.channel}`,1);
    req.onupgradeneeded = () => req.result.createObjectStore("channel");
    req.onerror = () => reject(req.error);
    req.onsuccess = () => resolve(req.result);
  });
}

function read(store, name) {
  return new Promise((resolve,reject) => {
    const req = store.transaction("channel").objectStore("channel").get(name);
    req.onerror = () => reject(req.error);
    req.onsuccess = () => resolve(req.result);
  });
}

function commit(store, expectedHead, candidate, files) {
  return new Promise((resolve,reject) => {
    const tx = store.transaction("channel","readwrite");
    const channel = tx.objectStore("channel");
    const floor = channel.get("floor");
    let changed = false;
    floor.onsuccess = () => {
      // Compare the authenticated floor, not this tab's current render.
      // Serial IDB writes keep a late tab from accepting an old generation.
      if (floor.result !== expectedHead) { changed=true; tx.abort(); return; }
      channel.put(candidate.head,"floor");
      channel.put({head:candidate.head, files},"accepted");
    };
    tx.onabort = () => reject(changed ? Error("BEPRES1 floor changed in another tab") : tx.error);
    tx.oncomplete = resolve;
  });
}

export async function openPresentationFeed(config, prepare) {
  const key = await importKey(config.spki);
  const store = await openStore(config);
  const controller = new AbortController();
  let active = 0, inflight, closed = false;
  let closePromise;

  async function currentFloor() {
    const head = await read(store,"floor");
    return head === undefined ? null : authenticate(key,head,config);
  }

  async function activate(candidate, files, persist) {
    const payload = await decode(candidate,files);
    const staged = await prepare(payload);
    try {
      controller.signal.throwIfAborted();
      if (persist) await persist();
    } catch (error) {
      staged.cancel();
      throw error;
    }
    if (closed) { staged.cancel(); return; }
    staged.activate();
    active = candidate.version;
  }

  async function restore(floor) {
    if (!floor || floor.version <= active) return;
    const saved = await read(store,"accepted");
    if (saved?.head !== floor.head) throw Error("missing BEPRES1 accepted snapshot");
    await activate(floor,saved.files);
  }

  async function refresh() {
    const signal = controller.signal;
    const floor = await currentFloor();
    // An intact signed head still fences downgrades if its content is lost.
    try { await restore(floor); }
    catch (error) { Logger.warn("BEPRES1 restore failed:",error.message); }
    const head = decoder.decode(await download(`${config.url}presentation.txt`,512,false,signal));
    const next = await authenticate(key,head,config);
    if (floor && (next.version < floor.version || (next.version === floor.version && next.head !== floor.head))) {
      throw Error("stale BEPRES1 version");
    }
    if (next.version <= active) return active;
    const files = await Promise.all(next.descriptors.map(({length,digest})=>
      download(`${config.url}${digest}.bepres`,length,false,signal)));
    await activate(next,files,()=>commit(store,floor?.head,next,files));
    return active;
  }

  function run(job) {
    if (closed) return Promise.resolve(active);
    if (!inflight) inflight = job().finally(()=>{ inflight=undefined; });
    return inflight;
  }

  return {
    restore: () => run(async()=>{ await restore(await currentFloor()); return active; }),
    refresh: () => run(refresh),
    close() {
      if (closed) return closePromise;
      closed = true;
      controller.abort();
      closePromise = inflight ? inflight.then(()=>store.close(),()=>store.close()) : Promise.resolve(store.close());
      return closePromise;
    },
  };
}
