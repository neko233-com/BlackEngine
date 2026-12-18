import {bakedGeometry, checkAtlas, checkEmbedded, decodeTexture, geometry, sceneLimit} from "./geometry.mjs";
import {download, sha256, updateConfig, watchUpdates} from "./updates.mjs";
import {audioPlayer} from "./audio.mjs";
import {Behavior, readBehavior, VERTEX_OFFSET} from "./behavior.mjs";

import {browserGraphics} from "./graphics.mjs";
import {createAssetLoader} from "./asset_cache.mjs";
import {createTextureRuntime} from "./texture_runtime.mjs";

let canvas = document.querySelector("canvas");
let gl;
const sprites = canvas.hasAttribute("data-sprites");
const status = document.querySelector("output");
let failed = false;
let post;

function fail(error) {
  if (failed) return;
  failed = true;
  post?.destroy();
  gl?.destroy();
  status.textContent = "BlackEngine " + (canvas.dataset.graphics || "Web") + ": " + error.message;
  status.hidden = false;
  canvas.dataset.state = "failed";
  console.error(error);
}

const assetCache = createAssetLoader({
  fetch: async (path, opts) => {
    const r = await fetch(path, opts);
    if (!r.ok) throw Error(path + ": HTTP " + r.status);
    return r;
  },
});

async function asset(path) {
  const bytes = await assetCache.load(path);
  return {
    ok: true,
    status: 200,
    arrayBuffer: async () => bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength),
    text: async () => new TextDecoder().decode(bytes),
    json: async () => JSON.parse(new TextDecoder().decode(bytes)),
  };
}

async function initialScene() {
  const digest = canvas.dataset.baseScene;
  if (digest !== undefined) {
    if (!/^[0-9a-f]{64}$/.test(digest)) throw Error("invalid base.bemesh digest");
    const bytes = await download("base.bemesh", sceneLimit).catch(err => {
      throw Error("base.bemesh: " + err.message);
    });
    if (await sha256(bytes) !== digest) throw Error("base.bemesh digest mismatch");
    return bakedGeometry(bytes);
  }
  const [runtime,payload] = await Promise.all([
    asset("wang_wasm.wasm").then(r => r.arrayBuffer()),
    asset("bundle.json").then(r => r.arrayBuffer()),
  ]);
  return geometry(runtime, new Uint8Array(payload));
}

async function projectControls(audio,uniforms) {
  const digest = canvas.dataset.game;
  if (digest === undefined && !sprites) return;
  if (!/^[0-9a-f]{64}$/.test(digest)) throw Error("invalid Wang game digest");
  const bytes = await download("gameplay.wasm",32*1024*1024);
  if (await sha256(bytes) !== digest) throw Error("gameplay.wasm digest mismatch");
  const {createGame, controls} = await import("./game.mjs");
  return controls(await createGame(bytes,sprites),canvas,audio,uniforms.subarray(28),sprites);
}

async function start() {
  const preferred = new URLSearchParams(location.search).get("graphics") ?? "auto";
  const graphics = await browserGraphics(canvas,navigator.gpu,preferred);
  const {device,context,format} = graphics;
  canvas = graphics.canvas;
  canvas.dataset.graphics = graphics.backend;
  if (graphics.reason) {
    canvas.dataset.graphicsFallback = graphics.reason;
    console.info("WebGPU unavailable, using WebGL2:", graphics.reason);
  }
  if (device) {
    device.lost.then(info => fail(Error("GPU 设备断开，请刷新页面。" + info.message)));
    device.addEventListener("uncapturederror", event => fail(event.error));
  }
  let volume = null, postModule;
  if (canvas.dataset.post !== undefined) {
    postModule = await import("./post.mjs");
    volume = postModule.validatePost(JSON.parse(canvas.dataset.post));
    if (!volume.enabled) throw Error("Invalid Web post processing marker");
  }
  if (!device) {
    const {createWebGL2} = await import("./webgl2.mjs");
    gl = await createWebGL2(canvas,sprites,fail,volume);
  }
  const [scene, code, config, baseTexture, baseAudio] = await Promise.all([
    initialScene(),
    gl ? null : asset(sprites ? "sprites.wgsl" : "player.wgsl").then(r => r.text()),
    asset("updates.json").then(r => r.json()).then(feed => updateConfig(canvas.dataset,feed)),
    asset("base.betex").then(r => r.arrayBuffer()),
    asset("base.beaudio").then(r => r.arrayBuffer()).catch(err => console.warn("Audio load failed:", err.message)),
  ]);
  const {uniforms, vertices, maxLayer, behavior} = scene;
  const embedded = decodeTexture(new Uint8Array(baseTexture));
  checkEmbedded(maxLayer, embedded, config);
  if (sprites) checkAtlas(embedded);
  const module = device?.createShaderModule({code});
  const pipeline = gl ? null : await device.createRenderPipelineAsync(sprites ? {
    layout:"auto",
    vertex:{module, entryPoint:"vertex", buffers:[{arrayStride:32, stepMode:"instance", attributes:[
      {shaderLocation:0, offset:0, format:"float32x4"},
      {shaderLocation:1, offset:16, format:"float32x4"},
    ]}]},
    fragment:{module, entryPoint:"fragment", targets:[{format, blend:{
      color:{srcFactor:"src-alpha",dstFactor:"one-minus-src-alpha"},
      alpha:{srcFactor:"one",dstFactor:"one-minus-src-alpha"},
    }}]},
    primitive:{topology:"triangle-list", cullMode:"none"},
  } : {
    layout: "auto",
    vertex: {module, entryPoint: "vertex", buffers: [{arrayStride: 44, attributes: [
      {shaderLocation: 0, offset: 0, format: "float32x3"},
      {shaderLocation: 1, offset: 12, format: "float32x3"},
      {shaderLocation: 2, offset: 24, format: "float32"},
      {shaderLocation: 3, offset: 28, format: "float32x3"},
      {shaderLocation: 4, offset: 40, format: "float32"},
    ]}]},
    fragment: {module, entryPoint: "fragment", targets: [{format}]},
    primitive: {topology: "triangle-list", cullMode: "back"},
    depthStencil: {format: "depth24plus", depthWriteEnabled: true, depthCompare: "less"},
  });
  // Pair each allocation and upload with its error scopes before yielding; BE2 and
  // BE3 can arrive together, and neither may consume the other's device errors.
  async function stage(create, upload) {
    device.pushErrorScope("validation");
    device.pushErrorScope("out-of-memory");
    let resource;
    try {
      resource = create();
      return upload(resource);
    } catch (err) {
      resource?.destroy();
      throw err;
    } finally {
      const errors = await Promise.all([device.popErrorScope(), device.popErrorScope()]);
      if (errors.some(Boolean)) {
        resource?.destroy();
        throw Error(errors.find(Boolean).message);
      }
    }
  }
  function upload(data) {
    if (gl) return gl.upload(data);
    return stage(
      () => device.createBuffer({size: data.byteLength, usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST}),
      buffer => { device.queue.writeBuffer(buffer, 0, data); return buffer; },
    );
  }
  const batch = sprites ? new Float32Array(8192) : null;
  let count = 0;
  let vbo = sprites ? device?.createBuffer({size:batch.byteLength,usage:GPUBufferUsage.VERTEX|GPUBufferUsage.COPY_DST})
                    : await upload(vertices);
  const ubo = device?.createBuffer({size: sprites ? 8 : uniforms.byteLength, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
  const sampler = sprites || gl ? null : device.createSampler({
    addressModeU: "repeat", addressModeV: "repeat", magFilter: "linear", minFilter: "linear",
  });
  // sprites.wgsl always declares HD layer bindings; browsers without HD packs
  // bind a 1x1 white layer so the sampler stays complete.
  let hdSampler = null, hdFallback = null;
  if (sprites && !gl) {
    hdSampler = device.createSampler({
      addressModeU: "clamp-to-edge", addressModeV: "clamp-to-edge", magFilter: "linear", minFilter: "linear",
    });
    hdFallback = device.createTexture({size: [1, 1, 1], format: "rgba8unorm",
      usage: GPUTextureUsage.COPY_DST | GPUTextureUsage.TEXTURE_BINDING});
    device.queue.writeTexture({texture: hdFallback}, new Uint8Array([255, 255, 255, 255]),
      {bytesPerRow: 4, rowsPerImage: 1}, [1, 1, 1]);
  }
  function uploadTexture({width, height, layers, pixels}) {
    if (sprites) checkAtlas({width,height,layers});
    if (gl) return gl.uploadTexture({width,height,layers,pixels});
    const size = [width, height, layers];
    return stage(
      () => device.createTexture({size, format: "rgba8unorm",
        usage: GPUTextureUsage.COPY_DST | GPUTextureUsage.TEXTURE_BINDING}),
      texture => {
        device.queue.writeTexture({texture}, pixels, {bytesPerRow: width * 4, rowsPerImage: height}, size);
        const group = device.createBindGroup({layout: pipeline.getBindGroupLayout(0), entries: [
          {binding: 0, resource: {buffer: ubo}},
          {binding: 1, resource: texture.createView({dimension:sprites ? "2d" : "2d-array"})},
          ...(sprites
            ? [{binding: 2, resource: hdFallback.createView({dimension: "2d-array"})},
               {binding: 3, resource: hdSampler}]
            : [{binding: 2, resource: sampler}]),
        ]});
        return {texture, group};
      },
    );
  }
  const textureRuntime = createTextureRuntime({
    upload: uploadTexture,
    destroy: item => { item?.texture?.destroy?.(); },
    onSwap: () => { schedule(); },
  });
  await textureRuntime.swap(embedded, "0", false);
  let detail = textureRuntime.current;
  let textureVersion = "0";
  const watchAssets = new URLSearchParams(location.search).get("watch") === "assets";
  let assetPollAt = 0;
  if (watchAssets) {
    assetCache.watch("base.betex", async (path, bytes) => {
      try {
        const next = decodeTexture(bytes);
        checkEmbedded(maxLayer, next, config);
        if (sprites) checkAtlas(next);
        const uploaded = await uploadTexture(next);
        if (textureRuntime.replace(uploaded, String(textureRuntime.generation + 1))) {
          detail = textureRuntime.current;
          textureVersion = String(textureRuntime.generation);
        }
      } catch (error) {
        console.warn("Texture refresh rejected:", error.message);
      }
    });
  }

  let depth, last, request, elapsed = 0, activeVersion = "0", sceneVersion = "0";
  const audio = audioPlayer(canvas, new Uint8Array(baseAudio));
  const project = await projectControls(audio,uniforms);
  const drawParticles = gl ? null : await project?.particles?.createPass(device,format);
  if (volume && !project) throw Error("Invalid Web post processing marker");
  if (volume && !gl) post = await postModule.createPost(device,format,volume);
  if (config?.bundle) Object.assign(config,{sprites,hasParticles:!!project?.particles});
  let ready = !(project && config?.bundle);
  const reduced = !project && matchMedia("(prefers-reduced-motion: reduce)").matches;
  let paused = reduced, tint = -1;
  const machine = new Behavior();
  if (!sprites) machine.activate(behavior);
  function label() {
    if (project) return;
    canvas.setAttribute("aria-label",machine.table
      ? "BlackEngine 3D 场景，点按或空格执行主动作，右键或数字 2 执行辅助动作"
      : "BlackEngine 3D 场景，点按或空格暂停和继续，右键或数字 2 播放辅助音效");
  }
  label();
  const schedule = () => {
    if (ready && !failed && !request) request = requestAnimationFrame(render);
  };
  const aspect = canvas.width / canvas.height;
  function resize() {
    const limit = Math.min(8192, gl ? gl.limit : device.limits.maxTextureDimension2D);
    const physical = canvas.getBoundingClientRect().width * devicePixelRatio;
    const width = Math.min(limit, limit * aspect, physical);
    canvas.width = Math.max(1, Math.round(width));
    canvas.height = Math.max(1, Math.round(width / aspect));
    if (sprites) {
      uniforms[0] = canvas.width;
      uniforms[1] = canvas.height;
      count = 0;
      schedule();
      return;
    }
    uniforms[21] = canvas.height / canvas.width;
    uniforms[25] = project && canvas.height > canvas.width ? canvas.width / canvas.height : 1;
    if (gl) { schedule(); return; }
    depth?.destroy();
    depth = device.createTexture({
      size: [canvas.width, canvas.height], format: "depth24plus", usage: GPUTextureUsage.RENDER_ATTACHMENT,
    });
    schedule();
  }
  function render(now) {
    request = null;
    if (failed || document.hidden) return;
    if (watchAssets && now >= assetPollAt) {
      assetPollAt = now + 1000;
      assetCache.pollWatches().catch(() => {});
    }
    try {
      const dt = paused || document.hidden || last === undefined ? 0 : Math.max(0,now-last);
      const ticks = project?.advance(dt);
      let refreshed = false;
      if (sprites) {
        if (!count || ticks) {
          count = project.batch(canvas.width,canvas.height,batch);
          if (gl) refreshed = true;
          else device.queue.writeBuffer(vbo,0,batch,0,count*8);
        }
      } else if (machine.table) {
        machine.advance(dt);
        const row = machine.row;
        uniforms[22] = machine.phase * Math.PI / 180;
        uniforms[23] = row.rgb < 0 ? tint : row.rgb;
        uniforms[24] = row.lift / 1000;
      } else {
        // Match player_geometry.player_yaw: one degree per 60 Hz tick.
        elapsed = (elapsed + dt) % 6000;
        uniforms[22] = Math.floor(elapsed * 60 / 1000) * Math.PI / 180;
        uniforms[23] = tint;
        uniforms[24] = 0;
      }
      last = document.hidden ? undefined : now;
      if (gl) {
        gl.draw({uniforms,vbo,detail,batch:refreshed ? batch : null,count,
          width:canvas.width,height:canvas.height,particles:project?.particles});
      } else {
        device.queue.writeBuffer(ubo, 0, uniforms, 0, sprites ? 2 : uniforms.length);
        const encoder = device.createCommandEncoder();
        const canvasView = context.getCurrentTexture().createView();
        const pass = encoder.beginRenderPass({
          colorAttachments: [{
            view: post ? post.target(canvas.width,canvas.height) : canvasView,
            clearValue: [21/255, 33/255, 56/255, 1], loadOp: "clear", storeOp: "store",
          }],
          depthStencilAttachment: sprites ? undefined : {
            view: depth.createView(), depthClearValue: 1, depthLoadOp: "clear", depthStoreOp: "discard",
          },
        });
        pass.setPipeline(pipeline);
        pass.setVertexBuffer(0, vbo);
        pass.setBindGroup(0, detail.group);
        if (sprites) pass.draw(6,count);
        else pass.draw(vbo.size / 44);
        drawParticles?.(pass,canvas.width,canvas.height,uniforms);
        pass.end();
        // CSS fits the canvas to the page, so the full drawable is the picture.
        post?.draw(encoder,canvasView);
        device.queue.submit([encoder.finish()]);
      }
      if (!sprites && canvas.dataset.behavior !== String(machine.id)) canvas.dataset.behavior = String(machine.id);
      if (canvas.dataset.version !== activeVersion) canvas.dataset.version = activeVersion;
      if (canvas.dataset.textureVersion !== textureVersion) canvas.dataset.textureVersion = textureVersion;
      if (canvas.dataset.sceneVersion !== sceneVersion) {
        canvas.dataset.sceneVersion = sceneVersion;
        if (!sprites) canvas.dataset.triangles = String(vbo.size / 132);
      }
      const state = paused ? "paused" : "playing";
      if (canvas.dataset.state !== state) {
        canvas.dataset.state = state;
        status.hidden = true;
      }
      if (!paused) schedule();
    } catch (error) { fail(error); }
  }
  function action(event) {
    if (project || document.hidden || failed) return;
    audio.play(event);
    if (machine.table) machine.input(event);
    else if (event === 1) { paused = !paused; last = undefined; }
    else return;
    schedule();
  }
  canvas.addEventListener("click", event => {
    if (event.isTrusted) action(1);
  });
  canvas.addEventListener("contextmenu", event => {
    event.preventDefault();
    if (event.isTrusted) action(2);
  });
  document.addEventListener("keydown", event => {
    if (project || !event.isTrusted || event.repeat || event.altKey || event.ctrlKey || event.metaKey) return;
    if (event.code === "Space") { event.preventDefault(); action(1); }
    if (event.code === "Digit2" || event.code === "Numpad2") action(2);
  });
  document.addEventListener("visibilitychange", () => {
    last = undefined;
    if (!document.hidden) schedule();
  });
  window.addEventListener("pagehide", event => {
    last = undefined;
    if (!event.persisted) { post?.destroy(); gl?.destroy(); }
  });
  resize();
  window.addEventListener("resize", resize);
  const updates=watchUpdates(config, (version, rgb) => {
    tint = rgb;
    activeVersion = String(version);
    schedule();
  }, async (version, values, cold) => {
    // BE2 remains authenticated tooling data in 2D, never drawn or simulated.
    if (sprites) return accepted => {
      if (accepted && !failed) { sceneVersion = String(version); schedule(); }
    };
    const table = readBehavior(values);
    const next = await upload(values.subarray(table ? VERTEX_OFFSET : 21));
    return accepted => {
      if (!accepted || failed) { next.destroy(); return; }
      const old = vbo;
      vbo = next;
      uniforms.set(values.subarray(0, 21)); // Preserve aspect, animation and independent BE1 override.
      if (table || machine.table) {
        if (!machine.activate(table,cold)) {
          last = undefined;
          elapsed = 0;
          paused = reduced;
        }
        label();
      }
      sceneVersion = String(version);
      old.destroy();
      schedule();
    };
  }, async (version, data) => {
    // A new signed version may point to the texture already resident on this device.
    const next = data && await uploadTexture(data);
    return accepted => {
      if (!accepted || failed) { next?.texture?.destroy?.(); return; }
      if (next) {
        textureRuntime.replace(next, String(version), false);
        detail = textureRuntime.current;
      }
      textureVersion = String(version);
      schedule();
    };
  }, audio.prepare, (version,speed,settings,reuse)=>{
    if (failed || !project || (settings?.[0] && !project.particles)) throw Error("unsupported project settings");
    const finish=project.particles?.prepare(settings);
    return accepted=>{
      if (!accepted) { finish?.(false); return; }
      try { project.speed(speed); }
      catch (err) { finish?.(false); throw err; }
      finish?.(true);
      if (reuse) {
        activeVersion=sceneVersion=textureVersion=canvas.dataset.audioVersion=String(version);
        schedule();
      }
    };
  }, ()=>!failed).catch(err => console.warn("Updates disabled:", err.message));
  // Wait for the local restore decision, never for network I/O. No project
  // frame may advance with baked settings while a saved project bundle is being verified.
  if (!ready) { await updates;ready=true;schedule(); }
}

start().catch(fail);
