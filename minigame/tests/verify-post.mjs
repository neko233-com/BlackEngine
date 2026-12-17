// Run only on the fresh disposable exports in tools/test-mini-game.ps1.
// Actual GPU commands, synthetic platform callbacks. Never claims phone support.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {resolve,dirname,join} from 'node:path';
import {createHash} from 'node:crypto';
import {inspect} from '../package.mjs';
import {comparePost} from '../../web/post-reference.mjs';
import {verifyWebGPU} from './gpu-replay.mjs';

if (process.argv.length!==3) throw Error('Usage: node minigame/tests/verify-post.mjs <results.json>');
const file=resolve(process.argv[2]);
const report=JSON.parse(readFileSync(file,'utf8'));

async function capture(group,platform,enabled) {
  assert.equal(group.expected.target,platform);
  const info=inspect(group.output,platform);
  assert.equal(info.sha256,group.sha256);
  assert.equal(info.localOnly,true);
  assert.deepEqual(info.post,group.post);
  assert.equal(!!info.post?.enabled,enabled);
  return verifyWebGPU(name=>{
    assert(/^(?:game(?:play)?\.js|runtime\.js|webgpu\.js|webgl2\.js|post\.js|assets\/sprites\.(?:png|bin))$/.test(name));
    return readFileSync(join(group.output,name));
  },group.expected,{capture:true});
}

function picture(frame) {
  const {width,height,viewport:{left,top,vw,vh}}=frame;
  const bytes=Buffer.from(frame.rgba,'base64');
  assert.equal(bytes.length,4*width*height);
  assert.equal(createHash('sha256').update(bytes).digest('hex'),frame.hash);
  assert(left>=0 && top>=0 && vw>0 && vh>0 && left+vw<=width && top+vh<=height);
  assert(vw*vh<width*height,'Expected letterboxed test surface');
  // gpu-replay validates all outside pixels separately, on both atlas paths.
  const packed=Buffer.alloc(4*vw*vh);
  for (let y=0;y<vh;y++) {
    const start=((top+y)*width+left)*4;
    bytes.copy(packed,y*vw*4,start,start+vw*4);
  }
  return packed;
}

const summary={};
for (const platform of ['wechat','douyin']) {
  const base=report[platform], enabled=report[platform+'Post'];
  const before=await capture(base,platform,false);
  const after=await capture(enabled,platform,true);
  assert.deepEqual(after.adapter,before.adapter);
  assert.equal(after.format,before.format);
  assert.deepEqual(after.frames.map(f=>f.stage),['initial','drag','resume','reset','resize']);
  const frames=after.frames.map((frame,i)=>{
    const prev=before.frames[i];
    for (const key of ['stage','width','height','viewport','ticks','buttons','x','sprites'])
      assert.deepEqual(frame[key],prev[key],key);
    const {vw,vh}=frame.viewport;
    const a=picture(prev), b=picture(frame);
    for (let k=3;k<a.length;k+=4) if (a[k]!==b[k]) throw Error('Alpha changed');
    const metrics=comparePost(a,b,vw,vh,enabled.post);
    assert(metrics.brightPixels>0 && metrics.changedOver4>metrics.pixels/10,'Expected visible highlights and grading');
    return {stage:frame.stage,viewport:frame.viewport,before:prev.hash,after:frame.hash,...metrics};
  });
  summary[platform]={browser:after.browser,adapter:after.adapter,format:after.format,frames};
  console.log(platform,frames.map(f=>f.stage+': '+f.pixels+' px, max '+f.maxChannel).join('; '));
}
writeFileSync(join(dirname(file),'post-gpu.json'),JSON.stringify(summary,null,2)+'\n');
