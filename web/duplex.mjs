// Opt-in browser audio host. Importing this module on the page does not
// enumerate devices, create an AudioContext, or request microphone access.
import {decodeBank} from "./audio.mjs";

const RATE = 48000;
const PROCESSOR = "blackengine-mono-pcm-48k";
const channels = ["bgm", "sfx", "ui", "voice"];

// The same module is registered in the AudioWorklet realm only on demand.
// No output ports or continuous postMessage traffic. Slow consumers lose
// the oldest samples, never an unbounded queue of pending audio messages.
if (typeof globalThis.AudioWorkletProcessor === "function" && typeof globalThis.registerProcessor === "function") {
  class Capture extends globalThis.AudioWorkletProcessor {
    constructor() {
      super();
      this.data = new Float32Array(RATE);
      this.head = this.size = this.dropped = 0;
      this.muted = false;
      this.port.onmessage = ({data}) => {
        if (data.type === "close") {
          this.closed = true;
          this.data.fill(0);
          this.port.onmessage = null;
        } else if (data.type === "reset") {
          this.head = this.size = this.dropped = 0;
          this.muted = data.muted;
          this.data.fill(0);
        } else if (data.type === "read") {
          const n = Math.min(this.size, data.limit);
          const pcm = new Float32Array(n);
          for (let i = 0; i < n; i++) pcm[i] = this.data[(this.head + i) % RATE];
          this.head = (this.head + n) % RATE;
          this.size -= n;
          this.port.postMessage({id:data.id, pcm, dropped:this.dropped}, [pcm.buffer]);
          this.dropped = 0;
        }
      };
    }
    process(inputs) {
      if (this.closed) return false;
      const samples = inputs[0]?.[0];
      if (!samples || this.muted) return true;
      for (let i = 0; i < samples.length; i++) {
        if (this.size === RATE) {
          this.head = (this.head + 1) % RATE;
          this.dropped++;
          this.size--;
        }
        this.data[(this.head + this.size++) % RATE] = samples[i];
      }
      return true;
    }
  }
  globalThis.registerProcessor(PROCESSOR, Capture);
}

function volume(value) {
  if (!Number.isFinite(value) || value < 0 || value > 1) throw new RangeError("volume must be in [0,1]");
  return value;
}
function toggle(value) {
  if (typeof value !== "boolean") throw new TypeError("expected boolean");
  return value;
}
function disconnect(node) { try { node?.disconnect(); } catch {} }
function stopStream(stream) {
  for (const track of stream?.getTracks() ?? []) {
    try { track.stop(); } catch {}
  }
}
function aborted() { return new DOMException("Input cancelled", "AbortError"); }
function level(context, initial = 1) {
  const node = context.createGain();
  let gain = initial, muted = false;
  node.gain.value = gain;
  return {
    node,
    setVolume(value) { gain = volume(value); node.gain.value = muted ? 0 : gain; },
    setMuted(value) { muted = toggle(value); node.gain.value = muted ? 0 : gain; },
  };
}

export function createDuplex({platform = globalThis, maxVoices = 32, maxInputs = 4, onInputEnd} = {}) {
  if (!Number.isInteger(maxVoices) || maxVoices < 1 || maxVoices > 128 ||
      !Number.isInteger(maxInputs) || maxInputs < 1 || maxInputs > 16) throw new RangeError("invalid audio limits");
  if (onInputEnd !== undefined && typeof onInputEnd !== "function") throw new TypeError("invalid onInputEnd");
  let session, closed = false, outstanding = 0;
  const doc = platform.document;
  function gesture() {
    if (closed) throw Error("audio host closed");
    if (doc?.hidden || platform.navigator?.userActivation?.isActive !== true)
      throw new DOMException("A visible user gesture is required", "NotAllowedError");
  }
  function active() {
    if (!session?.ready || session.ctx.state !== "running" || doc?.hidden) throw Error("audio is not enabled");
    return session;
  }
  function bus(s, name) {
    const target = s.buses.get(name);
    if (!target) throw Error("unknown audio bus");
    return target;
  }
  function endRead(entry, error, data) {
    const pending = entry.read;
    if (!pending) return;
    entry.read = null;
    clearTimeout(pending.timer);
    if (error) pending.reject(error);
    else pending.resolve(data);
  }
  function release(s, entry, reason) {
    if (s.inputs.get(entry.id) !== entry) return false;
    s.inputs.delete(entry.id);
    entry.cancel?.(aborted());
    entry.cancel = null;
    clearTimeout(entry.timer);
    endRead(entry, aborted());
    entry.track?.removeEventListener("ended", entry.ended);
    if (entry.reader) {
      entry.reader.onprocessorerror = null;
      entry.reader.port.onmessage = null;
      // Tell the processor to relinquish its active-source lifetime even if
      // the rest of the playback graph stays open after a single input ends.
      try { entry.reader.port.postMessage({type:"close"}); } catch {}
      entry.reader.port.close();
      disconnect(entry.reader);
    }
    disconnect(entry.source);
    disconnect(entry.mix?.node);
    disconnect(entry.output);
    stopStream(entry.raw);
    stopStream(entry.output?.stream);
    if (entry.live && onInputEnd) {
      try { onInputEnd(entry.id, reason); } catch (error) { console.error(error); }
    }
    return true;
  }
  async function disable() {
    const s = session;
    if (!s) return;
    session = undefined;
    doc?.removeEventListener("visibilitychange", hide);
    platform.removeEventListener?.("pagehide", hide);
    for (const input of s.inputs.values()) release(s, input, "disabled");
    for (const voice of s.voices) voice.stop();
    for (const mix of s.buses.values()) disconnect(mix.node);
    s.bank.clear();
    if (s.ctx.state !== "closed") await s.ctx.close();
  }
  function hide(event) {
    if (event.type === "pagehide" || doc?.hidden) disable().catch(error => console.error(error));
  }
  async function enable() {
    gesture();
    if (session) {
      if (!session.ready) throw Error("audio is starting");
      if (session.ctx.state !== "running") await session.ctx.resume();
      active();
      return;
    }
    const ctx = new platform.AudioContext({latencyHint:"interactive", sampleRate:RATE});
    const s = session = {ctx, ready:false, bank:new Map(), buses:new Map(), voices:new Set(), inputs:new Map()};
    try {
      if (ctx.sampleRate !== RATE) throw Error("48 kHz AudioContext unavailable");
      doc?.addEventListener("visibilitychange", hide);
      platform.addEventListener?.("pagehide", hide);
      const master = level(ctx);
      s.buses.set("master", master);
      master.node.connect(ctx.destination);
      for (const name of channels) {
        const mix = level(ctx);
        s.buses.set(name, mix);
        mix.node.connect(master.node);
      }
      if (ctx.state !== "running") await ctx.resume();
      if (session !== s || doc?.hidden) throw aborted();
      if (ctx.state !== "running") throw Error("audio could not start");
      s.ready = true;
    } catch (error) {
      if (session === s) await disable();
      throw error;
    }
  }
  function loadBank(bytes) {
    const s = active(), next = new Map();
    for (const {id,left,right} of decodeBank(bytes)) {
      const buffer = s.ctx.createBuffer(2, left.length, RATE);
      buffer.copyToChannel(left, 0);
      buffer.copyToChannel(right, 1);
      next.set(id, buffer);
    }
    s.bank = next;
    return next.size;
  }
  function play(cue, {channel = "sfx", loop = false, gain = 1} = {}) {
    const s = active(), buffer = s.bank.get(cue);
    if (!buffer) throw Error("unknown cue");
    if (s.voices.size >= maxVoices) throw Error("voice limit reached");
    if (!channels.includes(channel)) throw Error("unknown playback channel");
    toggle(loop); volume(gain);
    const source = s.ctx.createBufferSource();
    const mix = level(s.ctx, gain);
    function finish(stop) {
      if (!s.voices.delete(voice)) return false;
      source.onended = null;
      if (stop) { try { source.stop(); } catch {} }
      disconnect(source);
      disconnect(mix.node);
      source.buffer = null;
      return true;
    }
    const voice = {stop:()=>finish(true), setVolume:mix.setVolume, setMuted:mix.setMuted};
    s.voices.add(voice);
    try {
      source.buffer = buffer;
      source.loop = loop;
      source.onended = () => finish(false);
      source.connect(mix.node);
      mix.node.connect(bus(s,channel).node);
      source.start();
    } catch (error) { finish(true); throw error; }
    return voice;
  }
  async function devices() {
    gesture();
    active();
    const media = platform.navigator.mediaDevices;
    if (!media?.enumerateDevices) throw Error("device enumeration unavailable");
    return (await media.enumerateDevices()).filter(device => device.kind === "audioinput");
  }
  async function openInput(id, deviceId = "", {pcm = false} = {}) {
    gesture();
    const s = active(), media = platform.navigator.mediaDevices;
    if (!media?.getUserMedia) throw Error("getUserMedia unavailable");
    if (typeof id !== "string" || !id.trim() || id.length > 128 || typeof deviceId !== "string")
      throw new TypeError("invalid input id");
    toggle(pcm);
    if (pcm && (!s.ctx.audioWorklet || !platform.AudioWorkletNode)) throw Error("AudioWorklet unavailable");
    if (s.inputs.has(id)) throw Error("input already open or pending");
    if (s.inputs.size >= maxInputs || outstanding >= 16) throw Error("input limit reached");
    const entry = {id, live:false, muted:false, monitoring:false, serial:0};
    s.inputs.set(id,entry);
    const current = () => session === s && s.inputs.get(id) === entry;
    const cancelled = new Promise((_, reject) => { entry.cancel = reject; });
    entry.timer = setTimeout(() => entry.cancel?.(new DOMException("Input timed out","TimeoutError")),60000);
    try {
      const audio = {sampleRate:{ideal:RATE}, channelCount:{ideal:1}};
      if (deviceId) audio.deviceId = {exact:deviceId};
      const request = media.getUserMedia({audio, video:false});
      outstanding++;
      // Browsers can leave permission requests pending indefinitely. A stale
      // fulfilment must release its tracks even if this id has been reused.
      const capture = Promise.resolve(request).then(stream => {
        if (!current()) { stopStream(stream); throw aborted(); }
        entry.raw = stream;
      }).finally(() => { outstanding--; });
      await Promise.race([capture,cancelled]);
      if (!current()) throw aborted();
      const tracks = entry.raw.getAudioTracks();
      if (tracks.length !== 1 || tracks[0].readyState !== "live") throw Error("no live microphone track");
      entry.track = tracks[0];
      entry.ended = () => release(s,entry,"disconnected");
      entry.track.addEventListener("ended",entry.ended);
      if (pcm) {
        s.worklet ??= s.ctx.audioWorklet.addModule(import.meta.url).catch(error => {
          s.worklet = null;
          throw error;
        });
        await Promise.race([s.worklet,cancelled]);
        if (!current()) throw aborted();
      }
      if (doc?.hidden || entry.track.readyState !== "live" || s.ctx.state !== "running") throw aborted();
      entry.source = s.ctx.createMediaStreamSource(entry.raw);
      entry.mix = level(s.ctx);
      entry.output = s.ctx.createMediaStreamDestination();
      entry.source.connect(entry.mix.node);
      entry.mix.node.connect(entry.output);
      if (pcm) {
        const reader = entry.reader = new platform.AudioWorkletNode(s.ctx,PROCESSOR,{
          numberOfInputs:1, numberOfOutputs:0, channelCount:1, channelCountMode:"explicit",
        });
        reader.onprocessorerror = () => release(s,entry,"processor-error");
        reader.port.onmessage = ({data}) => {
          if (entry.read?.id === data.id) endRead(entry,null,data);
        };
        entry.mix.node.connect(reader);
      }
      entry.live = true;
      entry.cancel = null;
      clearTimeout(entry.timer);
      function check() {
        if (!current()) throw aborted();
      }
      return {
        stream:entry.output.stream,
        close:()=>release(s,entry,"closed"),
        setVolume(value) { check();entry.mix.setVolume(value); },
        setMuted(value) {
          check();
          entry.mix.setMuted(value);
          entry.muted = value;
          entry.track.enabled = !value;
          endRead(entry,aborted());
          entry.reader?.port.postMessage({type:"reset",muted:value});
        },
        monitor(on) {
          check();toggle(on);
          if (on) gesture();
          if (on === entry.monitoring) return;
          const target = bus(s,"voice").node;
          if (on) entry.mix.node.connect(target);
          else entry.mix.node.disconnect(target);
          entry.monitoring = on;
        },
        async readPCM(limit = 960) {
          check();
          if (!entry.reader) throw Error("PCM was not enabled");
          if (!Number.isInteger(limit) || limit < 1 || limit > RATE) throw new RangeError("invalid sample count");
          if (entry.read) throw Error("PCM read pending");
          if (entry.muted) return {pcm:new Float32Array(0), dropped:0};
          return new Promise((resolve,reject)=>{
            const id = ++entry.serial;
            const timer = setTimeout(()=>endRead(entry,Error("PCM read timed out")),2000);
            entry.read = {id,resolve,reject,timer};
            try { entry.reader.port.postMessage({type:"read",limit,id}); }
            catch (error) { endRead(entry,error); }
          });
        },
      };
    } catch (error) {
      entry.cancel = null;
      release(s,entry,"failed");
      throw error;
    }
  }
  return {
    enable, disable, devices, openInput, play, loadBank,
    get enabled() { return !!session?.ready && session.ctx.state === "running"; },
    get voices() { return session?.voices.size ?? 0; },
    get inputs() { return session?.inputs.size ?? 0; },
    closeInput(id) {
      const entry = session?.inputs.get(id);
      return entry ? release(session,entry,"closed") : false;
    },
    setVolume(name,value) { bus(active(),name).setVolume(value); },
    setMuted(name,value) { bus(active(),name).setMuted(value); },
    async close() { closed = true;await disable(); },
  };
}
