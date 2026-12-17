// Offline only. PCM is ready to submit on the device; no runtime WAV decoder.
import { lstatSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

function requireThat(ok, msg) { if (!ok) throw Error(msg); }
const integer = (n, lo, hi) => Number.isInteger(n) && n >= lo && n <= hi;
function fields(obj, names) {
  requireThat(obj && typeof obj === 'object' && !Array.isArray(obj) &&
    Object.keys(obj).every(k => names.includes(k)), 'Invalid audio fields');
}
function read(file, limit) {
  const st = lstatSync(file);
  requireThat(st.isFile() && st.size <= limit, 'Oversized or non-file input');
  const b = readFileSync(file);
  requireThat(b.length === st.size, 'Input changed during import');
  return b;
}
function wav(file) {
  const b = read(file, 2097152);
  const tag = i => b.toString('latin1', i, i+4);
  requireThat(tag(0) === 'RIFF' && tag(8) === 'WAVE' && b.readUInt32LE(4) === b.length-8, 'Invalid RIFF');
  let channels, pcm;
  for (let i=12; i<b.length;) {
    const size = b.readUInt32LE(i+4), start = i+8, end = start+size;
    requireThat(end+(size&1) <= b.length, 'Truncated WAV chunk');
    if (tag(i) === 'fmt ') {
      requireThat(!channels && (size === 16 || (size === 18 && !b.readUInt16LE(start+16))), 'Invalid WAV format');
      channels = b.readUInt16LE(start+2);
      requireThat((channels === 1 || channels === 2) && b.readUInt16LE(start) === 1 &&
        b.readUInt32LE(start+4) === 48000 && b.readUInt32LE(start+8) === 96000*channels &&
        b.readUInt16LE(start+12) === channels*2 && b.readUInt16LE(start+14) === 16, 'Expected 48 kHz mono/stereo PCM16 WAV');
    } else if (tag(i) === 'data') {
      requireThat(!pcm && channels && integer(size/(2*channels), 1, 480000), 'Invalid WAV data');
      pcm = b.subarray(start, end);
    }
    i = end+(size&1);
  }
  requireThat(pcm, 'Missing WAV data');
  if (channels === 2) return pcm;
  const stereo = Buffer.alloc(pcm.length*2);
  for (let i=0; i<pcm.length; i+=2) {
    const v = pcm.readInt16LE(i);
    stereo.writeInt16LE(v, 2*i);
    stereo.writeInt16LE(v, 2*i+2);
  }
  return stereo;
}
function synth(tones) {
  requireThat(Array.isArray(tones) && integer(tones.length,1,128), 'Invalid tones');
  let frames = 0;
  for (const t of tones) {
    requireThat(Array.isArray(t) && t.length === 3 && integer(t[0],20,20000) &&
      integer(t[1],1,10000) && integer(t[2],0,32767), 'Expected [Hz, ms, amplitude]');
    frames += t[1]*48;
  }
  requireThat(frames <= 480000, 'Cue exceeds 10 seconds');
  const pcm = Buffer.alloc(frames*4);
  let p = 0;
  for (const [hz, ms, gain] of tones) {
    const n = ms*48;
    for (let i=0; i<n; i++, p+=4) {
      const env = Math.min(1, i/192, (n-1-i)/288);
      const v = Math.round(gain*env*Math.sin(2*Math.PI*hz*i/48000));
      pcm.writeInt16LE(v,p);
      pcm.writeInt16LE(v,p+2);
    }
  }
  return pcm;
}
function words(...values) {
  const b = Buffer.alloc(4*values.length);
  values.forEach((v,i) => b.writeUInt32LE(v,4*i));
  return b;
}
export function cook(file, dependencies = new Set()) {
  dependencies.add(resolve(file));
  const direct = /\.wav$/i.test(file);
  const doc = direct ? {format:'be.audio/1', clips:[{id:1}]} :
    JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(read(file,131072)));
  fields(doc,['format','clips']);
  const clips = doc.clips;
  requireThat(doc.format === 'be.audio/1' && Array.isArray(clips) && integer(clips.length,1,64), 'Invalid audio bank');
  const parts = [Buffer.from('BAK1'), words(48000,clips.length)];
  let bytes = 12, last = 0;
  for (const c of clips) {
    fields(c,['id','name','tones','wav']);
    requireThat(integer(c.id,last+1,65535) && (last || c.id === 1), 'Cue ids must increase from 1');
    requireThat(c.name === undefined || (typeof c.name === 'string' && c.name.length <= 64), 'Invalid cue name');
    last = c.id;
    let pcm;
    if (direct) pcm = wav(file);
    else if (Object.hasOwn(c,'wav')) {
      requireThat(!Object.hasOwn(c,'tones') && typeof c.wav === 'string', 'Expected exactly one audio source');
      const components = c.wav.split('/');
      let path = dirname(file);
      for (const component of components) {
        requireThat(/^[\p{L}\p{N}_-][\p{L}\p{N}_. -]*$/u.test(component) && !/[. ]$/.test(component), 'Invalid WAV path');
        path = join(path, component);
        requireThat(!lstatSync(path).isSymbolicLink(), 'No WAV links');
      }
      requireThat(/\.wav$/i.test(path), 'Expected .wav');
      dependencies.add(resolve(path));
      pcm = wav(path);
    } else pcm = synth(c.tones);
    bytes += 8+pcm.length;
    requireThat(bytes <= 6291456, 'Bank exceeds 6 MiB');
    parts.push(words(c.id,pcm.length/4),pcm);
  }
  return Buffer.concat(parts,bytes);
}
if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  const [, , input, output] = process.argv;
  const dependencies = new Set();
  writeFileSync(output,cook(input, dependencies),{flag:'wx'});
  dependencies.delete(resolve(input));
  console.log(JSON.stringify([...dependencies]));
}
