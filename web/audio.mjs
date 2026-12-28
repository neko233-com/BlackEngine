import {Logger} from "./logger.mjs";
// BAK1: tightly packed 48 kHz stereo PCM16. Shared by build gate, worker and startup.
export const AUDIO_LIMIT = 6291456;
export function decodeBank(bytes) {
  if (!(bytes instanceof Uint8Array) || bytes.length < 24 || bytes.length > AUDIO_LIMIT || bytes.length % 4)
    throw Error("invalid BE5 size");
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (view.getUint32(0) !== 0x42414b31 || view.getUint32(4,true) !== 48000) throw Error("invalid BE5 header");
  const count = view.getUint32(8,true);
  if (count < 1 || count > 64) throw Error("invalid BE5 count");
  const clips = [];
  let pos = 12, previous = 0;
  for (let i = 0; i < count; i++) {
    if (pos + 8 > bytes.length) throw Error("truncated BE5 header");
    const id = view.getUint32(pos,true);
    const frames = view.getUint32(pos+4,true);
    pos += 8;
    if ((i === 0 && id !== 1) || id <= previous || id > 65535) throw Error("invalid BE5 cue");
    if (frames < 1 || frames > 480000 || pos + frames * 4 > bytes.length) throw Error("invalid BE5 frames");
    clips.push({id, frames, pos});
    previous = id;
    pos += frames * 4;
  }
  if (pos !== bytes.length) throw Error("trailing BE5 data");
  return clips.map(({id,frames,pos}) => {
    const left = new Float32Array(frames);
    const right = new Float32Array(frames);
    for (let f = 0; f < frames; f++, pos += 4) {
      left[f] = view.getInt16(pos,true) / 32768;
      right[f] = view.getInt16(pos+2,true) / 32768;
    }
    return {id,left,right};
  });
}

function makeBuffers(clips) {
  const bank = new Map();
  for (const {id,left,right} of clips) {
    const buffer = new AudioBuffer({numberOfChannels:2, length:left.length, sampleRate:48000});
    buffer.copyToChannel(left,0);
    buffer.copyToChannel(right,1);
    bank.set(id,buffer);
  }
  return bank;
}

// Only play(), called synchronously from a trusted gesture, opens an AudioContext.
// An existing source owns its AudioBuffer even when the bank reference is replaced.
export function audioPlayer(canvas, embedded) {
  let context, baseline, current;
  const voices = new Set();
  const report = err => Logger.warn("BlackEngine audio unavailable:", err.message);
  try { baseline = current = makeBuffers(decodeBank(embedded)); }
  catch (err) { report(err); }
  canvas.dataset.audioVersion = "0";

  function stop(source) {
    voices.delete(source);
    source.stop();
    source.disconnect();
  }
  function suspend() {
    for (const source of voices) stop(source);
    if (context && context.state !== "closed") context.suspend().catch(report);
  }
  document.addEventListener("visibilitychange", () => { if (document.hidden) suspend(); });
  window.addEventListener("pagehide", suspend);
  return {
    play(id) {
      const buffer = current?.get(id);
      if (!buffer || document.hidden) return;
      try {
        if (!context || context.state === "closed") context = new AudioContext({latencyHint:"interactive"});
        if (context.state !== "running") context.resume().catch(report);
        if (voices.size >= 8) stop(voices.values().next().value);
        const source = context.createBufferSource();
        source.buffer = buffer;
        source.connect(context.destination);
        source.onended = () => { voices.delete(source); source.disconnect(); };
        source.start();
        voices.add(source);
      } catch (err) { report(err); }
    },
    prepare(version, clips) {
      const next = clips ? makeBuffers(clips) : baseline;
      return accepted => {
        if (!accepted) return;
        current = next;
        canvas.dataset.audioVersion = String(version);
      };
    },
  };
}
