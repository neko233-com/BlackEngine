// Offline measurements only: never launch a game or trust a producer's "passed".
import { createHash } from 'node:crypto';
import { lstatSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { readFramePixels } from './texture-import.mjs';

function check(condition, reason) {
  if (!condition) throw new Error(reason);
}
function bytes(file, limit) {
  const stat = lstatSync(file);
  check(stat.isFile() && stat.nlink === 1 && stat.size > 0 && stat.size <= limit, 'Expected bounded regular file: ' + file);
  const data = readFileSync(file);
  check(data.length === stat.size, 'File changed: ' + file);
  return data;
}
const sha = data => createHash('sha256').update(data).digest('hex');
const digest = value => typeof value === 'string' && /^[a-fA-F0-9]{64}$/.test(value);
const numeric = n => Number.isFinite(n) && n > 0;
const int = n => Number.isSafeInteger(n) && n > 0;
const round = n => Number(n.toFixed(5));
const text = s => typeof s === 'string' && s.trim().length > 0 && s.length <= 512 && !/[\x00-\x1f]/.test(s);
const producers = {
  windows: ['compilerSha256', 'stateChanges'],
  android: ['compiledBySha256', 'movingFrames'],
  web: ['wangSha256', 'moved']
};

function evidence(dir, r) {
  check(typeof r.evidence === 'string' && /^[\w-]{1,96}\.png$/.test(r.evidence), 'Expected sibling capture PNG');
  const encoded = bytes(join(dir, r.evidence), 80 * 1024 * 1024);
  const pixels = readFramePixels(encoded, r.width, r.height);
  const colors = new Set();
  for (let i = 0; i < pixels.length && colors.size < 6; i += 4) {
    if (pixels[i+3]) colors.add(pixels.readUIntLE(i, 3));
  }
  check(colors.size >= 6, 'Blank or insufficiently varied game capture');
  return sha(pixels);
}

export function analyze(files, { hz = 60, maxP95, maxGrowthMiB, maxLongFrames, matrix = false } = {}) {
  check(numeric(hz) && hz <= 1000, 'Invalid target Hz');
  check(maxP95 === undefined || numeric(maxP95), 'Invalid p95 limit');
  check(maxGrowthMiB === undefined || (Number.isFinite(maxGrowthMiB) && maxGrowthMiB >= 0), 'Invalid memory limit');
  check(maxLongFrames === undefined || (Number.isSafeInteger(maxLongFrames) && maxLongFrames >= 0), 'Invalid long-frame limit');
  check(files.length > 0 && files.length <= 24, 'Supply 1..24 report paths');
  const results = [], seen = new Set(), compilers = new Set(), images = new Set();
  for (const file of files) {
    try {
      const raw = bytes(file, 32 * 1024 * 1024);
      const r = JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(raw));
      check(r?.format === 'be.frame/1' && typeof r.platform === 'string' && Object.hasOwn(producers,r.platform)
        && ['demo2d','demo3d'].includes(r.template), 'Invalid report profile');
      const {platform,template,applicationId,renderer,width,height,warmup,frames,durationMs,timing,samplesMs,memoryKind,memoryBytes} = r;
      check(typeof applicationId === 'string' && applicationId.length <= 96 &&
        /^[a-z][a-z0-9]{0,31}(?:\.[a-z][a-z0-9]{0,31}){2,}$/.test(applicationId), 'Invalid game ID');
      check(text(timing) && text(memoryKind) && text(renderer) &&
        !/swiftshader|llvmpipe|software rasterizer|microsoft basic render/i.test(renderer), 'Missing measurement label or software renderer');
      check(int(width) && int(height) && int(warmup) && int(frames) && frames >= 1000 && frames <= 1000000, 'Invalid frame metadata');
      check(Array.isArray(samplesMs) && samplesMs.length === frames && samplesMs.every(numeric), 'Invalid samples');
      const sum = samplesMs.reduce((a,b)=>a+b,0);
      check(numeric(durationMs) && durationMs <= 86400000 && Math.abs(sum-durationMs) <= Math.max(1, durationMs * .01), 'Duration mismatch');
      check(Array.isArray(memoryBytes) && memoryBytes.length >= 3 && memoryBytes.length <= frames+1 &&
        memoryBytes.every(int), 'Invalid memory readings');
      const [hashKey, movementKey] = producers[platform];
      const compiler = r[hashKey], changed = r[movementKey];
      if (matrix) {
        check(digest(compiler), 'Missing compiler identity');
        check(int(changed) && changed <= frames && changed >= frames * .05 && int(r.resets) && r.resets < frames, 'Missing sustained gameplay');
        if (platform === 'android') {
          check(digest(r.installedSha256) && digest(r.apkSha256) &&
            r.installedSha256.toLowerCase() === r.apkSha256.toLowerCase(), 'Installed APK mismatch');
        }
        const key = platform + '/' + template;
        check(!seen.has(key), 'Duplicate profile: ' + key);
        seen.add(key);
        compilers.add(compiler.toLowerCase());
      }
      const image = evidence(dirname(file),r);
      if (matrix) {
        check(!images.has(image), 'Duplicate rendered evidence');
        images.add(image);
      }
      let worstSample=0, overBudget=0, overDouble=0, streak=0, longestDoubleRun=0;
      for (let i=0; i<frames; i++) {
        if (samplesMs[i] > samplesMs[worstSample]) worstSample=i;
        if (samplesMs[i] > 1000/hz) overBudget++;
        if (samplesMs[i] > 2000/hz) {
          overDouble++;
          longestDoubleRun=Math.max(longestDoubleRun, ++streak);
        } else streak=0;
      }
      samplesMs.sort((a,b)=>a-b);
      const percentile = p => samplesMs[Math.ceil(p*frames/100)-1];
      const first = memoryBytes[0], last = memoryBytes.at(-1);
      const peak = memoryBytes.reduce((a,b)=>Math.max(a,b));
      const reasons = [];
      if (maxP95 !== undefined && percentile(95) > maxP95) reasons.push('p95');
      if (maxLongFrames !== undefined && overDouble > maxLongFrames) reasons.push('longFrames');
      if (maxGrowthMiB !== undefined && last-first > maxGrowthMiB*1048576) reasons.push('memoryGrowth');
      results.push({
        file, platform, template, applicationId, renderer, width, height, warmup, frames, durationMs, timing,
        averageMs:round(sum/frames), p50Ms:percentile(50), p95Ms:percentile(95), p99Ms:percentile(99),
        maxMs:samplesMs.at(-1), worstSample, overBudget, overDouble, longestDoubleRun,
        memoryKind, firstBytes:first, lastBytes:last, peakSampleBytes:peak, growthBytes:last-first,
        reportSha256:sha(raw), rgbaSha256:image, compilerSha256:digest(compiler)?compiler.toLowerCase():undefined, reasons
      });
    } catch (error) {
      throw new Error(file + ': ' + error.message);
    }
  }
  if (matrix) {
    check(seen.size === 6, 'Need both games on Windows, Android and Web');
    check(compilers.size === 1, 'Mixed compiler versions');
  }
  return {format:'be.frame-summary/1', hz, maxP95, maxGrowthMiB, maxLongFrames, matrix,
    status:results.some(x=>x.reasons.length)?'over-budget':
      (maxP95 === undefined && maxGrowthMiB === undefined && maxLongFrames === undefined?'measured':'within-budget'), results};
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    const opts = {}, files = [];
    const keys = {'--hz':'hz','--max-p95-ms':'maxP95','--max-growth-mib':'maxGrowthMiB','--max-long-frames':'maxLongFrames'};
    for (let i=2; i<process.argv.length; i++) {
      const token = process.argv[i];
      if (token === '--matrix') opts.matrix = true;
      else if (Object.hasOwn(keys,token)) {
        const arg = process.argv[++i];
        check(arg?.trim(), 'Missing ' + token);
        opts[keys[token]] = Number(arg);
      } else {
        check(!token.startsWith('-'), 'Unknown option: ' + token);
        files.push(token);
      }
    }
    const report = analyze(files,opts);
    console.log(JSON.stringify(report));
    if (report.status === 'over-budget') process.exitCode = 2;
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
