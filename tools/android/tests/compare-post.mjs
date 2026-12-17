// Raw GLES readbacks, not Android screenshots (the latter include the native controls).
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {crc32, deflateSync} from 'node:zlib';
import {comparePost} from '../../../web/post-reference.mjs';

const [root, width, height] = process.argv.slice(2);
const w = Number(width), h = Number(height), bytes = 4*w*h;
assert(Number.isInteger(w) && Number.isInteger(h) && w > 0 && h > 0 && bytes <= 32*1024*1024);
const read = (mode, name) => readFileSync(join(root, mode, name));
const settings = JSON.parse(read('on', 'post.json'));
assert.equal(settings.enabled, true);
assert.deepEqual(JSON.parse(read('off', 'post.json')), {...settings, enabled:false});
const hash = data => createHash('sha256').update(data).digest('hex');

// Flip rows only for the evidence PNG; the CPU reference is symmetric in Y.
function png(name, rgba) {
  const chunk = (type, data) => {
    const out = Buffer.alloc(12+data.length);
    out.writeUInt32BE(data.length);
    out.write(type, 4);
    data.copy(out, 8);
    out.writeUInt32BE(crc32(out.subarray(4,-4)), out.length-4);
    return out;
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(w);
  header.writeUInt32BE(h, 4);
  header[8] = 8; header[9] = 6;
  const rows = Buffer.alloc((4*w+1)*h);
  for (let y=0; y<h; y++) rgba.copy(rows, (4*w+1)*(h-1-y)+1, 4*w*y, 4*w*(y+1));
  writeFileSync(join(root, name), Buffer.concat([
    Buffer.from('89504e470d0a1a0a','hex'), chunk('IHDR', header),
    chunk('IDAT', deflateSync(rows)), chunk('IEND', Buffer.alloc(0))
  ]));
}

const frames = [8,24].map(frame => {
  const capture = mode => {
    const raw = read(mode, 'post-'+frame+'.rgba');
    assert.equal(raw.length, 3*bytes, mode+' readback size');
    return [0,1,2].map(i => raw.subarray(i*bytes, (i+1)*bytes));
  };
  const [scene, src, dst] = capture('on');
  for (const mode of ['missing','off']) {
    const [main, composed, final] = capture(mode);
    assert(main.equals(scene), mode+' scene changed at frame '+frame);
    assert(composed.equals(src), mode+' particle composition changed at frame '+frame);
    assert(final.equals(src), mode+' post was not a byte-for-byte bypass at frame '+frame);
  }
  let particlePixels = 0, gradedParticlePixels = 0;
  for (let i=0; i<bytes; i+=4) {
    if (src[i+3] !== dst[i+3]) throw Error('Post changed alpha at pixel '+i/4);
    if (scene[i] === src[i] && scene[i+1] === src[i+1] && scene[i+2] === src[i+2]) continue;
    particlePixels++;
    if (Math.max(...[0,1,2].map(c => Math.abs(src[i+c]-dst[i+c]))) > 4) gradedParticlePixels++;
  }
  assert(particlePixels >= 2 && particlePixels < w*h/4 && gradedParticlePixels >= 2,
         'Missing or implausible visible particle contribution');
  png('before-'+frame+'.png', src);
  png('after-'+frame+'.png', dst);
  const metrics = comparePost(src, dst, w, h, settings);
  assert(metrics.brightPixels > 0 && metrics.brightPixels < w*h && metrics.changedOver4 > w*h/4,
         'Insufficient coverage of highlights or post grading');
  return {frame, scene:hash(scene), before:hash(src), after:hash(dst), particlePixels,
          gradedParticlePixels, ...metrics};
});
assert.notEqual(frames[0].before, frames[1].before, 'Static input readback');
assert.notEqual(frames[0].after, frames[1].after, 'Static output readback');
console.log(JSON.stringify(frames));
