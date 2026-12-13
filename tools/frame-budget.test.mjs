import assert from 'node:assert/strict';
import test from 'node:test';
import { mkdtempSync, writeFileSync, readFileSync, readdirSync, unlinkSync, rmdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { crc32, deflateSync } from 'node:zlib';
import { analyze } from './frame-budget.mjs';
import { fromPng } from './texture-import.mjs';

function png(width, index, blank=false) {
  const chunk = (type, bytes) => {
    const buf = Buffer.alloc(12 + bytes.length);
    buf.writeUInt32BE(bytes.length);
    buf.write(type,4);
    bytes.copy(buf,8);
    buf.writeUInt32BE(crc32(buf.subarray(4,8+bytes.length)),8+bytes.length);
    return buf;
  };
  const ihdr = Buffer.from([0,0,0,0, 0,0,0,1, 8,2,0,0,0]);
  ihdr.writeUInt32BE(width);
  const row = Buffer.alloc(width*3+1);
  if (!blank) for (let x=0; x<width; ++x) row[1+x*3] = (index+x)%256;
  return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',ihdr),
    chunk('IDAT',deflateSync(row)),chunk('IEND',Buffer.alloc(0))]);
}

function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(),'be-frames-'));
  t.after(()=>{
    for (const name of readdirSync(dir)) unlinkSync(join(dir,name));
    rmdirSync(dir);
  });
  function put(i, edit={}) {
    const file=join(dir,i+'.json'), evidence=i+'.png';
    const platform=['windows','android','web'][i>>1];
    const hash='a'.repeat(64);
    const row={format:'be.frame/1',platform,template:i%2?'demo3d':'demo2d',applicationId:'org.example.game',
      width:2560,height:1,renderer:'unit fixture',warmup:120,frames:1000,durationMs:1150,timing:'frame interval',
      samplesMs:[...Array(50).fill(4),...Array(950).fill(1)],memoryKind:'test',memoryBytes:[1024,4096,2048],
      evidence,stateChanges:500,movingFrames:500,moved:500,resets:3,compilerSha256:hash,compiledBySha256:hash,
      wangSha256:hash,installedSha256:hash,apkSha256:hash,passed:true,p95Ms:42,...edit};
    writeFileSync(join(dir,evidence),png(2560,i));
    writeFileSync(file, JSON.stringify(row));
    return file;
  }
  return {put,dir};
}

test('nearest rank, strict budget comparison, sample order, CLI exit codes', t=>{
  const {put}=fixture(t), file=put(0);
  const data=analyze([file],{hz:1000});
  const row=data.results[0];
  assert.equal(data.status,'measured');
  assert.equal(row.p95Ms,1);
  assert.equal(row.p99Ms,4);
  assert.equal(row.overBudget,50);
  assert.equal(row.overDouble,50);
  assert.equal(row.worstSample,0);
  assert.equal(row.longestDoubleRun,50);
  assert.equal(analyze([file],{hz:1000,maxLongFrames:50}).status,'within-budget');
  assert.equal(analyze([file],{hz:1000,maxLongFrames:49}).status,'over-budget');
  assert.throws(()=>analyze([file],{maxLongFrames:-1}));
  assert.equal(row.growthBytes,1024);
  assert.equal(row.peakSampleBytes,4096);
  assert.equal(analyze([file],{maxP95:1}).status,'within-budget');
  const fail=analyze([file],{maxP95:0.5,maxGrowthMiB:0});
  assert.deepEqual(fail.results[0].reasons,['p95','memoryGrowth']);
  const cli=fileURLToPath(new URL('./frame-budget.mjs',import.meta.url));
  for (const [arg,code] of [['1',0],['0.9',2],['NaN',1],['0',1]]) {
    assert.equal(spawnSync(process.execPath,[cli,'--max-p95-ms',arg,file]).status,code);
  }
});

test('reject malformed reports, implausible timings, bad images and path escapes',t=>{
  const {put,dir}=fixture(t);
  for(const edit of [
    {format:'be.frame/0'}, {renderer:'SwiftShader'}, {applicationId:'../../x'}, {width:1024},
    {frames:999}, {warmup:-2}, {durationMs:200}, {samplesMs:[1]}, {samplesMs:Array(1000).fill(null)},
    {samplesMs:Array(1000).fill('1')}, {samplesMs:Array(1000).fill(-1)}, {memoryBytes:[1,2]},
    {memoryBytes:[1,0,2]}, {timing:''}, {evidence:'../0.png'}, {evidence:'bad.png'}
  ]) assert.throws(()=>analyze([put(0,edit)]));
  const file=put(0), capture=join(dir,'0.png');
  const data=readFileSync(capture);
  assert.throws(()=>fromPng(data),/2048/); // never relax BTX import limits
  data[32]^=1;
  writeFileSync(capture,data);
  assert.throws(()=>analyze([file]),/CRC/);
  writeFileSync(capture,png(2560,0,true));
  assert.throws(()=>analyze([file]),/Blank/);
});

test('matrix requires matched tools, both game profiles, unique captures and actual movement',t=>{
  const {dir,put}=fixture(t);
  const files=Array.from({length:6},(_,i)=>put(i));
  const matrix=()=>analyze(files,{matrix:true});
  assert.equal(matrix().results.length,6);
  assert.throws(()=>analyze(files.slice(1),{matrix:true}),/both games/);
  assert.throws(()=>analyze([...files,files[0]],{matrix:true}),/Duplicate profile/);
  put(5,{wangSha256:'b'.repeat(64)});
  assert.throws(matrix,/Mixed compiler/);
  put(5,{moved:1});
  assert.throws(matrix,/gameplay/);
  put(5);
  put(2,{installedSha256:'c'.repeat(64)});
  assert.throws(matrix,/APK/);
  put(2);
  writeFileSync(join(dir,'5.png'),readFileSync(join(dir,'4.png')));
  assert.throws(matrix,/Duplicate rendered/);
});
