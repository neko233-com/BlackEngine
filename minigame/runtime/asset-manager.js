'use strict';
// YooAsset 3.0.7-style runtime asset manager for mini-game hosts.
// Mirrors packages/asset-library/src/Manager.wang: four play modes, manifest
// version compare + pending atomic commit, bundle dependency closure and
// reference counts, tag downloader with retry/SHA-256 checks, cache repair,
// raw files and diagnostics events. Host supplies file/network I/O.

const PLAY_MODES = ['EditorSimulate', 'OfflinePlay', 'HostPlay', 'WebPlay'];
const {sha256Hex, toBytes} = require('./sha256.js');

function compareVersion(a, b) {
  const pa = String(a || '').split('.'), pb = String(b || '').split('.');
  const n = Math.max(pa.length, pb.length);
  for (let i = 0; i < n; i++) {
    const x = /^[0-9]+$/.test(pa[i] || '') ? Number(pa[i] || 0) : 0;
    const y = /^[0-9]+$/.test(pb[i] || '') ? Number(pb[i] || 0) : 0;
    if (x !== y) return x < y ? -1 : 1;
  }
  return 0;
}

function safeName(name) {
  return typeof name === 'string' && /^[A-Za-z0-9._/-]{1,128}$/.test(name);
}

function normalizeManifest(input) {
  if (!input) return null;
  if (typeof input === 'string') {
    try { input = JSON.parse(input); } catch (error) { throw Error('Invalid asset manifest JSON'); }
  }
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw Error('Invalid asset manifest');
  const version = typeof input.version === 'string' && input.version ? input.version : '0';
  const bundles = new Map(), assets = new Map(), rawFiles = new Map();
  if (input.format === 'be.remote-manifest/1' && input.files && typeof input.files === 'object' && !Array.isArray(input.files)) {
    for (const [name, entry] of Object.entries(input.files)) {
      if (!safeName(name) || !entry || typeof entry !== 'object' ||
          !Number.isInteger(entry.size) || entry.size < 0 ||
          typeof entry.sha256 !== 'string' || !/^[0-9a-f]{64}$/.test(entry.sha256))
        throw Error('Invalid asset manifest file: ' + name);
      const bundleName = 'file_' + name.replace(/[^A-Za-z0-9_.-]/g, '_');
      bundles.set(bundleName, {name: bundleName, size: entry.size, hash: entry.sha256, tags: ['remote'],
        deps: [], assets: [name], path: name});
      assets.set(name, {address: name, bundle: bundleName, size: entry.size, kind: 'remote'});
    }
    return {version, bundles, assets, rawFiles};
  }
  const rawBundles = Array.isArray(input.bundles) ? input.bundles : [];
  const rawAssets = Array.isArray(input.assets) ? input.assets : [];
  for (const row of rawBundles) {
    if (!row || typeof row !== 'object' || !safeName(row.name) || bundles.has(row.name) ||
        !Number.isInteger(row.size) || row.size < 0 ||
        (row.hash !== undefined && (typeof row.hash !== 'string' || !/^[0-9a-f]{64}$/.test(row.hash))))
      throw Error('Invalid asset manifest bundle');
    const tags = Array.isArray(row.tags) ? row.tags.map(String) : [];
    const deps = Array.isArray(row.deps) ? row.deps.map(String) : [];
    bundles.set(row.name, {name: row.name, size: row.size, hash: row.hash || '', tags, deps,
      assets: [], path: typeof row.path === 'string' && safeName(row.path) ? row.path : row.name});
  }
  for (const row of rawAssets) {
    if (!row || typeof row !== 'object' || !safeName(row.address) || assets.has(row.address) ||
        !safeName(row.bundle) || !bundles.has(row.bundle) ||
        !Number.isInteger(row.size) || row.size < 0)
      throw Error('Invalid asset manifest asset');
    assets.set(row.address, {address: row.address, bundle: row.bundle, size: row.size, kind: row.kind || 'dlc'});
    bundles.get(row.bundle).assets.push(row.address);
  }
  for (const b of bundles.values()) for (const dep of b.deps) if (!bundles.has(dep)) throw Error('Unknown asset bundle dependency: ' + dep);
  const raw = Array.isArray(input.rawFiles) ? input.rawFiles : [];
  for (const row of raw) {
    if (!row || typeof row !== 'object' || !safeName(row.address) || !safeName(row.bundle) || !bundles.has(row.bundle))
      throw Error('Invalid asset manifest raw file');
    rawFiles.set(row.address, {address: row.address, path: typeof row.path === 'string' ? row.path : row.address, bundle: row.bundle});
  }
  return {version, bundles, assets, rawFiles};
}

function bundleClosure(manifest, root) {
  const seen = new Set(), stack = [root];
  while (stack.length) {
    const name = stack.pop();
    if (seen.has(name)) continue;
    seen.add(name);
    const bundle = manifest.bundles.get(name);
    if (!bundle) return null;
    for (const dep of bundle.deps) stack.push(dep);
  }
  return seen;
}

function createManager(mode, deps = {}) {
  const validMode = PLAY_MODES.includes(mode);
  const hashFn = typeof deps.sha256 === 'function' ? deps.sha256 : sha256Hex;
  const state = {
    mode: validMode ? mode : 'Invalid', status: validMode ? 'Uninitialized' : 'Failed', error: '',
    builtin: null, cached: null, remote: null, active: null, pending: null, update: false,
    version: '', pendingVersion: '', nextDownloader: 1,
    assetRefs: new Map(), bundleRefs: new Map(), ready: new Map(), events: [], downloaders: new Map()
  };
  function emit(kind, detail = '') { state.events.push({kind, detail, at: state.events.length}); }
  function error(message) { state.error = message; return false; }
  function key(name, hash) { return name + ':' + (hash || ''); }
  function isBundleReady(manifest, name, readyMap = state.ready) {
    if (!validMode) return false;
    const bundle = manifest && manifest.bundles.get(name);
    if (!bundle) return false;
    // Builtin bundles are ready without downloading.
    if (manifest === state.builtin || (state.ready.get(key(bundle.name, bundle.hash)) === 'builtin')) return true;
    if (readyMap.get(key(bundle.name, bundle.hash)) !== 'ready') return false;
    for (const dep of bundle.deps) if (!isBundleReady(manifest, dep, readyMap)) return false;
    return true;
  }
  function closureReady(manifest, name) {
    const closure = bundleClosure(manifest, name);
    if (!closure) return false;
    for (const item of closure) if (!isBundleReady(manifest, item)) return false;
    return true;
  }
  function manifestOf(input) {
    try { return normalizeManifest(input); } catch (e) { error(String(e.message || e)); return null; }
  }
  const mgr = {
    PlayMode: state.mode,
    CompareVersion: compareVersion,
    Initialize(builtinInput, cachedInput, remoteInput) {
      if (!validMode) return false;
      const builtin = builtinInput ? manifestOf(builtinInput) : null;
      const cached = cachedInput ? manifestOf(cachedInput) : null;
      const remote = remoteInput ? manifestOf(remoteInput) : null;
      if (builtinInput && !builtin) return false;
      if (cachedInput && !cached) return false;
      if (remoteInput && !remote) return false;
      state.builtin = builtin; state.cached = cached; state.remote = remote;
      let active = builtin, pending = null, update = false;
      if (state.mode === 'EditorSimulate') active = builtin || cached || remote;
      else if (state.mode === 'OfflinePlay') active = cached || builtin;
      else if (state.mode === 'HostPlay' || state.mode === 'WebPlay') {
        active = cached || builtin;
        if (remote && (!active || compareVersion(remote.version, active.version) > 0)) { pending = remote; update = true; }
      }
      if (!active && pending) { active = pending; pending = null; update = false; }
      if (!active) return error('no usable asset manifest');
      state.active = active; state.pending = pending; state.update = update;
      state.version = active.version; state.pendingVersion = pending ? pending.version : '';
      for (const b of active.bundles.values()) {
        if (active === builtin) state.ready.set(key(b.name, b.hash), 'builtin');
        else if (state.ready.get(key(b.name, b.hash)) === 'ready') continue;
        else if (cached && active === cached) state.ready.set(key(b.name, b.hash), 'ready');
      }
      state.status = 'Ready';
      emit('initialized', state.mode + ':' + state.version + (pending ? ' pending=' + pending.version : ''));
      return true;
    },
    ActiveVersion: () => state.version,
    PendingVersion: () => state.pendingVersion,
    NeedsUpdate: () => state.update && !!state.pending,
    ActiveManifest: () => state.active,
    PendingManifest: () => state.pending,
    CheckRemote(remoteInput) {
      if (state.status !== 'Ready') return error('manager not ready');
      const remote = manifestOf(remoteInput);
      if (!remote) return false;
      if (compareVersion(remote.version, state.version) <= 0) return error('remote version is not newer');
      state.remote = remote; state.pending = remote; state.update = true; state.pendingVersion = remote.version;
      emit('remote-checked', remote.version);
      return true;
    },
    CommitPending() {
      if (!state.update || !state.pending) return error('no pending update');
      for (const b of state.pending.bundles.values()) {
        const k = key(b.name, b.hash);
        if (state.ready.get(k) === 'ready') continue;
        // A cached copy matching the pending hash is accepted; otherwise wait.
        if (state.ready.get(k) === 'builtin' && state.pending === state.builtin) continue;
        return error('pending bundle not ready: ' + b.name);
      }
      state.active = state.pending; state.pending = null; state.update = false;
      state.version = state.active.version; state.pendingVersion = '';
      emit('pending-committed', state.version);
      return true;
    },
    LoadAsset(address) {
      if (state.status !== 'Ready') { error('manager not ready'); return null; }
      const asset = state.active.assets.get(address);
      if (!asset) { error('missing asset: ' + address); return null; }
      if (!closureReady(state.active, asset.bundle)) { error('asset bundle not ready: ' + asset.bundle); return null; }
      let handle = state.assetRefs.get(address);
      if (!handle) { handle = {address, bundle: asset.bundle, refs: 0}; state.assetRefs.set(address, handle); }
      handle.refs += 1;
      for (const name of bundleClosure(state.active, asset.bundle)) {
        state.bundleRefs.set(name, (state.bundleRefs.get(name) || 0) + 1);
      }
      emit('asset-loaded', address);
      return handle;
    },
    ReleaseAsset(handle) {
      if (!handle || typeof handle.address !== 'string') return false;
      const record = state.assetRefs.get(handle.address);
      if (!record || record.refs <= 0) return false;
      record.refs -= 1;
      const closure = bundleClosure(state.active, record.bundle) || new Set([record.bundle]);
      for (const name of closure) {
        const next = Math.max(0, (state.bundleRefs.get(name) || 0) - 1);
        if (next === 0) state.bundleRefs.delete(name); else state.bundleRefs.set(name, next);
      }
      if (record.refs === 0) state.assetRefs.delete(handle.address);
      emit('asset-released', handle.address);
      return true;
    },
    IsLoaded(address) { return state.assetRefs.has(address); },
    AssetRefCount(address) { const h = state.assetRefs.get(address); return h ? h.refs : 0; },
    BundleRefCount(name) { return state.bundleRefs.get(name) || 0; },
    UnloadUnused() {
      let count = 0;
      for (const [name] of state.active.bundles) if (!state.bundleRefs.has(name)) count++;
      emit('unused-unload-check', String(count));
      return count;
    },
    MarkBundleReady(name, hash, kind = 'ready') {
      let manifest = state.active;
      let b = state.active && state.active.bundles.get(name);
      if (state.pending) {
        const pb = state.pending.bundles.get(name);
        if (pb && hash && pb.hash === hash && (!b || b.hash !== hash)) { manifest = state.pending; b = pb; }
      }
      if (!b) return error('missing bundle: ' + name);
      if (hash !== undefined && hash !== null && hash !== '' && b.hash && b.hash !== hash) return error('bundle hash mismatch');
      state.ready.set(key(b.name, b.hash), kind);
      emit('bundle-ready', name);
      return true;
    },
    InvalidateBundle(name) {
      const b = state.active && state.active.bundles.get(name);
      if (!b) return error('missing bundle: ' + name);
      state.ready.delete(key(name, b.hash));
      emit('bundle-invalidated', name);
      return true;
    },
    ClearCache(keepBuiltin = true) {
      let removed = 0;
      for (const [k, kind] of [...state.ready]) {
        if (keepBuiltin && kind === 'builtin') continue;
        state.ready.delete(k); removed++;
      }
      emit('cache-cleared', String(removed));
      return removed;
    },
    CreateDownloader(urlBase, tag = '', maxConcurrent = 4, retry = 1) {
      if (state.status !== 'Ready') { error('manager not ready'); return null; }
      const manifest = state.pending || state.active;
      const tasks = [];
      for (const b of manifest.bundles.values()) {
        if (manifest === state.active && isBundleReady(manifest, b.name)) continue;
        if (tag && !b.tags.includes(tag)) continue;
        const k = key(b.name, b.hash);
        if (manifest === state.pending && state.ready.get(k) === 'ready') continue;
        tasks.push({id: tasks.length, name: b.name, hash: b.hash, size: b.size, path: b.path,
          state: 'queued', attempts: 0, bytesDone: 0});
      }
      const id = state.nextDownloader++;
      const dl = {id, urlBase: String(urlBase || ''), tag, maxConcurrent: Math.max(1, maxConcurrent),
        retry: Math.max(0, retry), tasks, canceled: false};
      state.downloaders.set(id, dl);
      emit('downloader-created', id + ':' + tasks.length);
      return id;
    },
    DownloaderNextTask(id) {
      const dl = state.downloaders.get(id);
      if (!dl || dl.canceled) return null;
      if (dl.tasks.filter(t => t.state === 'running').length >= dl.maxConcurrent) return null;
      const task = dl.tasks.find(t => t.state === 'queued');
      if (!task) return null;
      task.state = 'running'; task.attempts += 1;
      return {id: task.id, bundle: task.name, url: taskUrl(dl, task), size: task.size, hash: task.hash, attempt: task.attempts};
    },
    DownloaderProgress(id) {
      const dl = state.downloaders.get(id);
      if (!dl) return null;
      const total = dl.tasks.length;
      const done = dl.tasks.filter(t => t.state === 'done').length;
      const failed = dl.tasks.filter(t => t.state === 'failed').length;
      return {total, done, failed, pending: total - done - failed};
    },
    CancelDownloader(id) {
      const dl = state.downloaders.get(id);
      if (!dl) return false;
      dl.canceled = true;
      for (const task of dl.tasks) if (task.state === 'running' || task.state === 'queued') task.state = 'cancelled';
      emit('downloader-canceled', String(id));
      return true;
    },
    FinishDownload(id, taskId, ok, bytesDone, actualHash, err = '') {
      const dl = state.downloaders.get(id);
      if (!dl || dl.canceled) return false;
      const task = dl.tasks.find(t => t.id === taskId);
      if (!task || task.state !== 'running') return false;
      task.bytesDone = Number(bytesDone) || 0;
      if (ok) {
        if (task.size >= 0 && task.bytesDone !== task.size) { ok = false; err = 'size mismatch'; }
        else if (task.hash && String(actualHash || '').toLowerCase() !== task.hash) { ok = false; err = 'checksum mismatch'; }
      }
      if (ok) {
        const manifest = state.pending || state.active;
        const bundle = manifest.bundles.get(task.name);
        state.ready.set(key(task.name, bundle.hash), 'ready');
        task.state = 'done';
        emit('download-done', task.name);
        return true;
      }
      if (task.attempts <= dl.retry) {
        task.state = 'queued';
        emit('download-retry', task.name);
        return false;
      }
      task.state = 'failed';
      error('download failed: ' + task.name + (err ? ': ' + err : ''));
      emit('download-failed', task.name);
      return false;
    },
    IsBundleReady(name) { return state.active ? isBundleReady(state.active, name) : false; },
    RawFileCount: () => state.active ? state.active.rawFiles.size : 0,
    RawFilePath(address) { const r = state.active && state.active.rawFiles.get(address); return r ? r.path : ''; },
    RawFileBundle(address) { const r = state.active && state.active.rawFiles.get(address); return r ? r.bundle : ''; },
    RawFileReady(address) {
      const r = state.active && state.active.rawFiles.get(address);
      return !!r && closureReady(state.active, r.bundle);
    },
    AssetCount: () => state.active ? state.active.assets.size : 0,
    LastError: () => state.error,
    State: () => state.status,
    EventCount: () => state.events.length,
    Event(index) { return state.events[index] || null; },
    Events: () => state.events.slice(),
    // Bridge used by the mini-game remote host: connect a verified file as a
    // ready bundle without changing the public downloader API.
    MarkFileReady(name) {
      if (!state.active) return false;
      const bundle = [...state.active.bundles.values()].find(b => b.path === name);
      if (!bundle) return false;
      state.ready.set(key(bundle.name, bundle.hash), 'ready');
      emit('bundle-ready', bundle.name);
      return true;
    },
    MarkFileInvalid(name) {
      if (!state.active) return false;
      const bundle = [...state.active.bundles.values()].find(b => b.path === name);
      if (!bundle) return false;
      state.ready.delete(key(bundle.name, bundle.hash));
      emit('bundle-invalidated', bundle.name);
      return true;
    },
    VerifyBytes(expectedHash, bytes) {
      return hashFn(toBytes(bytes)) === String(expectedHash || '').toLowerCase();
    }
  };
  function taskUrl(dl, task) {
    const base = dl.urlBase.replace(/\/+$/, '');
    const path = task.path || task.name;
    return base + '/' + path + (task.hash ? '?v=' + task.hash.slice(0, 12) : '');
  }
  return mgr;
}

module.exports = {createManager, compareVersion, normalizeManifest, PLAY_MODES};