import {Logger} from "./logger.mjs";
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

// Signed bytes must remain immutable through the IndexedDB transaction.
// Mesh/PCM decoders allocate fresh arrays. Texture pixels view the input.
function textureCopy(value) {
  return {...value, pixels:value.pixels.slice()};
}

// Return a single-use decision. Prepare asynchronously, commit in IndexedDB,
// then publish the whole generation synchronously between animation frames.
export function bundleActivation(config, host, ready) {
  return async function stage(version, values, hash, cold=false) {
    const {color, scene, texture, audio, speed, particles, reuse, quality} = values;
    if (config.applicationId && !host.prepareSettings) throw Error("missing Wang activation");
    if (quality && !host.prepareQuality && !host.prepareSettings) throw Error("missing quality activation");
    let finishScene, finishTexture, finishAudio, finishSettings, finishQuality;
    function discardResources() {
      finishScene?.(false);
      finishTexture?.(false);
      finishAudio?.(false);
      finishQuality?.(false);
    }
    try {
      if (!host.canActivate()) throw Error("renderer unavailable for BE4 preparation");
      if (!reuse) {
        finishAudio = host.prepareAudio(version, audio);
        finishScene = await host.prepareScene(version, scene, cold);
        finishTexture = await host.prepareTexture(version, textureCopy(texture));
      }
      if (config.applicationId || (quality && !host.prepareQuality))
        finishSettings = host.prepareSettings(version,speed,particles,!!reuse,quality);
      if (quality && host.prepareQuality)
        finishQuality = host.prepareQuality(version,speed,particles,!!reuse,quality);
      if (!host.canActivate()) throw Error("renderer unavailable for BE4 activation");
    } catch (error) {
      finishSettings?.(false);
      discardResources();
      throw error;
    }
    let settled = false;
    return accepted => {
      if (settled) throw Error("BE4 decision already delivered");
      settled = true;
      try {
        const activate = accepted && host.canActivate();
        try { finishSettings?.(activate); }
        catch (error) { discardResources(); throw error; }
        if (!activate) {
          discardResources();
          if (accepted) throw Error("BE4 generation "+version+" cached but not activated in this session");
          return;
        }
        finishScene?.(true);
        finishTexture?.(true);
        finishAudio?.(true);
        finishQuality?.(true);
        if (!reuse) host.applyColor(version, color);
      } finally {
        if (cold) ready?.();
      }
    };
  };
}

export function bundlePoll(config, host, ready) {
  const stage = bundleActivation(config, host, ready);
  let pending;
  return async options => {
    try {
      pending ??= createBundleUpdater(config,scene,texture,audio,stage,ready);
      const poll = await pending;
      return await poll(options);
    } catch (error) {
      pending = undefined;
      ready?.();
      throw error;
    }
  };
}

export function independentPoll(config, host, createUpdater) {
  const rgb = {
    kind:"BE1", name:"RGB", file:"manifest.txt", suffix:".rgb", limit:3,
    decode: bytes => bytes[0] * 65536 + bytes[1] * 256 + bytes[2],
  };
  let residentTextureHash;
  const streams = [
    [rgb, (version,color) => accepted => { if (accepted) host.applyColor(version,color); }],
    [scene, (version,values,hash,cold) => host.prepareScene(version,values,cold)],
    [texture, async (version,values,hash) => {
      const finish = await host.prepareTexture(version, hash === residentTextureHash ? null : textureCopy(values));
      return accepted => {
        finish(accepted);
        if (accepted) residentTextureHash = hash;
      };
    }],
    [audio, (version,values) => host.prepareAudio(version,values)],
  ];
  const sessions = new Map();
  async function refresh(stream, stage) {
    try {
      if (!sessions.has(stream)) sessions.set(stream,createUpdater(config,stream,stage));
      const poll = await sessions.get(stream);
      await poll();
    } catch (error) {
      sessions.delete(stream);
      Logger.warn(stream.kind+" update unavailable:", error.message);
    }
  }
  return () => { for (const [stream,stage] of streams) refresh(stream,stage); };
}
