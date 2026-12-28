import {Logger} from "./logger.mjs";
// BE4 is an explicit alternative to independent polling on the player event loop.
import {authenticate, download, importKey, sha256} from "./updates.mjs";

const CHUNK = 262144;
const BUDGET = 64 * 1024 * 1024;
const DECIMAL = /^(0|[1-9][0-9]*)$/;
const MAX_CATALOG = 262144;
const KINDS = ["BE1","BE2","BE3","BE5"];
const ID = /^[a-z][a-z0-9_-]{0,31}$/;

function dependency(fields, limits, i) {
  const [kind, size, list] = fields;
  const length = +size;
  if (fields.length !== 3 || i < 0 || kind !== KINDS[i] || !DECIMAL.test(size) ||
      length > limits[i] || (i === 0 && length !== 3) ||
      (i === 1 && (length < 216 || (length - 84) % 132)) ||
      (i === 2 && (length < 16 || length % 4)) ||
      (i === 3 && (length < 24 || length % 4))) throw Error("invalid BE4 dependency");
  const hashes = list.split(",");
  if (hashes.length !== Math.ceil(length / CHUNK) || hashes.some(h => !/^[a-f0-9]{64}$/.test(h)))
    throw Error("invalid BE4 chunk list");
  return {length, hashes};
}

// Each node owns at most four slots. A diamond reuses the same asset object;
// equal bytes under distinct IDs do not make an ambiguous package valid.
function resolveGraph(lines, limits, defaultID, assetGroup) {
  const nodes = new Map();
  const packages = new Set();
  const sizes = new Map();
  for (const row of lines) {
    const [type, id, ...fields] = row.split(":");
    if (!id || !ID.test(id) || nodes.has(id)) throw Error("invalid BPK2 node");
    const slots = new Map();
    if (type === "A") {
      const kind = fields[0];
      const asset = dependency(fields, limits, KINDS.indexOf(kind));
      checkChunkSizes(asset, sizes);
      slots.set(kind, asset);
    } else if (type === "P" && fields.length === 1) {
      const refs = fields[0].split(",");
      if (refs.length > 32 || new Set(refs).size !== refs.length) throw Error("invalid BPK2 references");
      for (const ref of refs) {
        const earlier = nodes.get(ref);
        if (!earlier) throw Error("unknown BPK2 reference");
        for (const [kind, asset] of earlier) {
          if (slots.has(kind) && slots.get(kind) !== asset) throw Error("conflicting BPK2 assets");
          slots.set(kind, asset);
        }
      }
      packages.add(id);
    } else throw Error("invalid BPK2 row");
    nodes.set(id, slots);
  }
  function complete(id) {
    const slots = nodes.get(id);
    if (!packages.has(id) || !slots.has("BE1") || !slots.has("BE2") || !slots.has("BE3"))
      throw Error("missing or incomplete BPK2 package");
    return KINDS.filter(kind => slots.has(kind)).map(kind => slots.get(kind));
  }
  const fallback = complete(defaultID);
  return assetGroup ? complete(assetGroup) : fallback;
}

// BPK4 order matches BEParticlesCandidate. Check the literal before narrowing
// to int32 so exponents, negative zero and overflowing values cannot alias.
const ranges=[[0,1],[0,1],[1,2147483646],[1,4096],[1,3600],[1,3600],
              [-1000000,1000000],[-1000000,1000000],[-1000000,1000000],[0,16777215]];
function particleSettings(fields,{sprites,hasParticles}) {
  const result=fields.map((field,i)=>{
    const [min,max]=ranges[i];
    if (field.length>10 || !/^(0|-?[1-9][0-9]*)$/.test(field) || +field<min || +field>max)
      throw Error("invalid BPK4 particle field");
    return Number(field);
  });
  if (sprites && !result[1]) throw Error("BPK4 sprite particles require Canvas");
  if (!hasParticles && result[0]) throw Error("BPK4 requires particle support");
  return result;
}

// Matches src/render/PerformanceProfile.wang OverrideIssue bounds.
const QUALITY_OVERRIDE_RANGES = {
  render_scale_percent:[50,200], shadow_map_size:[256,16384], shadow_cascades:[1,4],
  virtual_shadow_map:[0,1], vsm_virtual_pages:[0,65536], vsm_physical_pages:[0,16384],
  gi_probes:[0,16384], gi_bounces:[0,4], lod_error_percent:[25,400],
  visibility_percent:[25,400], texture_mip_bias:[0,4],
  particle_budget:[0,1048576], post_quality:[0,3], target_fps:[30,120],
};
function qualityOverrides(field) {
  if (field.length>512) throw Error("invalid BPQ1 overrides");
  const pairs = field.split(",");
  if (pairs.length>8) throw Error("too many BPQ1 overrides");
  const seen = new Set(), out = [];
  for (const pair of pairs) {
    const [key, value] = pair.split("=");
    if (!key || value === undefined || seen.has(key) || !QUALITY_OVERRIDE_RANGES[key]) throw Error("invalid BPQ1 override");
    if (!/^(0|[1-9][0-9]*)$/.test(value) || value.length>10) throw Error("invalid BPQ1 override value");
    const n = Number(value), range = QUALITY_OVERRIDE_RANGES[key];
    if (n<range[0] || n>range[1] || (key==="target_fps" && ![30,60,120].includes(n)))
      throw Error("invalid BPQ1 override range");
    seen.add(key); out.push([key,n]);
  }
  return out;
}

export function parseCatalog(bytes, limits, assetGroup = "", applicationId, capabilities={}) {
  if (!(bytes instanceof Uint8Array) || bytes.length > MAX_CATALOG) throw Error("invalid BE4 catalog size");
  if (bytes.some(b => b > 127)) throw Error("non-ASCII BE4 catalog");
  const lines = new TextDecoder().decode(bytes).split("\n");
  const header = lines.shift().split(":");
  const [format, rollout, defaultID] = header;
  if (!DECIMAL.test(rollout) || +rollout > 10000 || !lines.at(-1)) throw Error("invalid BE4 header");
  if (format === "BPK1") {
    if (assetGroup) throw Error("named package requires BPK2");
    if (bytes.length > 8192 || header.length !== 2 || (lines.length !== 3 && lines.length !== 4))
      throw Error("invalid BE4 header");
    return {rollout:+rollout, speed:0, particles:null, dependencies:lines.map((line, i) => dependency(line.split(":"), limits, i))};
  }
  let speed=0, particles=null, quality=null;
  if (format==="BPK3" || format==="BPK4") {
    if (!applicationId || header.length!==(format==="BPK4"?14:4) || !/^[1-4]$/.test(header[3]))
      throw Error("invalid "+format+" header");
    speed=Number(header[3]);
    if (format==="BPK4") particles=particleSettings(header.slice(4),capabilities);
  } else if (format==="BPQ1") {
    // Signed live quality override channel. Same BPK2 dependency graph, but the
    // catalog header carries a tier 0..3 and optional bounded integer overrides.
    if (header.length<4 || header.length>5 || !/^[0-3]$/.test(header[3])) throw Error("invalid BPQ1 header");
    const overrides = header.length===5 ? qualityOverrides(header[4]) : [];
    quality = {tier:Number(header[3]), overrides};
  } else if (format!=="BPK2" || header.length!==3) throw Error("invalid BE4 header");
  if (!ID.test(defaultID) || lines.length > 512)
    throw Error("invalid BE4 header");
  return {rollout:+rollout, speed, particles, quality, dependencies:resolveGraph(lines, limits, defaultID, assetGroup)};
}

function openStore(name) {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(name, 1);
    req.onupgradeneeded = () => {
      req.result.createObjectStore("state");
      req.result.createObjectStore("chunks");
    };
    req.onerror = () => reject(req.error);
    req.onsuccess = () => resolve(req.result);
  });
}

// Resolve on commit, not request success: quota failures may abort the transaction.
function transaction(db, names, mode, run) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction(names, mode);
    let req;
    try { req = run(tx); }
    catch (error) {
      // A synchronous structured-clone failure must also undo queued deletes.
      tx.abort();
      reject(error);
      return;
    }
    tx.oncomplete = () => resolve(req?.result);
    tx.onabort = () => reject(tx.error ?? Error("BE4 transaction failed"));
  });
}
const read = (db, store, key) => transaction(db, store, "readonly", tx => tx.objectStore(store).get(key));
const write = (db, store, key, value) =>
  transaction(db, store, "readwrite", tx => tx.objectStore(store).put(value, key));

async function getBucket(db) {
  const saved = await read(db, "state", "bucket");
  if (Number.isInteger(saved) && saved >= 0 && saved < 10000) return saved;
  const random = new Uint16Array(1);
  do { crypto.getRandomValues(random); } while (random[0] >= 60000);
  const bucket = random[0] % 10000;
  await write(db, "state", "bucket", bucket);
  return bucket;
}

function checkChunkSizes({hashes,length}, sizes) {
  hashes.forEach((hash, i) => {
    const n = Math.min(CHUNK, length - i * CHUNK);
    if (sizes.has(hash) && sizes.get(hash) !== n) throw Error("conflicting BE4 chunk lengths");
    sizes.set(hash, n);
  });
}

function pins(dependencies, previous = new Map()) {
  const result = new Map(previous);
  for (const dep of dependencies) checkChunkSizes(dep, result);
  // Active + one staged generation fit even with zero overlap.
  if ([...result.values()].reduce((n, size) => n + size, 0) > BUDGET) throw Error("BE4 budget exceeded");
  return result;
}

function collect(db, keep, generation) {
  return transaction(db, ["chunks","state"], "readwrite", tx => {
    const cursor = tx.objectStore("chunks").openCursor();
    cursor.onsuccess = () => {
      const item = cursor.result;
      if (!item) return;
      if (keep.get(item.key) !== item.value?.byteLength || !(item.value instanceof Uint8Array) ||
          item.value.byteLength !== item.value.buffer.byteLength) item.delete();
      item.continue();
    };
    if (generation) {
      tx.objectStore("state").put(generation, "active");
      tx.objectStore("state").put(generation.index, "index");
    }
  });
}

async function verifyOffline(dependency, offline) {
  const {length, hashes} = dependency;
  if (!(offline instanceof Uint8Array) || offline.length !== length)
    throw Error("damaged BE4 offline payload");
  for (let i = 0; i < hashes.length; ++i) {
    const offset = i * CHUNK;
    const size = Math.min(CHUNK, length - offset);
    if (await sha256(offline.subarray(offset, offset + size)) !== hashes[i])
      throw Error("damaged BE4 offline chunk");
  }
}

// One job per unique hash, even when equal blocks occupy several positions.
// Prefetch keeps only verified chunks in IDB, without building full assets.
async function transfer(db, url, dependencies, incoming, mode, signal, progress) {
  const jobs = new Map();
  let totalBytes = 0;
  for (const [hash, size] of incoming) {
    jobs.set(hash, {hash, size, targets:[]});
    totalBytes += size;
  }
  const assets = mode === "prefetch" ? [] : dependencies.map(({length, hashes}) => {
    const target = new Uint8Array(length);
    hashes.forEach((hash, i) => jobs.get(hash).targets.push({target, offset:i*CHUNK}));
    return target;
  });
  const stats = {totalBytes, totalChunks:jobs.size, bytes:0, chunks:0, cachedBytes:0, downloadedBytes:0};
  progress("downloading", stats);
  const cancel = new AbortController();
  const abort = () => cancel.abort(signal.reason);
  signal.addEventListener("abort", abort, {once:true});
  const queue = jobs.values();
  async function lane() {
    for (;;) {
      signal.throwIfAborted();
      cancel.signal.throwIfAborted();
      const job = queue.next();
      if (job.done) return;
      const {hash, size, targets} = job.value;
      let bytes = await read(db, "chunks", hash);
      const cached = bytes instanceof Uint8Array && bytes.length === size && await sha256(bytes) === hash;
      cancel.signal.throwIfAborted();
      if (!cached) {
        if (mode === "activate") throw Error("missing or damaged prefetched BE4 chunk");
        bytes = await download(url + hash + ".bechunk", size, false, cancel.signal);
        if (bytes.length !== size || await sha256(bytes) !== hash) throw Error("invalid BE4 chunk");
        cancel.signal.throwIfAborted();
        await write(db, "chunks", hash, bytes);
      }
      cancel.signal.throwIfAborted();
      for (const {target, offset} of targets) target.set(bytes, offset);
      stats[cached ? "cachedBytes" : "downloadedBytes"] += size;
      stats.bytes += size;
      stats.chunks++;
      progress("downloading", stats);
    }
  }
  // Keep normal periodic polls serial and low-impact. Explicit requests can
  // overlap two chunk reads. Do not release the Web Lock until both settle.
  const tasks = Array.from({length:mode === "auto" ? 1 : 2}, () => lane().catch(error => {
    cancel.abort(error);
    throw error;
  }));
  try {
    await Promise.allSettled(tasks);
    cancel.signal.throwIfAborted();
    return assets;
  } finally {
    signal.removeEventListener("abort", abort);
  }
}

export async function createBundleUpdater({url,spki,assetGroup="",applicationId,sprites,hasParticles}, scene, texture, audio, prepare, noCache) {
  if (typeof assetGroup !== "string" || (assetGroup && !ID.test(assetGroup))) throw Error("invalid BPK2 selector");
  const key = await importKey(spki);
  // Project upgrades keep the signed floor and verified chunks even after
  // relocation. Keep the original bare-scene cache namespace even after
  // moving the updater to the page. This URL is only an ID, never fetched.
  const identity = applicationId ? ["app",applicationId,url,spki] : [new URL("./scene-worker.mjs", import.meta.url).pathname,url,spki];
  if (assetGroup) identity.push(assetGroup); // Preserve the existing default profile's cache and anti-rollback floor.
  const scope = await sha256(new TextEncoder().encode(JSON.stringify(identity)));
  const name = (applicationId ? "blackengine-bundle-BEP1-" : "blackengine-bundle-") + scope;
  const db = await openStore(name);
  const limits = [3, scene.limit, texture.limit, audio.limit];
  let active = 0, activeIndex, activeClosure, floor = {version:0}, live = new Map(), firstRead = true;

  async function root(index) {
    const next = await authenticate(key, index, "BE4", applicationId);
    if (next.version < floor.version || (next.version === floor.version && next.hash !== floor.hash))
      throw Error("stale BE4 version");
    return next;
  }
  async function catalog(bytes, hash) {
    if (!(bytes instanceof Uint8Array) || bytes.length > MAX_CATALOG || await sha256(bytes) !== hash)
      throw Error("invalid BE4 catalog digest");
    return parseCatalog(bytes, limits, assetGroup, applicationId,{sprites,hasParticles});
  }
  function decode([rgb, mesh, pixels, bank]) {
    // Validate the pair before staging either GPU resource, also on offline restore.
    const detail = texture.decode(pixels);
    return {
      color: rgb[0] * 65536 + rgb[1] * 256 + rgb[2],
      scene: scene.decode(mesh, detail.layers), texture: detail,
      audio: bank ? audio.decode(bank) : null, // four-line roots restore the embedded bank
    };
  }
  async function stage(version,assets,{dependencies,speed,particles,quality},cold=false) {
    // A settings-only release reuses the verified resident closure. Its bytes
    // have already been checked below, including every previously cached chunk.
    const closure=applicationId && JSON.stringify(dependencies);
    const values=closure && closure===activeClosure ? {reuse:true} : decode(assets);
    const finish=await prepare(version,{...values,speed,particles,quality},undefined,cold);
    return async accepted=>{
      await finish(accepted);
      if (accepted) activeClosure=closure;
    };
  }
  async function restore(pinsOnly = false) {
    // Only the first cache read is a cold boot. Another tab's later commit
    // is a live activation even if this tab started without a signed bundle.
    const cold = firstRead;
    if (!pinsOnly) firstRead = false;
    // Keep the separately committed signed floor even when the offline record
    // was lost or damaged. Avoid cloning the payload on every normal poll.
    const index = await read(db, "state", "index");
    if (activeIndex && index === activeIndex) return;
    if (index) {
      try { floor = await root(index); }
      catch (err) { Logger.warn("Damaged BE4 index:", err.message); }
    }
    const saved = await read(db, "state", "active");
    if (!saved) return;
    const signed = await root(saved.index);
    if (signed.version === active) return;
    floor = signed; // A damaged payload must not permit a downgrade.
    const parsed = await catalog(saved.catalog, signed.hash);
    const {dependencies} = parsed;
    live = pins(dependencies);
    if (pinsOnly) return;
    if (!Array.isArray(saved.assets) || saved.assets.length !== dependencies.length) throw Error("damaged BE4 record");
    for (let i = 0; i < dependencies.length; ++i) {
      await verifyOffline(dependencies[i], saved.assets[i]);
    }
    const finish = await stage(signed.version,saved.assets,parsed,cold);
    await finish(true);
    activeIndex = saved.index;
    active = signed.version;
  }

  async function restoreLocal() {
    const boot=firstRead;
    try { await restore(); }
    catch (err) { Logger.warn("BE4 restore failed:", err.message); }
    finally { if (boot && !active) noCache?.(); }
  }
  // The small signed descriptor belongs to this session only. A prepared
  // download is never an active pointer or a new anti-rollback floor.
  let prefetched;
  async function refresh(mode, signal, progress) {
    if (mode === "prefetch" || mode === "activate") await restore(true);
    else await restoreLocal();
    signal.throwIfAborted();
    if (mode === "restore") return active ? "restored" : "embedded";
    progress("checking");
    const offline = mode === "activate";
    if (offline && !prefetched) throw Error("no prefetched BE4 generation");
    const index = offline ? prefetched.index :
      String.fromCharCode(...await download(url + "bundle.txt", 192, false, signal));
    const next = await root(index);
    signal.throwIfAborted();
    progress("checking", {version:next.version});
    if (next.version === active) return "current";
    const raw = offline ? prefetched.raw :
      await download(url + next.hash + ".becat", MAX_CATALOG, false, signal);
    const parsed = await catalog(raw, next.hash);
    const {rollout, dependencies} = parsed;
    if (next.version !== floor.version && await getBucket(db) >= rollout) {
      Logger.info("BE4 rollout deferred:", next.version);
      return "deferred";
    }
    signal.throwIfAborted();
    const incoming = pins(dependencies);
    if (index !== prefetched?.index) prefetched = undefined;
    await collect(db, pins(dependencies, live));
    signal.throwIfAborted();
    const assets = await transfer(db, url, dependencies, incoming, mode, signal, progress);
    signal.throwIfAborted();
    if (mode === "prefetch") {
      prefetched = {index, raw};
      return "prefetched";
    }
    progress("preparing");
    signal.throwIfAborted();
    const finish = await stage(next.version,assets,parsed);
    try {
      signal.throwIfAborted();
      // Once the transaction starts it must resolve together with the
      // renderer's ACK. A late cancellation cannot undo a committed floor.
      progress("committing");
      await collect(db, incoming, {index, catalog:raw, assets});
    } catch (err) {
      await finish(false);
      throw err;
    }
    // Disk commit sets the anti-rollback floor even when this tab loses
    // its device before ACK. Keep session indices/closure on the old version
    // until the renderer confirms activation, including on a later restore.
    live = incoming;
    floor = next;
    prefetched = undefined;
    await finish(true);
    activeIndex = index;
    active = next.version;
    return "active";
  }

  // One writer per origin/app/feed/key/selector. A competing tab may read its own
  // authenticated offline copy, but must not evict another writer's partial chunks.
  let busy = false;
  return async ({mode="auto", signal=new AbortController().signal, onProgress} = {}) => {
    if (!["auto","restore","update","prefetch","activate"].includes(mode)) throw Error("invalid BE4 request");
    let status = {mode, active, version:0, bytes:0, chunks:0, totalBytes:0, totalChunks:0,
                  downloadedBytes:0, cachedBytes:0};
    function progress(phase, detail) {
      status = Object.freeze({...status, ...detail, phase, active, prefetched:prefetched?.index !== undefined});
      try { onProgress?.(status); } catch { /* Observers cannot affect activation. */ }
      return status;
    }
    if (busy) return progress("busy");
    busy = true;
    try {
      progress("waiting");
      const phase = await navigator.locks.request(name, {ifAvailable:true}, async lock => {
        if (lock) return refresh(mode, signal, progress);
        if (mode === "auto" || mode === "update") await restoreLocal();
        return "busy";
      });
      return progress(phase);
    } catch (err) {
      if (firstRead) noCache?.();
      if (signal.aborted && status.phase !== "committing") return progress("cancelled");
      Logger.warn("Keeping BE4 generation " + active + ":", err.message);
      return progress("error", {error:err.message});
    } finally { busy = false; }
  };
}
