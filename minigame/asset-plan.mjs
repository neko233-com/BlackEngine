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