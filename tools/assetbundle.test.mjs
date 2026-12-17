import test from 'node:test';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {randomBytes} from 'node:crypto';
import {mkdtemp,mkdir,readFile,readdir,rm,writeFile,link,symlink} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const cli=fileURLToPath(new URL('./assetbundle.mjs',import.meta.url));

async function fixture(t) {
  const root=await mkdtemp(join(tmpdir(),'be-assetbundle-'));
  t.after(()=>rm(root,{recursive:true,force:true}));
  const key=randomBytes(32);
  await mkdir(join(root,'in'));
  await writeFile(join(root,'key'),key,{mode:0o600});
  function run(success,...args) {
    const {status,error,stdout,stderr}=spawnSync(process.execPath,[cli,...args],{
      cwd:root,windowsHide:true,encoding:'utf8',timeout:8000
    });
    assert.ifError(error);
    assert.equal(status,success?0:1,stderr);
    assert.equal(success?stderr:stdout,'');
    const json=(success?stdout:stderr).trim();
    assert(!json.includes('\n') && !json.includes(key.toString('hex')) && !json.includes(key.toString('base64')));
    const value=JSON.parse(json);
    assert.equal(value.ok,success);
    return value;
  }
  return {root,key,run};
}

test('opaque .wanglib, empty files, UTF-8 names and multi-block streams round-trip',async t=>{
  const {root,key,run}=await fixture(t);
  const opaque=Buffer.concat([randomBytes(256*1024),Buffer.alloc(512*1024+13,31)]);
  await mkdir(join(root,'in','音效'));
  await writeFile(join(root,'in','音效','binary file.wanglib'),opaque);
  await writeFile(join(root,'in','empty'),Buffer.alloc(0));
  await writeFile(join(root,'in','a.dat'),'aa');
  const pack=run(true,'pack','in','game.assetbundle','key');
  const bytes=await readFile(join(root,'game.assetbundle'));
  assert.equal(pack.files,3);
  assert.equal(pack.bytes,opaque.length+2);
  assert.equal(pack.stored,bytes.length);
  assert(pack.chunks>=4 && pack.compressed>0);
  const id='音效/binary file.wanglib';
  assert(!bytes.includes(id) && !bytes.includes(key) && !bytes.includes(opaque.subarray(0,32)));
  assert.deepEqual(run(true,'list','game.assetbundle','key').files,
    [{id:'a.dat',size:2},{id:'empty',size:0},{id,size:opaque.length}]);
  assert.deepEqual(run(true,'read','game.assetbundle',id,'out','key'),{ok:true,id,bytes:opaque.length});
  assert.deepEqual(await readFile(join(root,'out')),opaque);
  run(true,'read','game.assetbundle','empty','empty','key');
  assert.equal((await readFile(join(root,'empty'))).length,0);
  run(false,'pack','in','game.assetbundle','key');
  run(false,'read','game.assetbundle','empty','out','key');
  assert.deepEqual(await readFile(join(root,'out')),opaque);
  assert.deepEqual(await readFile(join(root,'game.assetbundle')),bytes);
});

test('failed authentication after a complete block never leaves partial plaintext',async t=>{
  const {root,run}=await fixture(t);
  await writeFile(join(root,'in','scene'),randomBytes(1024*1024));
  await writeFile(join(root,'other'),randomBytes(32));
  run(true,'pack','in','game.assetbundle','key');
  run(false,'list','game.assetbundle','other');
  run(false,'read','game.assetbundle','scene','out','other');
  run(false,'read','game.assetbundle','missing','out','key');
  const bundle=join(root,'game.assetbundle'),data=await readFile(bundle);
  data[700000]^=1;
  await writeFile(bundle,data);
  run(false,'read','game.assetbundle','scene','out','key');
  assert.deepEqual((await readdir(root)).sort(),['game.assetbundle','in','key','other']);
});

test('input containment, key length, hard links and nested directory links fail closed',async t=>{
  const {root,run}=await fixture(t);
  await writeFile(join(root,'in','private'),randomBytes(32));
  await writeFile(join(root,'short'),randomBytes(31));
  run(false,'pack','in','game.assetbundle','short');
  run(false,'pack','in','game.assetbundle','in/private');
  run(false,'pack','in','in/game.assetbundle','key');
  await link(join(root,'key'),join(root,'in','hardlink'));
  run(false,'pack','in','game.assetbundle','key');
  await rm(join(root,'in','hardlink'));
  await mkdir(join(root,'other'));
  await mkdir(join(root,'in','sub'));
  await symlink(join(root,'other'),join(root,'in','sub','nested'),'junction');
  run(false,'pack','in','game.assetbundle','key');
  assert.deepEqual((await readdir(root)).sort(),['in','key','other','short']);
  assert.deepEqual((await readdir(join(root,'in'))).sort(),['private','sub']);
});
