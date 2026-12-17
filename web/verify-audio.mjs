import assert from "node:assert/strict";
import {writeFile} from "node:fs/promises";
import {join} from "node:path";

// Browser test only. Insert a zero-gain node before the test page's destination.
// Measure PCM upstream of that node; never change browser or system volume.
export function installAudioProbe() {
  const log = globalThis.audioProbe = {voices:[], contexts:[], reject:false};
  globalThis.AudioContext = new Proxy(AudioContext, {
    construct(type,args) {
      if (log.reject) throw Error("test device unavailable");
      const ctx = new type(...args);
      log.contexts.push(ctx);
      return ctx;
    },
  });
  const connect = AudioNode.prototype.connect;
  AudioBufferSourceNode.prototype.connect = function (destination) {
    const analyser = this.context.createAnalyser();
    const mute = new GainNode(this.context, {gain:0});
    connect.call(this,analyser);
    analyser.connect(mute);
    mute.connect(destination);
    const voice = {node:this, analyser, mute, ended:false, stopped:false};
    this.addEventListener("ended", () => { voice.ended = true; analyser.disconnect(); mute.disconnect(); });
    const stop = this.stop.bind(this);
    this.stop = (...args) => { voice.stopped = true; return stop(...args); };
    log.voices.push(voice);
    return destination;
  };
}

export function bank(marker, secondary=false) {
  const header = Buffer.alloc(12);
  header.write("BAK1");
  header.writeUInt32LE(48000,4);
  header.writeUInt32LE(secondary ? 2 : 1,8);
  function cue(id, value) {
    const frames = 240000;
    const data = Buffer.alloc(8 + frames * 4);
    data.writeUInt32LE(id,0);
    data.writeUInt32LE(frames,4);
    for (let i = 0; i < frames; ++i) {
      const v = i%96 < 48 ? value : -value;
      data.writeInt16LE(v,8+i*4);
      data.writeInt16LE(-v / 2,10+i*4);
    }
    return data;
  }
  return Buffer.concat([header,cue(1,marker),...(secondary ? [cue(2,marker/2)] : [])]);
}

export const inspectAudio = page => page.evaluate(() => {
  const {contexts,voices} = globalThis.audioProbe;
  return {
    contexts: contexts.map(c => c.state),
    voices: voices.map(({node,analyser,mute,ended,stopped}) => {
      const pcm = new Float32Array(analyser.fftSize);
      analyser.getFloatTimeDomainData(pcm);
      return {rate:node.buffer.sampleRate, frames:node.buffer.length, gain:mute.gain.value, ended, stopped,
        left:node.buffer.getChannelData(0)[0], right:node.buffer.getChannelData(1)[0],
        peak:Math.max(...pcm.map(Math.abs))};
    }),
  };
});

export async function verifyAudio({page,release,feed,evidence,embeddedVoices}) {
  const signed = (n,bytes) => release(n,bytes,"BE5");
  const wait = n => page.locator('canvas[data-audio-version="' + n + '"]').waitFor({timeout:10000});
  const event = reason => page.waitForEvent("console", {predicate:m=>m.text().includes(reason),timeout:10000});
  const advance = async data => { feed(data); await page.clock.fastForward(31000); };
  const a = bank(8192,true);
  const b = bank(16384);
  feed(signed(1,a));
  await page.reload();
  await wait(1);
  assert.deepEqual(await inspectAudio(page),{contexts:[], voices:[]}, "autoplay");
  await page.keyboard.press("Space");
  await page.waitForFunction(() => {
    const v = globalThis.audioProbe.voices[0];
    if (!v || v.node.context.state !== "running") return false;
    const pcm = new Float32Array(v.analyser.fftSize);
    v.analyser.getFloatTimeDomainData(pcm);
    return pcm.some(sample => Math.abs(sample) > 0.01);
  },null,{timeout:3000});
  const live = await inspectAudio(page);
  assert(live.voices[0].peak > 0 && live.voices[0].gain === 0);
  await page.locator("canvas").click({button:"right"});
  assert.equal((await inspectAudio(page)).voices[1].left, 0.125);
  await advance(signed(2,b));
  await wait(2);
  await page.keyboard.press("2"); // missing cue must be silent
  await page.locator("canvas").click();
  await page.waitForFunction(() => {
    const {voices} = globalThis.audioProbe;
    return voices.length === 3 && voices.every(v => {
      const pcm = new Float32Array(v.analyser.fftSize);
      v.analyser.getFloatTimeDomainData(pcm);
      return pcm.some(sample => Math.abs(sample) > 0.005);
    });
  },null,{timeout:2000});
  const swapped = await inspectAudio(page);
  assert.deepEqual(swapped.voices.map(v=>v.left),[0.25,0.125,0.5]);
  assert.deepEqual(swapped.voices.map(v=>v.right),[-0.125,-0.0625,-0.25]);
  assert(swapped.voices.every(v=>!v.ended && !v.stopped && v.gain === 0 && v.rate === 48000));
  await page.waitForFunction(() => globalThis.audioProbe.voices[0].ended,null,{timeout:8000});
  const completed = (await inspectAudio(page)).voices[0];
  assert(!completed.stopped, "old voice did not reach its natural end");
  for (let i=0; i<8; ++i) await page.keyboard.press("Space");
  const bounded = await inspectAudio(page);
  assert.equal(bounded.voices.filter(v=>!v.ended && !v.stopped).length,8);
  await page.evaluate(() => dispatchEvent(new Event("pagehide")));
  await page.waitForFunction(() => globalThis.audioProbe.contexts[0]?.state === "suspended");
  const suspended = await inspectAudio(page);
  assert(suspended.voices.every(v=>v.stopped || v.ended));
  const reject = async (data,reason) => {
    const warning = event(reason);
    await advance(data);
    await warning;
    await wait(2);
  };
  await reject(release(3,a,"BE3"),"invalid BE5 manifest");
  await reject(signed(1,a),"stale BE5 version");
  await reject({...signed(3,a), bytes:b},"invalid audio digest");
  for (const [offset, value, reason] of [[0,0,"header"],[4,44100,"header"],[8,65,"count"],[12,2,"cue"],
      [16,0,"frames"],[16,480001,"frames"],[20+240000*4,1,"cue"]]) {
    const bad = Buffer.from(a);
    bad.writeUInt32LE(value,offset);
    await reject(signed(3,bad),"invalid BE5 " + reason);
  }
  await reject(signed(3,a.subarray(0,a.length-4)),"invalid BE5 frames");
  await reject(signed(3,Buffer.concat([a,Buffer.alloc(4)])),"trailing BE5 data");
  await reject(signed(3,Buffer.alloc(6291457)),"oversized response");
  const offline = event("BE5 Failed to fetch");
  feed("offline");
  await page.reload();
  await offline;
  await wait(2);
  await page.keyboard.press("Space");
  const restored = await inspectAudio(page);
  assert.equal(restored.voices[0].left,0.5);
  assert.equal(restored.voices[0].gain,0);
  feed(null);
  await page.reload();
  await wait(2);
  await page.evaluate(() => { globalThis.audioProbe.reject = true; });
  const unavailable = event("test device unavailable");
  await page.keyboard.press("Space");
  await unavailable;
  await page.locator('canvas[data-state="playing"]').waitFor();
  await writeFile(join(evidence,"web-audio.json"),JSON.stringify({embeddedVoices,live,swapped,completed,bounded,suspended,restored},null,2));
  console.log("BE5 PASS: gesture, muted Web Audio graph, overlap, 8 voices, suspension, corrupt/offline bank, device failure");
}
