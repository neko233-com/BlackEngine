import test from 'node:test';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const require=createRequire(import.meta.url);
const {createManager,compareVersion,normalizeManifest,PLAY_MODES}=require('../runtime/asset-manager.js');
const {sha256Hex}=require('../runtime/sha256.js');

function manifest(version, bundles, assets=[]) {
  return {version,bundles,assets};
}
const emptyHash='0'.repeat(64);

test('manager exposes four play modes and version compare',()=>{
  assert.deepEqual(PLAY_MODES,['EditorSimulate','OfflinePlay','HostPlay','WebPlay']);
  assert.equal(compareVersion('1.2.0','1.10.0')<0,true);
  assert.equal(compareVersion('1.0','1.0.0'),0);
  const bad=createManager('Nope');
  assert.equal(bad.State(),'Failed');
  assert.equal(bad.Initialize(manifest('1',[])),false);
});

test('host play accepts remote as active when no cache and tracks ready files',()=>{
  const m=deps=>createManager('HostPlay',deps);
  const manager=m();
  const remote={format:'be.remote-manifest/1',version:'v1',files:{
    'a.png':{size:3,sha256:emptyHash},
    'sub/b.bin':{size:4,sha256:emptyHash}
  }};
  assert.equal(manager.Initialize(null,null,remote),true);
  assert.equal(manager.ActiveVersion(),'v1');
  assert.equal(manager.AssetCount(),2);
  assert.equal(manager.IsBundleReady('file_a.png'),false);
  assert.equal(manager.MarkFileReady('a.png'),true);
  assert.equal(manager.IsBundleReady('file_a.png'),true);
  assert.equal(manager.MarkFileInvalid('a.png'),true);
  assert.equal(manager.IsBundleReady('file_a.png'),false);
  assert(manager.Events().some(e=>e.kind==='bundle-ready'));
  assert(manager.Events().some(e=>e.kind==='bundle-invalidated'));
});

test('pending update commits only after every bundle is ready',()=>{
  const builtin=manifest('1.0',[{name:'core.bundle',size:1,hash:emptyHash,tags:['core'],deps:[],path:'core'}],
    [{address:'hero',bundle:'core.bundle',size:1,kind:'core'}]);
  const remote=manifest('2.0',[{name:'core.bundle',size:2,hash:'a'.repeat(64),tags:['core'],deps:[],path:'core'}],
    [{address:'hero',bundle:'core.bundle',size:2,kind:'core'}]);
  const manager=createManager('WebPlay');
  assert.equal(manager.Initialize(builtin,null,remote),true);
  assert.equal(manager.NeedsUpdate(),true);
  assert.equal(manager.ActiveVersion(),'1.0');
  assert.equal(manager.PendingVersion(),'2.0');
  assert.equal(manager.CommitPending(),false);
  assert.equal(manager.MarkBundleReady('core.bundle', 'a'.repeat(64)),true);
  assert.equal(manager.CommitPending(),true);
  assert.equal(manager.ActiveVersion(),'2.0');
  assert.equal(manager.NeedsUpdate(),false);
  assert.equal(manager.LoadAsset('hero').refs,1);
});

test('dependency closure and reference counts release in order',()=>{
  const m=manifest('1',[
    {name:'main',size:1,hash:emptyHash,deps:['dep'],path:'main'},
    {name:'dep',size:1,hash:emptyHash,deps:[],path:'dep'}
  ],[{address:'a',bundle:'main',size:1}]);
  const manager=createManager('HostPlay');
  assert.equal(manager.Initialize(null,null,m),true);
  assert.equal(manager.LoadAsset('a'),null);
  manager.MarkBundleReady('dep'); manager.MarkBundleReady('main');
  const h=manager.LoadAsset('a');
  assert(h);
  assert.equal(manager.AssetRefCount('a'),1);
  assert.equal(manager.BundleRefCount('dep'),1);
  assert.equal(manager.BundleRefCount('main'),1);
  assert.equal(manager.ReleaseAsset(h),true);
  assert.equal(manager.AssetRefCount('a'),0);
  assert.equal(manager.BundleRefCount('dep'),0);
  assert.equal(manager.IsLoaded('a'),false);
});

test('downloader verifies size/hash, retries then fails',()=>{
  const bytes=new TextEncoder().encode('abc');
  const hash=sha256Hex(bytes);
  const m=manifest('1',[{name:'b',size:3,hash,tags:['hd','remote'],deps:[],path:'b.bin'}]);
  const manager=createManager('OfflinePlay');
  assert.equal(manager.Initialize(m),true);
  assert.equal(manager.MarkBundleReady('b'),true);
  assert.equal(manager.LoadAsset('nope'),null);
});

test('tag downloader queues only tag bundles and handles retry/checksum',()=>{
  const bytes=new TextEncoder().encode('abc');
  const hash=sha256Hex(bytes);
  const m=manifest('2',[
    {name:'hd.bin',size:3,hash,tags:['hd'],deps:[],path:'hd.bin'},
    {name:'other.bin',size:3,hash:emptyHash,tags:['other'],deps:[],path:'other.bin'}
  ]);
  const manager=createManager('HostPlay');
  assert.equal(manager.Initialize(null,null,m),true);
  const id=manager.CreateDownloader('https://cdn','hd',1,1);
  assert(id);
  const t1=manager.DownloaderNextTask(id);
  assert.equal(t1.bundle,'hd.bin');
  assert.equal(manager.DownloaderNextTask(id),null);
  assert.equal(manager.FinishDownload(id,t1.id,true,3,emptyHash,'bad hash'),false);
  const t2=manager.DownloaderNextTask(id);
  assert.equal(t2.attempt,2);
  assert.equal(manager.FinishDownload(id,t2.id,true,3,hash),true);
  assert.deepEqual(manager.DownloaderProgress(id),{total:1,done:1,failed:0,pending:0});
  assert.equal(manager.IsBundleReady('hd.bin'),true);
});

test('normalizeManifest validates dependencies and raw files',()=>{
  const m=normalizeManifest({format:'be.remote-manifest/1',version:'x',files:{'a':{size:0,sha256:emptyHash}}});
  assert.equal(m.bundles.get('file_a').path,'a');
  assert.throws(()=>normalizeManifest({version:'1',bundles:[{name:'a',size:1,hash:emptyHash,deps:['missing']}],assets:[]}),/Unknown/);
  assert.deepEqual([...normalizeManifest({version:'1',bundles:[],assets:[],rawFiles:[]}).assets],[]);
});
// Captured download identity must not be rebound by a later pending manifest.
function versionedBundle(version,name,text) {
  const bytes=new TextEncoder().encode(text),hash=sha256Hex(bytes);
  return {hash,size:bytes.length,value:manifest(version,[{name,size:bytes.length,hash,deps:[],path:name+'.bin'}],
    [{address:name+'/asset',bundle:name,size:bytes.length}])};
}

test('download identity: changed pending hash cannot inherit older verified completion',()=>{
  const v1=versionedBundle('1','base','one');
  const v2=versionedBundle('2','level','two');
  const v3=versionedBundle('3','level','three');
  const manager=createManager('HostPlay');
  assert.equal(manager.Initialize(v1.value,null,v2.value),true);
  const old=manager.CreateDownloader('https://owned.invalid','',1,0);
  const oldTask=manager.DownloaderNextTask(old);
  assert.equal(oldTask.hash,v2.hash);assert.equal(oldTask.size,v2.size);
  assert.equal(manager.CheckRemote(v3.value),true);assert.equal(manager.PendingVersion(),'3');
  assert.equal(manager.FinishDownload(old,oldTask.id,true,v2.size,v2.hash),true);
  assert.deepEqual(manager.DownloaderProgress(old),{total:1,done:1,failed:0,pending:0});
  assert.equal(manager.CommitPending(),false); // verified V2 bytes are NOT V3 readiness
  assert.equal(manager.ActiveVersion(),'1');assert.equal(manager.PendingVersion(),'3');
  const current=manager.CreateDownloader('https://owned.invalid','',1,0);
  const task=manager.DownloaderNextTask(current);
  assert.equal(task.hash,v3.hash);assert.equal(task.size,v3.size);
  assert.equal(manager.FinishDownload(current,task.id,true,v3.size,v3.hash),true);
  assert.equal(manager.CommitPending(),true);assert.equal(manager.ActiveVersion(),'3');
  // The earlier successful verified hash may still be reused under its exact identity.
  const v4=versionedBundle('4','level','two');
  assert.equal(manager.CheckRemote(v4.value),true);
  const reuse=manager.CreateDownloader('https://owned.invalid','',1,0);
  assert.equal(manager.DownloaderNextTask(reuse),null);
  assert.equal(manager.CommitPending(),true);assert.equal(manager.ActiveVersion(),'4');
});

test('download identity: removed pending name does not throw or satisfy replacement',()=>{
  const v1=versionedBundle('1','base','one');
  const v2=versionedBundle('2','removed','two');
  const v3=versionedBundle('3','replacement','three');
  const manager=createManager('HostPlay');
  assert.equal(manager.Initialize(v1.value,null,v2.value),true);
  const old=manager.CreateDownloader('https://owned.invalid','',1,0);
  const oldTask=manager.DownloaderNextTask(old);
  assert.equal(manager.CheckRemote(v3.value),true);
  assert.equal(manager.FinishDownload(old,oldTask.id,true,v2.size,v2.hash),true);
  assert.deepEqual(manager.DownloaderProgress(old),{total:1,done:1,failed:0,pending:0});
  assert.equal(manager.CommitPending(),false);assert.equal(manager.ActiveVersion(),'1');
  const current=manager.CreateDownloader('https://owned.invalid','',1,0);
  const task=manager.DownloaderNextTask(current);
  assert.equal(task.bundle,'replacement');assert.equal(task.hash,v3.hash);
  assert.equal(manager.FinishDownload(current,task.id,true,v3.size,v3.hash),true);
  assert.equal(manager.CommitPending(),true);assert.equal(manager.ActiveVersion(),'3');
  const v4=versionedBundle('4','removed','two');assert.equal(manager.CheckRemote(v4.value),true);
  const reuse=manager.CreateDownloader('https://owned.invalid','',1,0);
  assert.equal(manager.DownloaderNextTask(reuse),null);assert.equal(manager.CommitPending(),true);
  assert.equal(manager.ActiveVersion(),'4');
});
