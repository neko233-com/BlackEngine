// Only signed data crosses this boundary. Never load code from the feed.
// The application identity comes from the packaged HTML, never the update
// endpoint. Neither release version, build nor installation path is a scope.
export function updateConfig(dataset, feed) {
  const {game, applicationId, appVersion, appBuild, updateProtocol} = dataset;
  if (game !== undefined || applicationId !== undefined || appVersion !== undefined || appBuild !== undefined || updateProtocol !== undefined) {
    const v=appVersion?.match(/^([1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,4})$/);
    if (!game || updateProtocol!=="BEP1" || typeof applicationId!=="string" || applicationId.length>96 ||
        !/^[a-z][a-z0-9]{0,31}(?:\.[a-z][a-z0-9]{0,31}){2,}$/.test(applicationId) ||
        /^(?:aux|con|prn|nul|com[1-9]|lpt[1-9]|android)\./.test(applicationId) ||
        /^com\.neko233\.blackengine\.(?:game|player)$/.test(applicationId) ||
        !v || v[1]>255 || v[2]>255 || v[3]>65535 || !/^[1-9]\d{0,3}$/.test(appBuild)) {
      throw Error("invalid packaged project identity");
    }
  }
  return feed ? {...feed,applicationId} : null;
}

export async function download(url, limit, optional = false, signal) {
  const timeout = AbortSignal.timeout(8000);
  if (!signal) return downloadBytes(url,limit,optional,timeout);
  if (AbortSignal.any) return downloadBytes(url,limit,optional,AbortSignal.any([signal,timeout]));
  // Older WebGPU hosts implement AbortSignal.timeout but not AbortSignal.any.
  const controller = new AbortController();
  const cancel = () => controller.abort();
  if (signal.aborted) cancel();
  signal.addEventListener("abort",cancel,{once:true});
  timeout.addEventListener("abort",cancel,{once:true});
  try { return await downloadBytes(url,limit,optional,controller.signal); }
  finally {
    signal.removeEventListener("abort",cancel);
    timeout.removeEventListener("abort",cancel);
  }
}

async function downloadBytes(url, limit, optional, signal) {
  const r = await fetch(url, {
    cache: "no-store", credentials: "omit", redirect: "error", signal,
  });
  if (optional && (r.status === 404 || r.status === 204)) return null;
  if (!r.ok || !r.body) throw Error("HTTP " + r.status);
  const reader = r.body.getReader();
  // Avoid reserving the 16 MiB ceiling for every small texture. The actual
  // streamed (possibly decompressed) length remains authoritative.
  let bytes = new Uint8Array(Math.min(limit, 65536));
  let n = 0;
  for (;;) {
    const {done, value} = await reader.read();
    if (done) return n === bytes.length ? bytes : bytes.slice(0, n);
    if (value.length > limit - n) {
      await reader.cancel();
      throw Error("oversized response");
    }
    if (n + value.length > bytes.length) {
      const larger = new Uint8Array(Math.min(limit, Math.max(n + value.length, 2 * bytes.length)));
      larger.set(bytes);
      bytes = larger;
    }
    bytes.set(value, n);
    n += value.length;
  }
}

const from64 = text => Uint8Array.from(atob(text), c => c.charCodeAt(0));

export function importKey(spki) {
  return crypto.subtle.importKey("spki", from64(spki),
    {name: "ECDSA", namedCurve: "P-256"}, false, ["verify"]);
}

export async function authenticate(key, text, kind, applicationId) {
  const invalid = "invalid " + kind + " manifest";
  if (typeof text !== "string" || text.length > 168) throw Error(invalid);
  const match = /^(BE[12345]):([1-9][0-9]{0,9}):([0-9a-f]{64}):([A-Za-z0-9+/]{86}==)$/.exec(text);
  if (!match || match[1] !== kind || +match[2] > 2147483647) throw Error(invalid);
  const [, , version, hash, encoded] = match;
  // One verification only. The wire label never carries the domain and the
  // packaged game never retries a failed signature as an engine sample.
  const prefix = applicationId === undefined ? "" : "BEP1:" + applicationId + ":";
  const signed = new TextEncoder().encode(prefix + kind + ":" + version + ":" + hash);
  if (btoa(atob(encoded)) !== encoded || !await crypto.subtle.verify(
    {name: "ECDSA", hash: "SHA-256"}, key, from64(encoded), signed,
  )) throw Error("invalid " + kind + " signature");
  return {version: +version, hash};
}

export async function sha256(bytes) {
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  return Array.from(digest, b => b.toString(16).padStart(2, "0")).join("");
}

async function verify(bytes, hash, stream) {
  if (!(bytes instanceof Uint8Array) || bytes.length > stream.limit) throw Error("invalid " + stream.name);
  if (stream.kind === "BE1" && bytes.length !== 3) throw Error("invalid RGB");
  if (await sha256(bytes) !== hash) throw Error("invalid " + stream.name + " digest");
}

function openCache(applicationId) {
  return new Promise((resolve, reject) => {
    const name = applicationId ? "blackengine-player-BEP1:"+applicationId : "blackengine-player-v1";
    const req = indexedDB.open(name, 1);
    req.onupgradeneeded = () => req.result.createObjectStore("assets");
    req.onerror = () => reject(req.error);
    req.onsuccess = () => resolve(req.result);
  });
}

// Transactions serialize across tabs. Never overwrite a newer concurrent commit.
function access(db, id, candidate, expected) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction("assets", candidate ? "readwrite" : "readonly");
    const store = tx.objectStore("assets");
    const req = store.get(id);
    req.onsuccess = () => {
      if (!candidate) return;
      if (req.result?.manifest !== expected) tx.abort();
      else store.put(candidate, id);
    };
    tx.oncomplete = () => resolve(req.result);
    tx.onabort = () => reject(tx.error ?? Error("concurrent update; retry later"));
  });
}

export async function createUpdater(config, stream, prepare) {
  const {url, spki} = config;
  const {kind} = stream;
  const id = url + "#" + spki + (kind === "BE1" ? "" : "#" + kind);
  const key = await importKey(spki);
  const db = await openCache(config.applicationId);
  let active = 0, firstRead = true;
  let latest = {version: 0};
  async function refresh() {
    const cold = firstRead;
    firstRead = false;
    const saved = await access(db, id);
    let cachedHash;
    if (saved) {
      try {
        const {version, hash} = await authenticate(key, saved.manifest, kind, config.applicationId);
        // Keep the signed floor even if only the cached payload was damaged.
        if (version > latest.version) latest = {version, hash};
        if (version === latest.version && hash === latest.hash) {
          await verify(saved.bytes, hash, stream);
          cachedHash = hash;
          if (version > active) {
            const finish = await prepare(version, stream.decode(saved.bytes), hash, cold);
            finish(true);
            active = version;
          }
        }
      } catch (err) {
        console.warn("Ignoring damaged cached asset:", err.message);
      }
    }
    const raw = await download(url + stream.file, 168, true);
    if (!raw) return;
    const manifest = String.fromCharCode(...raw);
    const {version, hash} = await authenticate(key, manifest, kind, config.applicationId);
    if (version < active || version < latest.version ||
        (version === latest.version && hash !== latest.hash)) throw Error("stale " + kind + " version");
    if (version === active) return;
    const bytes = hash === cachedHash ? saved.bytes : await download(url + hash + stream.suffix, stream.limit);
    await verify(bytes, hash, stream);
    const finish = await prepare(version, stream.decode(bytes), hash);
    try {
      await access(db, id, {manifest, bytes}, saved?.manifest);
    } catch (err) {
      finish(false);
      throw err;
    }
    finish(true);
    latest = {version, hash};
    active = version;
  }

  let busy = false;
  return async () => {
    if (busy) return;
    busy = true;
    try {
      await refresh();
    } catch (err) {
      console.warn("Keeping BlackEngine asset version " + active + ":", kind, err.message);
    } finally {
      busy = false;
    }
  };
}

// The player uses one packaged BE4 profile. No caller-supplied URLs, identities
// or selectors can cross this interface. The existing polling contract is kept.
let downloads = null;
export function bundleDownloads() { return downloads; }

function bundleControls(worker, config, canActivate) {
  let serial = 0, current, queued, closed = false, automatic = config.bundleManual !== true;
  let state = Object.freeze({phase:"idle", active:0, prefetched:false});
  const listeners = new Set();
  function notify(next) {
    state = Object.freeze(next);
    for (const fn of [...listeners]) {
      try { fn(state); } catch { /* UI observers are isolated from the player. */ }
    }
  }
  function start() {
    if (current || !queued) return;
    current = queued;
    queued = undefined;
    const {id, mode} = current;
    try {
      if (closed || !canActivate()) throw Error("BE4 renderer unavailable");
      worker.postMessage({...config, bundleRequest:id, bundleMode:mode});
    } catch (error) {
      receive({bundleDone:id, status:{phase:"error", mode, error:error.message}});
    }
  }
  function interrupt() {
    if (!current || current.cancelling || current.committing) return false;
    current.cancelling = true;
    worker.postMessage({bundleCancel:current.id});
    return true;
  }
  function clearQueue() {
    if (!queued) return;
    queued.resolve(Object.freeze({phase:"cancelled", mode:queued.mode, active:state.active}));
    queued = undefined;
  }
  function submit(mode) {
    if (closed) return Promise.resolve(state);
    if (queued?.mode === mode) return queued.promise;
    if (current?.mode === mode && !current.cancelling && !queued) return current.promise;
    clearQueue();
    let resolve;
    const promise = new Promise(done=>{ resolve=done; });
    queued = {id:++serial, mode, promise, resolve};
    interrupt();
    start();
    return promise;
  }
  function receive({bundleStatus, bundleDone, status}) {
    if (!current || (bundleDone || bundleStatus) !== current.id) return;
    if (!bundleDone) {
      current.committing = status.phase === "committing";
      notify(status);
      return;
    }
    const finished = current;
    current = undefined;
    notify(status);
    finished.resolve(Object.freeze(status));
    start();
  }
  const api = Object.freeze({
    get status() { return state; },
    get automatic() { return automatic; },
    subscribe(fn) {
      if (typeof fn !== "function") throw TypeError("Expected a BE4 progress listener");
      if (!closed) listeners.add(fn);
      try { fn(state); } catch { /* Observers cannot interrupt the download. */ }
      return () => listeners.delete(fn);
    },
    prefetch() { automatic = false; return submit("prefetch"); },
    activate() { automatic = false; return submit("activate"); },
    update() { automatic = false; return submit("update"); },
    cancel() {
      automatic = false;
      const pending = !!queued;
      clearQueue();
      return interrupt() || pending;
    },
    resume() { automatic = true; return submit("auto"); },
  });
  return {
    api, receive,
    boot() { submit(automatic && !document.hidden ? "auto" : "restore"); },
    poll() { if (automatic && !current && !queued && !closed) submit("auto"); },
    close() {
      closed = true;
      automatic = false;
      clearQueue();
      notify({...state, phase:"error", error:"BE4 worker unavailable"});
      current?.resolve(state);
      current = undefined;
      listeners.clear();
      if (downloads === api) downloads = null;
    },
  };
}

export async function watchUpdates(config, applyColor, prepareScene, prepareTexture, prepareAudio, prepareSettings,
                                   canActivate=()=>true) {
  if (!config) return;
  const rgb = {
    kind:"BE1", name:"RGB", file:"manifest.txt", suffix:".rgb", limit:3,
    decode: bytes => bytes[0] * 65536 + bytes[1] * 256 + bytes[2],
  };
  const checkColor = config.bundle ? null : await createUpdater(config, rgb, (version, color) =>
    accepted => { if (accepted) applyColor(version, color); });
  async function prepareBundle(version, {color, scene, texture, audio, speed, particles, reuse, quality}, cold) {
    if ((config.applicationId || quality) && !prepareSettings) throw Error("missing Wang activation");
    // The worker waits for this phase before installing the new signed floor.
    // Even a settings-only release may need a fresh Wang emitter.
    if (reuse) return prepareSettings?.(version,speed,particles,true,quality);
    const finishAudio = prepareAudio(version, audio);
    let finishScene,finishTexture,finishSettings;
    try {
      finishScene = await prepareScene(version, scene, cold);
      finishTexture = await prepareTexture(version, texture);
      if (config.applicationId || quality) finishSettings=prepareSettings(version,speed,particles,false,quality);
    } catch (err) {
      finishScene?.(false);
      finishTexture?.(false);
      finishAudio(false);
      throw err;
    }
    // Synchronous: the next RAF cannot observe a partially swapped generation.
    return accepted => {
      try {finishSettings?.(accepted);}
      catch (error) { finishScene(false);finishTexture(false);finishAudio(false);throw error; }
      finishScene(accepted);
      finishTexture(accepted);
      finishAudio(accepted);
      if (accepted) applyColor(version, color);
    };
  }
  let worker, ready, abortBundle, controls, timer, stopped=false;
  const boot=config.bundle && config.applicationId ? new Promise(resolve=>{ready=resolve;}) : undefined;
  try {
    worker = new Worker(new URL("./scene-worker.mjs", import.meta.url), {
      type:"module", name:config.applicationId ?? "BlackEngine",
    });
    if (config.bundle) {
      controls = bundleControls(worker, config, canActivate);
      downloads = controls.api;
    }
    function stopWorker() {
      if (config.bundle && !stopped) {
        stopped=true;
        clearInterval(timer);
        controls.close();
        worker.terminate();
        abortBundle?.();
        console.warn("BE4 worker unavailable; cache status unknown, no pending generation activated");
      }
      ready?.();
    }
    worker.addEventListener("error",stopWorker);
    worker.addEventListener("messageerror",stopWorker);
    worker.onmessage = async ({data, ports:[reply]=[]}) => {
      if (data.bundleStatus || data.bundleDone) { controls?.receive(data); return; }
      if (data.noCache) { ready?.(); return; }
      try {
        const prepare = config.bundle ? prepareBundle :
          {BE2:prepareScene, BE3:prepareTexture, BE5:prepareAudio}[data.kind];
        const finish = await prepare(data.version, data.values, data.cold);
        // Device loss can race both GPU upload and the worker's IndexedDB
        // transaction. Reject the *whole* bundle, including audio and tint.
        function requireRenderer() {
          if (config.bundle && (stopped || !canActivate())) {
            finish(false);
            throw Error("renderer unavailable for BE4 activation");
          }
        }
        requireRenderer();
        // The BE4 worker serializes prepares; abort its outstanding candidate
        // if the channel dies without reporting whether the cache committed.
        if (config.bundle) abortBundle=()=>{
          abortBundle=undefined;
          reply.onmessage=null;
          reply.close();
          finish(false);
        };
        reply.onmessage = ({data:accepted}) => {
          abortBundle=undefined;
          try {
            if (accepted) requireRenderer();
            finish(accepted);
            if (config.bundle && accepted) reply.postMessage(true);
          } catch (error) {
            if (config.bundle && accepted) reply.postMessage(false);
            console.error("Activation failed:",error);
          } finally {
            if (data.cold) ready?.();
            reply.close();
          }
        };
        reply.postMessage(true);
      } catch (err) {
        console.warn("Resource preparation failed:", data.kind, err.message);
        reply.postMessage(false);
        reply.close();
      }
    };
  } catch (err) { ready?.();console.warn("Worker updates disabled:", err.message); }
  function poll() {
    if (stopped || !canActivate()) { ready?.(); return; }
    if (document.hidden) return;
    checkColor?.();
    if (controls) controls.poll();
    else worker?.postMessage(config);
  }
  if (controls) controls.boot();
  else poll();
  if (document.hidden && boot) document.addEventListener("visibilitychange",poll,{once:true});
  timer = setInterval(poll, 30000);
  return boot;
}
