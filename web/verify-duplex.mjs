// All device, audio graph and worklet objects in this test are local fakes.
import assert from "node:assert/strict";
import {createDuplex} from "./duplex.mjs";

const processors = new Map();
globalThis.AudioWorkletProcessor = class {
  constructor() { this.port = {}; }
};
globalThis.registerProcessor = (name,type) => processors.set(name,type);
try { await import("./duplex.mjs?simulated-worklet"); }
finally { delete globalThis.AudioWorkletProcessor;delete globalThis.registerProcessor; }

class Track extends EventTarget {
  enabled = true;
  readyState = "live";
  stops = 0;
  stop() { this.stops++;this.readyState = "ended"; }
  unplug() { this.readyState = "ended";this.dispatchEvent(new Event("ended")); }
}
class Stream {
  track = new Track();
  getAudioTracks() { return [this.track]; }
  getTracks() { return [this.track]; }
}
class Node {
  targets = new Set();
  connect(node) { this.targets.add(node);return node; }
  disconnect(node) { if (node) this.targets.delete(node);else this.targets.clear(); }
}
class Reader extends Node {
  constructor(ctx,name,options) {
    super();
    assert.equal(options.numberOfOutputs,0);
    assert.equal(options.channelCount,1);
    const processor = this.processor = new (processors.get(name))();
    ctx.readers.push(this);
    this.port = {
      postMessage(data) { queueMicrotask(()=>processor.port.onmessage({data})); },
      close() { this.closed = true; },
    };
    processor.port.postMessage = data => queueMicrotask(()=>this.port.onmessage?.({data}));
  }
  samples(data) { this.processor.process([[data]]); }
}
function platform() {
  const env = new EventTarget();
  env.document = new EventTarget();
  env.document.hidden = false;
  env.contexts = [];
  env.requests = [];
  env.navigator = {
    userActivation:{isActive:false},
    mediaDevices:{
      async enumerateDevices() {
        return [{kind:"audioinput",deviceId:"micA"},{kind:"videoinput",deviceId:"video"}];
      },
      getUserMedia(options) {
        return new Promise((resolve,reject)=>env.requests.push({options,resolve,reject}));
      },
    },
  };
  env.AudioWorkletNode = Reader;
  env.AudioContext = class {
    sampleRate = 48000;
    destination = new Node();
    state = "suspended";
    gains = [];
    readers = [];
    sources = [];
    outputs = [];
    buffers = [];
    modules = 0;
    audioWorklet = {addModule:async url=>{
      assert(url.endsWith("/duplex.mjs"));
      this.modules++;
    }};
    constructor(options) {
      assert.equal(options.sampleRate,48000);
      env.contexts.push(this);
    }
    async resume() { this.state = "running"; }
    async close() { this.state = "closed"; }
    createGain() {
      const node = Object.assign(new Node(),{gain:{value:1}});
      this.gains.push(node);
      return node;
    }
    createBuffer(channels,length,sampleRate) {
      assert.equal(sampleRate,48000);assert.equal(channels,2);assert.equal(length,1);
      return {data:[],copyToChannel(values,index) { this.data[index] = values; }};
    }
    createBufferSource() {
      const node = Object.assign(new Node(),{
        start() { this.started = true; },
        stop() { this.stopped = true; },
      });
      this.buffers.push(node);
      return node;
    }
    createMediaStreamSource(stream) {
      const node = Object.assign(new Node(),{stream});
      this.sources.push(node);
      return node;
    }
    createMediaStreamDestination() {
      const node = Object.assign(new Node(),{stream:new Stream()});
      this.outputs.push(node);
      return node;
    }
  };
  return env;
}
function bank() {
  const bytes = Buffer.alloc(24);
  bytes.write("BAK1");bytes.writeUInt32LE(48000,4);bytes.writeUInt32LE(1,8);
  bytes.writeUInt32LE(1,12);bytes.writeUInt32LE(1,16);
  bytes.writeInt16LE(16384,20);bytes.writeInt16LE(-8192,22);
  return bytes;
}
const env = platform();
const ended = [];
const host = createDuplex({platform:env,maxInputs:2,maxVoices:4,onInputEnd:(...args)=>ended.push(args)});
assert.equal(env.contexts.length,0);
assert.equal(env.requests.length,0);
await assert.rejects(host.enable(),{name:"NotAllowedError"});
env.navigator.userActivation.isActive = true;
await assert.rejects(host.openInput("a"),/not enabled/);
await host.enable();
const ctx = env.contexts[0];
assert.deepEqual(await host.devices(),[{kind:"audioinput",deviceId:"micA"}]);
assert.equal(env.requests.length,0);

// A rejected bank and exhausted voice budget never interrupt existing music.
assert.equal(host.loadBank(bank()),1);
assert.throws(()=>host.loadBank(new Uint8Array(5)),/BE5/);
const voices = ["bgm","sfx","ui","voice"].map((channel,i)=>{
  const voice = host.play(1,{channel,loop:!i});
  const source = ctx.buffers[i];
  const mix = [...source.targets][0];
  assert(source.started);assert.equal(source.loop,!i);
  assert(mix.targets.has(ctx.gains[i+1]));
  assert.equal(source.buffer.data[0][0],0.5);
  assert.equal(source.buffer.data[1][0],-0.25);
  voice.setMuted(true);voice.setVolume(0.25);assert.equal(mix.gain.value,0);
  voice.setMuted(false);assert.equal(mix.gain.value,0.25);
  return voice;
});
assert.throws(()=>host.play(1),/limit/);
assert.equal(host.voices,4);
host.setVolume("master",0.4);
host.setMuted("bgm",true);
assert.equal(ctx.gains[0].gain.value,0.4);assert.equal(ctx.gains[1].gain.value,0);
assert.equal(ctx.gains[2].gain.value,1);
assert.throws(()=>host.setVolume("master",NaN),RangeError);
assert.throws(()=>host.setMuted("unknown",true),/unknown/);
ctx.buffers[1].onended();assert.equal(host.voices,3);assert.equal(voices[1].stop(),false);
assert(voices[2].stop());assert.equal(host.voices,2);

env.navigator.userActivation.isActive = false;
await assert.rejects(host.openInput("a"),{name:"NotAllowedError"});
assert.equal(env.requests.length,0);
env.navigator.userActivation.isActive = true;
const denied = host.openInput("a","micA");
env.requests[0].reject(new DOMException("denied","NotAllowedError"));
await assert.rejects(denied,{name:"NotAllowedError"});
assert.equal(host.inputs,0);

// Cancel a pending browser permission prompt, immediately reuse its slot,
// then return a late stream from the first prompt.
const pending = host.openInput("a","micA");
await assert.rejects(host.openInput("a","other"),/already/);
assert(host.closeInput("a"));assert(!host.closeInput("a"));
await assert.rejects(pending,{name:"AbortError"});
const first = host.openInput("a","micA",{pcm:true});
const second = host.openInput("b","micB",{pcm:true});
await assert.rejects(host.openInput("third"),/limit/);
const stale = new Stream(), a = new Stream(), b = new Stream();
env.requests[1].resolve(stale);
env.requests[3].resolve(b);
env.requests[2].resolve(a);
const [inputA,inputB] = await Promise.all([first,second]);
assert.equal(env.requests[2].options.video,false);
assert.equal(env.requests[2].options.audio.deviceId.exact,"micA");
assert.equal(env.requests[3].options.audio.deviceId.exact,"micB");
assert.equal(stale.track.stops,1);assert.equal(a.track.stops,0);
assert.equal(ctx.modules,1);
assert.equal(host.inputs,2);
assert.notEqual(inputA.stream,a);
const mixA = [...ctx.sources.find(node=>node.stream===a).targets][0];
const readerA = [...mixA.targets].find(node=>node instanceof Reader);
assert.equal(mixA.targets.size,2);
assert(!mixA.targets.has(ctx.destination) && !mixA.targets.has(ctx.gains[4]));
env.navigator.userActivation.isActive = false;
assert.throws(()=>inputA.monitor(true),{name:"NotAllowedError"});
env.navigator.userActivation.isActive = true;
inputA.monitor(true);assert(mixA.targets.has(ctx.gains[4]));
inputA.monitor(false);assert(!mixA.targets.has(ctx.gains[4]));
inputA.setVolume(0.3);assert.equal(mixA.gain.value,0.3);
readerA.samples(Float32Array.of(0.5,-0.25,1));
assert.deepEqual([...(await inputA.readPCM(2)).pcm],[0.5,-0.25]);
assert.equal((await inputB.readPCM()).pcm.length,0);
assert.deepEqual([...(await inputA.readPCM()).pcm],[1]);
const burst = new Float32Array(48002);
burst[2] = 0.75;
readerA.samples(burst);
const large = await inputA.readPCM(48000);
assert.equal(large.dropped,2);assert.equal(large.pcm.length,48000);assert.equal(large.pcm[0],0.75);
const reading = inputA.readPCM(5);
await assert.rejects(inputA.readPCM(),/pending/);await reading;
readerA.samples(Float32Array.of(1));
inputA.setMuted(true);
assert(!a.track.enabled && b.track.enabled);
assert.equal((await inputA.readPCM()).pcm.length,0);
inputA.setMuted(false);assert.equal(mixA.gain.value,0.3);
assert.equal((await inputA.readPCM()).pcm.length,0);
const interrupted = inputA.readPCM();
a.track.unplug();
await assert.rejects(interrupted,{name:"AbortError"});
assert.equal(host.inputs,1);assert(readerA.port.closed);
assert.equal(readerA.processor.process([]),false);
assert.equal(inputA.stream.track.stops,1);
assert.deepEqual(ended,[["a","disconnected"]]);
assert(!inputA.close());assert.equal(inputB.stream.track.stops,0);

env.document.hidden = true;
env.document.dispatchEvent(new Event("visibilitychange"));
assert.equal(ctx.state,"closed");assert.equal(host.inputs,0);assert.equal(host.voices,0);
assert.equal(b.track.stops,1);assert.equal(inputB.stream.track.stops,1);
assert(ctx.gains.every(node=>node.targets.size===0));
assert(ctx.sources.every(node=>node.targets.size===0));
assert(ctx.buffers.every(node=>node.targets.size===0));
assert(ctx.readers.every(node=>node.port.closed));
await assert.rejects(host.enable(),{name:"NotAllowedError"});
env.document.hidden=false;
await host.enable();
const streamOnly = host.openInput("stream");
env.requests.at(-1).resolve(new Stream());
const input=await streamOnly;
await assert.rejects(input.readPCM(),/not enabled/);
assert.equal(env.contexts[1].modules,0);
assert(input.close());
const cancelled = host.openInput("late");
await host.close();
await assert.rejects(cancelled,{name:"AbortError"});
const late = new Stream();env.requests.at(-1).resolve(late);
await Promise.resolve();assert.equal(late.track.stops,1);
await assert.rejects(host.enable(),/closed/);
await host.close();

// Denied worklet creation must also stop the already acquired microphone.
const failure = platform();
failure.navigator.userActivation.isActive = true;
const other = createDuplex({platform:failure});
await other.enable();
failure.contexts[0].audioWorklet.addModule = async()=>{throw Error("worklet blocked");};
const load = other.openInput("broken","",{pcm:true});
const raw = new Stream();
failure.requests[0].resolve(raw);
await assert.rejects(load,/worklet blocked/);
assert.equal(raw.track.stops,1);assert.equal(other.inputs,0);
await other.close();
console.log("Duplex PASS: gestures, buses, voices, input cancellation, PCM, mute, disconnect and shutdown");
