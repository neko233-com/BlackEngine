// Consumer for blackengine.assetplan/1 emitted by Wang SmartPack.PlanJson.
// The exporter uses explicit package assignments instead of guessing FFD bins;
// runtime hosts can use streamSchedule for play-while-downloading.
const own = (value, key) => Object.prototype.hasOwnProperty.call(value, key);
const isObject = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const safeName = value => typeof value === 'string' && /^[A-Za-z0-9._/-]{1,128}$/.test(value);
const packageName = value => value === 'main' || value === 'remote' || value === 'indep' || /^pkg[1-9][0-9]?$/.test(value);
const check = (ok, message) => { if (!ok) throw Error(message); };

export function parseAssetPlan(value) {
  if (isObject(value) && value.plan && value.assets instanceof Map && value.bundles instanceof Map) return value;
  let plan = value;
  if (typeof value === 'string') {
    try { plan = JSON.parse(value); } catch { throw Error('Invalid asset plan JSON'); }
  }
  check(isObject(plan) && plan.ok === true && plan.format === 'blackengine.assetplan/1', 'Invalid asset plan header');
  check(Number.isInteger(plan.mainBytes) && plan.mainBytes >= 0 &&
    Number.isInteger(plan.localBytes) && plan.localBytes >= 0 &&
    Number.isInteger(plan.remoteBytes) && plan.remoteBytes >= 0 &&
    Number.isInteger(plan.packages) && plan.packages >= 0, 'Invalid asset plan totals');
  check(Array.isArray(plan.bundles) && plan.bundles.length >= 1, 'Asset plan has no bundles');
  check(Array.isArray(plan.assets) && plan.assets.length >= 1, 'Asset plan has no assets');
  check(Array.isArray(plan.streamOrder), 'Invalid asset plan stream order');
  const bundles = new Map();
  for (const bundle of plan.bundles) {
    check(isObject(bundle) && safeName(bundle.name) && !bundles.has(bundle.name) &&
      packageName(bundle.package) && safeName(bundle.kind) &&
      Number.isInteger(bundle.size) && bundle.size >= 0 &&
      Array.isArray(bundle.assets) && Array.isArray(bundle.deps), 'Invalid asset plan bundle');
    for (const asset of bundle.assets) check(safeName(asset), 'Invalid asset plan bundle asset');
    for (const dep of bundle.deps) check(safeName(dep), 'Invalid asset plan bundle dependency');
    bundles.set(bundle.name, bundle);
  }
  for (const bundle of plan.bundles) {
    for (const dep of bundle.deps) check(bundles.has(dep), 'Unknown asset plan dependency: '+dep);
  }
  const assets = new Map();
  for (const asset of plan.assets) {
    check(isObject(asset) && safeName(asset.address) && !assets.has(asset.address) &&
      safeName(asset.bundle) && bundles.has(asset.bundle) &&
      packageName(asset.package) && asset.package === bundles.get(asset.bundle).package &&
      Number.isInteger(asset.size) && asset.size >= 0 &&
      Number.isInteger(asset.streamOrder) && asset.streamOrder >= 0, 'Invalid asset plan asset');
    check(bundles.get(asset.bundle).assets.includes(asset.address), 'Asset plan bundle does not list asset: '+asset.address);
    assets.set(asset.address, asset);
  }
  const stream = [];
  for (const address of plan.streamOrder) {
    check(typeof address === 'string' && assets.has(address) && !stream.includes(address), 'Invalid asset plan stream order entry');
    const asset = assets.get(address);
    check(asset.kind === 'stream' && asset.streamOrder === stream.length + 1, 'Asset plan stream order mismatch');
    stream.push(address);
  }
  for (const asset of plan.assets) {
    if (asset.kind === 'stream') check(asset.streamOrder > 0, 'Streaming asset missing stream order: '+asset.address);
    else check(asset.streamOrder === 0, 'Non-stream asset has stream order: '+asset.address);
  }
  return {plan, bundles, assets, stream};
}

export function addressForKey(key) {
  if (key === 'atlas' || key === 'atlasBytes' || key === 'gameplay' || key === 'scene') return key;
  if (key.startsWith('audio:')) return 'audio/'+key.slice(6);
  if (key.startsWith('hd:')) return 'hd/'+key.slice(3);
  const match = /^host:(.+)$/.exec(key);
  if (match) return 'host/'+match[1];
  return '';
}

// Shared default classification for generated plans and plan-free BEAB grouping.
export function defaultAssetGroup(address) {
  return address === 'atlas' || address === 'atlasBytes' || address === 'gameplay' ? 'boot'
    : address.startsWith('audio/') ? 'audio' : address.startsWith('hd/') ? 'hd' : address.split('/')[0] || 'misc';
}

// Build a deterministic blackengine.assetplan/1 from the exporter's final
// placement. Package names come from placement paths (main/pkgN/indep/remote).
export function buildAssetPlan(entries, remoteKeys = new Set(), placement = {}, options = {}) {
  const bundles = new Map();
  const assets = [];
  for (const entry of entries) {
    if (!entry.movable) continue;
    const address = addressForKey(entry.key);
    check(address, 'Asset plan unsupported resource key: '+entry.key);
    let pkg = 'main';
    if (remoteKeys.has(entry.key)) pkg = 'remote';
    else if (options.independent === true) pkg = 'indep';
    else {
      const path = placement[entry.key];
      if (typeof path === 'string') {
        if (path.startsWith('indep/')) pkg = 'indep';
        else if (/^pkg[1-9][0-9]?\//.test(path)) pkg = path.slice(0, path.indexOf('/'));
      }
    }
    const size = Number.isInteger(entry.size) ? entry.size
      : Number.isInteger(entry.data?.length) ? entry.data.length : 0;
    check(size >= 0, 'Invalid asset plan resource size: '+entry.key);
    const kind = pkg === 'main' || pkg === 'indep' ? 'core' : pkg === 'remote' ? 'remote' : 'dlc';
    const bundleName = pkg === 'main' ? 'core_boot' : pkg + '_content';
    check(safeName(bundleName), 'Invalid generated bundle name: '+bundleName);
    if (!bundles.has(bundleName)) {
      bundles.set(bundleName, {name: bundleName, package: pkg, kind, size: 0, assets: [], deps: []});
    }
    const bundle = bundles.get(bundleName);
    check(bundle.package === pkg && bundle.kind === kind, 'Asset plan package conflict: '+bundleName);
    bundle.assets.push(address);
    bundle.size += size;
    assets.push({address, bundle: bundleName, package: pkg, kind, size, streamOrder: 0});
  }
  check(assets.length > 0, 'Asset plan has no movable resources');
  const bundleList = [...bundles.values()];
  const sum = pkg => assets.filter(asset => asset.package === pkg).reduce((total, asset) => total + asset.size, 0);
  const localBytes = assets.filter(asset => asset.package !== 'remote').reduce((total, asset) => total + asset.size, 0);
  const packageCount = new Set(assets.map(asset => asset.package)
    .filter(name => /^pkg[1-9][0-9]?$/.test(name) || name === 'indep')).size;
  const plan = {
    ok: true,
    format: 'blackengine.assetplan/1',
    mainBytes: sum('main') + (options.independent === true ? 0 : sum('indep')),
    localBytes,
    remoteBytes: sum('remote'),
    packages: packageCount,
    streamOrder: [],
    bundles: bundleList,
    assets
  };
  parseAssetPlan(plan);
  return plan;
}

// Build a deterministic SmartPack-style plan directly from the export asset
// list plus an optional dependency graph (assets/asset-plan.graph.json).
// Graph entry: {address|key, group, kind, order, deps}. Core assets go to the
// main package while they fit, dlc/stream groups are FFD-packed into pkgN,
// remote/hot go to remote, independent goes to indep, and deps become bundle
// dependency edges. Without a graph, deterministic defaults are derived from
// the exporter resource keys.
export function buildSmartPlan(entries, remoteKeys = new Set(), options = {}) {
  const graphRaw = options.graph || {};
  const graphAssets = Array.isArray(graphRaw) ? graphRaw : Array.isArray(graphRaw.assets) ? graphRaw.assets : [];
  const byAddress = new Map();
  for (const item of graphAssets) {
    check(isObject(item), 'Invalid asset graph entry');
    const address = item.address || addressForKey(item.key || '');
    check(safeName(address) && !byAddress.has(address), 'Invalid or duplicate asset graph address');
    const kind = item.kind || 'dlc';
    check(['core','dlc','stream','hot','remote','independent'].includes(kind), 'Invalid asset graph kind: '+address);
    const group = item.group || address.split('/')[0] || 'misc';
    check(/^[A-Za-z0-9_.-]{1,40}$/.test(group), 'Invalid asset graph group: '+address);
    const order = item.order === undefined ? 0 : item.order;
    check(Number.isInteger(order) && order >= 0, 'Invalid asset graph order: '+address);
    const deps = Array.isArray(item.deps) ? item.deps.map(d => typeof d === 'string' && d.includes(':') ? addressForKey(d) : d) : [];
    for (const dep of deps) check(safeName(dep), 'Invalid asset graph dependency: '+address);
    byAddress.set(address, {address, kind, group, order, deps});
  }
  const specs = [];
  const movable = entries.filter(entry => entry.movable);
  for (const entry of movable) {
    const address = addressForKey(entry.key);
    check(address, 'Asset plan unsupported resource key: '+entry.key);
    check(!specs.some(s => s.address === address), 'Duplicate asset plan address: '+address);
    const size = Number.isInteger(entry.size) ? entry.size
      : Number.isInteger(entry.data?.length) ? entry.data.length : 0;
    check(size >= 0, 'Invalid asset plan resource size: '+entry.key);
    const remote = remoteKeys.has(entry.key);
    const item = byAddress.get(address);
    if (item) {
      check(remote === (item.kind === 'remote' || item.kind === 'hot'),
        'Asset graph package conflicts with remote config: '+address);
      specs.push({...item, size});
    } else {
      const core = address === 'atlas' || address === 'atlasBytes' || address === 'gameplay';
      const kind = remote ? 'remote' : core ? 'core' : 'dlc';
      const group = defaultAssetGroup(address);
      specs.push({address, kind, group, order: 0, deps: [], size});
    }
  }
  check(specs.length > 0, 'Asset plan has no movable resources');
  if (byAddress.size) {
    const addresses = new Set(specs.map(spec => spec.address));
    for (const address of byAddress.keys()) check(addresses.has(address), 'Asset graph unknown asset: '+address);
    for (const address of addresses) check(byAddress.has(address), 'Asset graph missing asset: '+address);
  }
  const specByAddress = new Map(specs.map(spec => [spec.address, spec]));
  const visiting = new Set(), visited = new Set();
  const visit = address => {
    if (visited.has(address)) return;
    check(!visiting.has(address), 'Asset graph has a cyclic dependency: '+address);
    visiting.add(address);
    for (const dep of specByAddress.get(address).deps) {
      check(specByAddress.has(dep), 'Asset graph unknown dependency: '+dep);
      visit(dep);
    }
    visiting.delete(address);
    visited.add(address);
  };
  for (const spec of specs) visit(spec.address);
  const mainLimit = Number.isInteger(options.mainBytes) ? options.mainBytes : 4 * 1024 * 1024;
  const packageLimit = Number.isInteger(options.packageBytes) ? options.packageBytes : 4 * 1024 * 1024;
  const maxPackages = Number.isInteger(options.maxPackages) ? options.maxPackages : 4;
  const groups = new Map();
  for (const spec of specs) {
    const key = spec.kind + '\u0000' + spec.group;
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(spec);
  }
  const chunks = [];
  const groupKeys = [...groups.keys()].sort();
  for (const key of groupKeys) {
    const list = groups.get(key).sort((a, b) => a.address.localeCompare(b.address));
    const kind = list[0].kind, group = list[0].group;
    let chunk = {kind, group, size: 0, specs: []};
    for (const spec of list) {
      check(spec.size <= packageLimit, 'Asset package limit exceeded: '+spec.address);
      if (chunk.specs.length && chunk.size + spec.size > packageLimit) {
        chunks.push(chunk);
        chunk = {kind, group, size: 0, specs: []};
      }
      chunk.specs.push(spec);
      chunk.size += spec.size;
    }
    if (chunk.specs.length) chunks.push(chunk);
  }
  let mainUsed = 0;
  const bins = [];
  const bundleCounts = new Map();
  const assigned = [];
  for (const chunk of chunks) {
    let pkg;
    if (chunk.kind === 'remote' || chunk.kind === 'hot') pkg = 'remote';
    else if (chunk.kind === 'independent') pkg = 'indep';
    else if (chunk.kind === 'core' && mainUsed + chunk.size <= mainLimit) { pkg = 'main'; mainUsed += chunk.size; }
    else {
      check(mainUsed + chunk.size > mainLimit || chunk.kind !== 'core', 'Main package limit exceeded');
      let bin = bins.find(candidate => candidate.size + chunk.size <= packageLimit);
      if (!bin) {
        check(bins.length < maxPackages, 'Asset plan too many packages');
        bin = {name: 'pkg' + (bins.length + 1), size: 0};
        bins.push(bin);
      }
      bin.size += chunk.size;
      pkg = bin.name;
    }
    const base = (chunk.kind + '_' + chunk.group).replace(/[^A-Za-z0-9_.-]/g, '_').slice(0, 110);
    const count = (bundleCounts.get(base) || 0) + 1;
    bundleCounts.set(base, count);
    const name = count === 1 ? base : base + '_' + count;
    check(safeName(name), 'Invalid generated bundle name: '+name);
    assigned.push({chunk, pkg, bundle: name});
  }
  const bundleMap = new Map();
  for (const item of assigned) {
    bundleMap.set(item.bundle, {name: item.bundle, package: item.pkg, kind: item.chunk.kind === 'hot' ? 'remote' : item.chunk.kind,
      size: item.chunk.size, assets: item.chunk.specs.map(spec => spec.address), deps: []});
  }
  for (const spec of specs) {
    const bundle = assigned.find(item => item.chunk.specs.includes(spec)).bundle;
    spec.bundle = bundle;
    spec.package = bundleMap.get(bundle).package;
  }
  for (const item of assigned) {
    const deps = new Set();
    for (const spec of item.chunk.specs) {
      for (const dep of spec.deps) {
        const target = specByAddress.get(dep).bundle;
        if (target && target !== item.bundle) deps.add(target);
      }
    }
    bundleMap.get(item.bundle).deps = [...deps].sort();
  }
  const streamSpecs = specs.filter(spec => spec.kind === 'stream')
    .sort((a, b) => a.order - b.order || a.address.localeCompare(b.address));
  const streamOrder = streamSpecs.map(spec => spec.address);
  const streamIndex = new Map(streamOrder.map((address, index) => [address, index + 1]));
  const assets = [...specs].sort((a, b) => a.address.localeCompare(b.address)).map(spec => ({
    address: spec.address,
    bundle: spec.bundle,
    package: spec.package,
    kind: spec.kind === 'hot' ? 'remote' : spec.kind,
    size: spec.size,
    streamOrder: streamIndex.get(spec.address) || 0
  }));
  const bundles = [...bundleMap.values()].sort((a, b) => {
    const order = ['main','pkg','indep','remote'];
    const rank = name => name === 'main' ? 0 : name === 'indep' ? 2 : name === 'remote' ? 3 : 1;
    return rank(a.package) - rank(b.package) || a.name.localeCompare(b.name);
  }).map(bundle => ({...bundle, assets: [...bundle.assets].sort()}));
  const sum = pkg => assets.filter(asset => asset.package === pkg).reduce((total, asset) => total + asset.size, 0);
  const packageCount = new Set(assets.map(asset => asset.package)
    .filter(name => /^pkg[1-9][0-9]?$/.test(name) || name === 'indep')).size;
  check(packageCount <= maxPackages, 'Asset plan too many packages');
  const plan = {
    ok: true,
    format: 'blackengine.assetplan/1',
    mainBytes: sum('main') + (options.independent === true ? 0 : sum('indep')),
    localBytes: assets.filter(asset => asset.package !== 'remote').reduce((total, asset) => total + asset.size, 0),
    remoteBytes: sum('remote'),
    packages: packageCount,
    streamOrder,
    bundles,
    assets
  };
  parseAssetPlan(plan);
  return plan;
}

// Strict full-export admission only. placementFor remains usable for partial
// metadata views and assetsOnly keeps its intentional partial hot-update route.
export function validateExactExportPlan(planInput, entries, remoteKeys = new Set(), independent = false) {
  // Reparse actual plan data; do not trust a caller-provided parsed Map cache.
  const data = isObject(planInput) && planInput.assets instanceof Map && planInput.bundles instanceof Map
    ? planInput.plan : planInput;
  const parsed = parseAssetPlan(data);
  const validSize = size => Number.isSafeInteger(size) && size >= 0;
  const sum = (a, b) => {
    check(validSize(a) && validSize(b) && b <= Number.MAX_SAFE_INTEGER - a, 'Asset plan size overflow');
    return a + b;
  };
  check(typeof independent === 'boolean', 'Invalid asset plan independent export flag');
  const seen = new Set();
  const remoteSeen = new Set();
  let main = 0, local = 0, remote = 0;
  for (const entry of entries) {
    if (!entry.movable) continue;
    const address = addressForKey(entry.key);
    check(address && !seen.has(address), 'Asset plan duplicate/invalid movable resource: '+entry.key);
    check(parsed.assets.has(address), 'Asset plan missing movable resource: '+address);
    const asset = parsed.assets.get(address);
    check(Buffer.isBuffer(entry.data) && validSize(entry.data.length) && validSize(asset.size) && entry.data.length === asset.size,
      'Asset plan resource size mismatch: '+address);
    seen.add(address);
    const selectedRemote = remoteKeys.has(entry.key);
    check(selectedRemote === (asset.package === 'remote'), 'Asset plan package conflicts with remote config: '+address);
    if (selectedRemote) { remoteSeen.add(entry.key); remote = sum(remote, asset.size); }
    else {
      local = sum(local, asset.size);
      // Existing full-export main metadata folds indep into main only when
      // independent output is disabled, matching placementFor/JS builders.
      if (asset.package === 'main' || (!independent && asset.package === 'indep')) main = sum(main, asset.size);
    }
  }
  check(seen.size === parsed.assets.size, 'Asset plan contains non-exported movable resources');
  check(remoteSeen.size === remoteKeys.size && [...remoteKeys].every(key => remoteSeen.has(key)), 'Asset plan remote resource mismatch');
  const membership = new Set();
  for (const bundle of parsed.bundles.values()) {
    check(bundle.assets.length > 0 && validSize(bundle.size), 'Asset plan invalid bundle size/membership: '+bundle.name);
    let bytes = 0;
    for (const address of bundle.assets) {
      const asset = parsed.assets.get(address);
      check(asset && asset.bundle === bundle.name && asset.package === bundle.package && !membership.has(address),
        'Asset plan bundle membership mismatch: '+address);
      membership.add(address); bytes = sum(bytes, asset.size);
    }
    check(bytes === bundle.size, 'Asset plan bundle size mismatch: '+bundle.name);
  }
  check(membership.size === seen.size, 'Asset plan bundle membership incomplete');
  const plan = parsed.plan;
  check(validSize(plan.mainBytes) && validSize(plan.localBytes) && validSize(plan.remoteBytes) &&
    plan.mainBytes === main && plan.localBytes === local && plan.remoteBytes === remote, 'Asset plan aggregate size mismatch');
  // packages is historical schema metadata (Wang and JS count differently).
  // Byte counts here are exact movable source metadata, not archive/package size.
  return parsed;
}

// entries: [{key,path,movable,kind}]; all movable local entries must be assigned
// by the plan. remoteKeys is the set selected by remote configuration.
export function placementFor(planInput, entries, remoteKeys = new Set()) {
  const parsed = parseAssetPlan(planInput);
  const placement = {};
  const packages = new Set();
  const corePackages = new Set();
  const remoteExpected = new Set();
  for (const entry of entries) {
    const address = addressForKey(entry.key);
    if (!entry.movable) continue;
    check(address && parsed.assets.has(address), 'Asset plan missing movable resource: '+(address || entry.key));
    const asset = parsed.assets.get(address);
    if (remoteKeys.has(entry.key)) {
      check(asset.package === 'remote', 'Asset plan package conflicts with remote config: '+address);
      remoteExpected.add(entry.key);
      continue;
    }
    check(asset.package !== 'remote', 'Asset plan places resource in remote, but remote config does not include it: '+address);
    if (asset.package === 'main' || asset.package === 'indep') {
      placement[entry.key] = entry.path;
    } else if (/^pkg[1-9][0-9]?$/.test(asset.package)) {
      placement[entry.key] = asset.package + '/' + entry.path;
      packages.add(asset.package);
      if (entry.key === 'atlas' || entry.key === 'atlasBytes' || entry.key === 'gameplay') corePackages.add(asset.package);
    } else {
      throw Error('Unsupported asset plan package for local resource: '+asset.package);
    }
  }
  for (const key of remoteKeys) check(remoteExpected.has(key), 'Remote resource missing from asset plan: '+key);
  const packageNames = [...packages].sort((a, b) => Number(a.slice(3)) - Number(b.slice(3)));
  return {placement, packages: packageNames, corePackages: packageNames.filter(name => corePackages.has(name))};
}

export function wechatSubpackages(planInput) {
  const parsed = parseAssetPlan(planInput);
  const packages = new Set();
  let independent = false;
  for (const asset of parsed.plan.assets) {
    if (/^pkg[1-9][0-9]?$/.test(asset.package)) packages.add(asset.package);
    if (asset.package === 'indep') independent = true;
  }
  const result = [...packages].sort((a, b) => Number(a.slice(3)) - Number(b.slice(3)))
    .map(name => ({name, root: name + '/'}));
  if (independent) result.push({name: 'indep', root: 'indep/', independent: true});
  return result;
}

export function streamSchedule(planInput) {
  const parsed = parseAssetPlan(planInput);
  return parsed.stream.map(address => {
    const asset = parsed.assets.get(address);
    return {address, bundle: asset.bundle, package: asset.package, size: asset.size, order: asset.streamOrder};
  });
}