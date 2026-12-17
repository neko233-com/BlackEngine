// Validate binary streams off the render thread, independently or in a BE4 transaction.
import {createUpdater} from "./updates.mjs";
import {decodeScene, decodeTexture, sceneLimit} from "./geometry.mjs";
import {createBundleUpdater} from "./bundle.mjs";
import {AUDIO_LIMIT, decodeBank} from "./audio.mjs";

const scene = {
  kind: "BE2", name: "scene", file: "scene.txt", suffix: ".bemesh",
  limit: sceneLimit,
  decode: decodeScene, // No pairedLayers for independent BE2, including cached copies.
};

const texture = {
  kind: "BE3", name: "texture", file: "texture.txt", suffix: ".betex",
  limit: 12 + 2048 * 2048 * 4,
  decode: decodeTexture,
};

const audio = {
  kind: "BE5", name: "audio", file: "audio.txt", suffix: ".beaudio",
  limit: AUDIO_LIMIT, decode: decodeBank,
};
const channels = clips => (clips ?? []).flatMap(clip => [clip.left.buffer,clip.right.buffer]);

// Resource readiness must precede the cache transaction. Only swap after it commits.
let residentTextureHash;
function prepare(kind, version, values, hash, cold = false) {
  return new Promise((resolve, reject) => {
    const {port1, port2} = new MessageChannel();
    port1.onmessage = ({data:ready}) => {
      if (ready) resolve(accepted => {
        if (accepted && kind === "BE3") residentTextureHash = hash;
        if (kind==="BE4" && accepted) {
          // Do not reuse the new closure until the render thread has swapped it.
          return new Promise((done,fail)=>{
            port1.onmessage=({data:ok})=>{
              port1.close();
              if (ok===true) done();
              else fail(Error("BE4 generation "+version+" cached but not activated in this session"));
            };
            port1.postMessage(true);
          });
        }
        port1.postMessage(accepted);
        port1.close();
      });
      else { port1.close(); reject(Error("failed to allocate " + kind)); }
    };
    // Keep the source bytes available to IndexedDB until commit.
    if (kind==="BE4" && values.reuse) {
      self.postMessage({kind,version,values,cold},[port2]);
    } else if (kind === "BE4") {
      values.texture.pixels = values.texture.pixels.slice();
      self.postMessage({kind, version, values, cold}, [values.scene.buffer, values.texture.pixels.buffer, ...channels(values.audio), port2]);
    } else if (kind === "BE5") {
      self.postMessage({kind, version, values}, [...channels(values), port2]);
    } else if (kind === "BE3" && residentTextureHash === hash) {
      self.postMessage({kind, version, values:null}, [port2]);
    } else {
      if (kind === "BE3") values.pixels = values.pixels.slice();
      self.postMessage({kind, version, values, cold}, [values.buffer ?? values.pixels.buffer, port2]);
    }
  });
}

const updaters = new Map();
let bundleTask;
async function refresh(config, stream) {
  const noCache=config.bundle && config.applicationId ? ()=>self.postMessage({noCache:true}) : undefined;
  const id = stream === bundle && config.bundleRequest;
  const task = id ? {id, controller:new AbortController()} : null;
  if (task) bundleTask = task;
  try {
    if (!updaters.has(stream)) {
      const stage = prepare.bind(null, stream.kind);
      updaters.set(stream, stream.kind === "BE4"
        ? createBundleUpdater(config, scene, texture, audio, stage, noCache)
        : createUpdater(config, stream, stage));
    }
    const poll = await updaters.get(stream);
    if (task) {
      const result = await poll({
        mode:config.bundleMode, signal:task.controller.signal,
        onProgress:status=>{
          if (["waiting","checking","downloading","preparing","committing"].includes(status.phase))
            self.postMessage({bundleStatus:id, status});
        },
      });
      self.postMessage({bundleDone:id, status:result});
    } else await poll();
  } catch (err) {
    noCache?.();
    updaters.delete(stream);
    console.warn(stream.kind + " update unavailable:", err.message);
    if (task) self.postMessage({bundleDone:id, status:{phase:"error",mode:config.bundleMode,error:err.message}});
  } finally {
    if (bundleTask === task) bundleTask = undefined;
  }
}
const bundle = {kind: "BE4"};
self.onmessage = ({data}) => {
  if (data.bundleCancel) {
    if (bundleTask?.id === data.bundleCancel) bundleTask.controller.abort();
    return;
  }
  if (data.bundle) return refresh(data, bundle);
  refresh(data, scene);
  refresh(data, texture);
  refresh(data, audio);
};
