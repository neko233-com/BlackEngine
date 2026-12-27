// Web-friendly async asset cache with explicit sync cache reads, LRU index and
// polled content refresh (watch/refresh). Web cannot block on network I/O:
// load/refresh are always Promises; getSync only reads an already-loaded entry.

export function contentHash(bytes) {
  let h = 0x811c9dc5;
  for (let i = 0; i < bytes.length; i++) {
    h ^= bytes[i];
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h >>> 0;
}

function checkPath(path) {
  if (typeof path !== 'string' || path.length === 0 || path.length > 512) {
    throw new Error('Invalid asset path');
  }
}

async function normalize(result) {
  if (result instanceof Uint8Array) {
    return { bytes: result, etag: '', lastModified: '' };
  }
  if (result instanceof ArrayBuffer) {
    return { bytes: new Uint8Array(result), etag: '', lastModified: '' };
  }
  if (ArrayBuffer.isView(result)) {
    return { bytes: new Uint8Array(result.buffer, result.byteOffset, result.byteLength), etag: '', lastModified: '' };
  }
  if (result && typeof result.arrayBuffer === 'function') {
    if ('ok' in result && !result.ok) throw new Error('Asset fetch failed');
    const bytes = new Uint8Array(await result.arrayBuffer());
    return {
      bytes,
      etag: typeof result.headers?.get === 'function' ? (result.headers.get('etag') || '') : '',
      lastModified: typeof result.headers?.get === 'function' ? (result.headers.get('last-modified') || '') : '',
    };
  }
  if (result && result.bytes !== undefined) {
    const inner = await normalize(result.bytes);
    return {
      bytes: inner.bytes,
      etag: typeof result.etag === 'string' ? result.etag : '',
      lastModified: typeof result.lastModified === 'string' ? result.lastModified : '',
    };
  }
  throw new Error('Unsupported asset fetch result');
}

export function createAssetLoader(options = {}) {
  const fetcher = options.fetch;
  const now = typeof options.now === 'function' ? options.now : () => Date.now();
  const maxBytes = Number.isInteger(options.maxBytes) && options.maxBytes > 0 ? options.maxBytes : 32 * 1024 * 1024;
  const maxEntries = Number.isInteger(options.maxEntries) && options.maxEntries > 0 ? options.maxEntries : 512;
  const entries = new Map();
  const inflight = new Map();
  const watches = new Map();
  let totalBytes = 0;
  const counters = { hits: 0, misses: 0, reloads: 0, refreshes: 0, deduped: 0, evictions: 0, watchErrors: 0, fetches: 0 };

  function touch(path, entry) {
    entries.delete(path);
    entries.set(path, entry);
  }

  function evict() {
    while ((totalBytes > maxBytes || entries.size > maxEntries) && entries.size > 0) {
      const oldest = entries.keys().next().value;
      const entry = entries.get(oldest);
      entries.delete(oldest);
      totalBytes -= entry.bytes.length;
      counters.evictions += 1;
    }
  }

  async function fetchRaw(path, signal) {
    if (typeof fetcher !== 'function') throw new Error('Asset loader requires fetch');
    counters.fetches += 1;
    const result = await fetcher(path, signal ? { signal } : {});
    const normalized = await normalize(result);
    if (!(normalized.bytes instanceof Uint8Array)) throw new Error('Invalid asset bytes');
    if (normalized.bytes.length > maxBytes) throw new Error('Asset exceeds cache budget: ' + path);
    normalized.hash = contentHash(normalized.bytes);
    return normalized;
  }

  function store(path, fetched) {
    const previous = entries.get(path);
    const changed = !previous || previous.hash !== fetched.hash;
    if (previous) {
      totalBytes -= previous.bytes.length;
    } else {
      counters.misses += 1;
    }
    const entry = {
      path,
      bytes: fetched.bytes,
      hash: fetched.hash,
      etag: fetched.etag,
      lastModified: fetched.lastModified,
      stamp: now(),
      generation: previous ? (changed ? previous.generation + 1 : previous.generation) : 1,
    };
    if (previous && changed) counters.reloads += 1;
    if (previous && !changed) counters.refreshes += 1;
    totalBytes += entry.bytes.length;
    entries.delete(path);
    entries.set(path, entry);
    evict();
    return { entry, changed };
  }

  async function loadFresh(path, signal) {
    const fetched = await fetchRaw(path, signal);
    return store(path, fetched);
  }

  async function deduped(path, signal, force) {
    if (!force) {
      const cached = entries.get(path);
      if (cached) {
        counters.hits += 1;
        touch(path, cached);
        return cached;
      }
    }
    const key = path;
    const pending = inflight.get(key);
    if (pending) {
      counters.deduped += 1;
      return pending;
    }
    const promise = loadFresh(path, signal).then(
      (result) => result.entry,
      (error) => { throw error; },
    ).finally(() => { inflight.delete(key); });
    inflight.set(key, promise);
    return promise;
  }

  async function load(path, opts = {}) {
    checkPath(path);
    const force = opts.force === true;
    if (!force && entries.has(path)) {
      counters.hits += 1;
      const entry = entries.get(path);
      touch(path, entry);
      return entry.bytes;
    }
    const entry = await deduped(path, opts.signal, force);
    return entry.bytes;
  }

  // Sync API only serves loaded cache entries; it never performs I/O.
  function getSync(path) {
    checkPath(path);
    const entry = entries.get(path);
    if (!entry) return null;
    counters.hits += 1;
    touch(path, entry);
    return entry.bytes;
  }

  function peekSync(path) {
    checkPath(path);
    const entry = entries.get(path);
    if (!entry) return null;
    return { bytes: entry.bytes, hash: entry.hash, generation: entry.generation, etag: entry.etag };
  }

  async function refresh(path, opts = {}) {
    checkPath(path);
    const pending = inflight.get(path);
    if (pending) {
      counters.deduped += 1;
      await pending;
    }
    const previous = entries.get(path);
    const before = previous ? previous.hash : null;
    const result = await deduped(path, opts.signal, true);
    const after = entries.get(path);
    if (!after) return false;
    return before === null || before !== after.hash;
  }

  function invalidate(path) {
    checkPath(path);
    const entry = entries.get(path);
    if (!entry) return false;
    entries.delete(path);
    totalBytes -= entry.bytes.length;
    return true;
  }

  function clear() {
    entries.clear();
    inflight.clear();
    totalBytes = 0;
  }

  function watch(path, listener) {
    checkPath(path);
    if (typeof listener !== 'function') throw new Error('Watch listener must be a function');
    if (!watches.has(path)) watches.set(path, []);
    watches.get(path).push(listener);
    return () => {
      const list = watches.get(path);
      if (!list) return;
      const index = list.indexOf(listener);
      if (index >= 0) list.splice(index, 1);
      if (list.length === 0) watches.delete(path);
    };
  }

  async function pollWatches(opts = {}) {
    let changed = 0;
    for (const path of [...watches.keys()]) {
      const previous = entries.get(path);
      const previousBytes = previous ? previous.bytes : null;
      const previousHash = previous ? previous.hash : null;
      try {
        if (opts.signal?.aborted) throw new Error('Aborted');
        await deduped(path, opts.signal, true);
        const current = entries.get(path);
        if (current && (previousHash === null || current.hash !== previousHash)) {
          changed += 1;
          for (const listener of [...(watches.get(path) || [])]) {
            await Promise.resolve(listener(path, current.bytes, { hash: current.hash, generation: current.generation, previous: previousBytes }));
          }
        }
      } catch {
        counters.watchErrors += 1;
        // Keep the previous cached entry when a watch refresh fails.
        if (previous && !entries.has(path)) {
          entries.set(path, previous);
          totalBytes += previous.bytes.length;
        }
      }
    }
    return changed;
  }

  function stats() {
    return {
      entries: entries.size,
      bytes: totalBytes,
      ...counters,
      watchers: watches.size,
    };
  }

  function entryAt(path) {
    return entries.get(path) || null;
  }

  return { load, getSync, peekSync, refresh, invalidate, clear, watch, pollWatches, stats, entryAt };
}

// Browser I/O bridge only. Wang owns admission, priority and dispatch order.
// One runtime per owner, reused across batches. No Worker or shared memory.
export async function createAssetDispatcher(runtime, payload) {
  const decoder = new TextDecoder();
  let words = [], cursor = 0, output = '', errors = '';
  const { instance } = await WebAssembly.instantiate(runtime, { env: {
    wang_host_now_ms: () => words[cursor++],
    wang_host_print(ptr, n, error) {
      const text = decoder.decode(new Uint8Array(w.memory.buffer, ptr, n));
      if (error) errors += text;
      else output += text;
    },
  } });
  const w = instance.exports;
  const abi = w.wang_abi_version();
  if (abi !== 1 && abi !== 2) throw Error('Unsupported Wang preload ABI');
  const ptr = w.wang_alloc(payload.length);
  new Uint8Array(w.memory.buffer, ptr, payload.length).set(payload);
  let loaded = false, closed = false, busy = false;
  function load() {
    if (abi !== 2 || loaded) return;
    errors = '';
    if (w.wang_load_bundle(ptr, payload.length)) throw Error(errors || 'Wang preload failed');
    loaded = true;
  }
  function close() {
    if (closed) return;
    closed = true;
    if (loaded) w.wang_unload();
    w.wang_free(ptr, payload.length);
  }
  function call(input) {
    words = input;
    cursor = 0;
    output = errors = '';
    const code = abi === 2 ? w.wang_run_loaded() : w.wang_run_bundle(ptr, payload.length);
    if (code || errors) throw Error(errors || 'Wang preload exited ' + code);
    if (output.trim() === '-1') throw Error('Wang preload queue full');
    if (cursor !== input.length) throw Error('Invalid Wang preload input');
    return output.trim() ? output.trim().split(/\s+/).map(Number) : [];
  }
  async function dispatch(requests, signal) {
    const inputs = [abi === 2 ? requests.length : -requests.length];
    for (const {priority = 0, speculative = false} of requests) {
      if (!Number.isSafeInteger(priority)) throw Error('Invalid asset priority');
      inputs.push(priority, Number(speculative));
    }
    load();
    let plan = call(inputs);
    const results = [];
    for (let i = 0; i < requests.length; ++i) {
      const id = plan.shift();
      if (!Number.isInteger(id) || id < 0 || id >= requests.length || Object.hasOwn(results, id))
        throw Error('Invalid Wang preload dispatch');
      // A cached read may settle in the same microtask. Yield a real turn
      // between jobs so paint and input can run even when every asset hits.
      if (i) await (globalThis.scheduler?.yield?.() ?? new Promise(resolve => setTimeout(resolve, 0)));
      if (closed) throw Error('Wang preload closed');
      signal?.throwIfAborted();
      results[id] = await requests[id].run(signal);
      if (closed) throw Error('Wang preload closed');
      signal?.throwIfAborted();
      if (abi === 2) plan = call([0, id]);
    }
    if (plan.length) throw Error('Unexpected Wang preload work');
    return results;
  }
  async function run(requests, signal) {
    if (closed || busy) throw Error('Wang preload closed or busy');
    signal?.throwIfAborted();
    if (!requests.length) return [];
    busy = true;
    try { return await dispatch(requests, signal); }
    catch (error) {
      // A failed batch cannot leak pending tickets into the next one.
      if (!closed && loaded) w.wang_unload();
      loaded = false;
      throw error;
    } finally { busy = false; }
  }
  load();
  return {run, close};
}
