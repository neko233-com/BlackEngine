import {Logger} from "./logger.mjs";
import {geometryPages, bakedGeometry, checkAtlas, checkEmbedded, decodeTexture, geometry, sceneLimit} from "./geometry.mjs";
import {download, sha256, updateConfig, watchUpdates} from "./updates.mjs";
import {audioPlayer} from "./audio.mjs";
import {installMedia} from "./media.mjs";
import {Behavior, readBehavior, VERTEX_OFFSET} from "./behavior.mjs";

import {browserGraphics} from "./graphics.mjs";
import {createAssetLoader, createAssetDispatcher} from "./asset_cache.mjs";
import {createTextureRuntime} from "./texture_runtime.mjs";

let canvas = document.querySelector("canvas");
let gl;
const sprites = canvas.hasAttribute("data-sprites");
const status = document.querySelector("output");
let failed = false;
let post;
let presentation;

function fail(error) {
  if (failed) return;
  failed = true;
  presentation?.close();
  post?.destroy();
  gl?.destroy();
  status.textContent = "BlackEngine " + (canvas.dataset.graphics || "Web") + ": " + error.message;
  status.hidden = false;
  canvas.dataset.state = "failed";
  Logger.error(error);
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

function lightBasisOf(dir) {
  const n = Math.hypot(...dir);
  const toward = dir.map(v => v / n);
  const forward = toward.map(v => -v);
  let right = [forward[1] * 0 - forward[2] * 1, forward[2] * 0 - forward[0] * 0, forward[0] * 1 - forward[1] * 0];
  const rn = Math.hypot(...right);
  right = rn > 0.000001 ? right.map(v => v / rn) : [1, 0, 0];
  const up = [right[1] * forward[2] - right[2] * forward[1],
    right[2] * forward[0] - right[0] * forward[2],
    right[0] * forward[1] - right[1] * forward[0]];
  const un = Math.hypot(...up);
  return {toward, forward, right, up: up.map(v => v / un)};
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

let gameBytes;
async function gameBinary() {
  if (gameBytes) return gameBytes;
  const digest = canvas.dataset.game;
  if (!/^[0-9a-f]{64}$/.test(digest)) throw Error("invalid Wang game digest");
  const bytes = await download("gameplay.wasm",32*1024*1024);
  if (await sha256(bytes) !== digest) throw Error("gameplay.wasm digest mismatch");
  return gameBytes = bytes;
}

async function projectControls(audio,uniforms) {
  if (canvas.dataset.game === undefined && !sprites) return;
  const bytes = await gameBinary();
  gameBytes = undefined;
  const {createGame, controls} = await import("./game.mjs");
  return controls(await createGame(bytes,sprites),canvas,audio,uniforms.subarray(28),sprites);
}

async function startupLoader() {
  const {preload,game} = canvas.dataset;
  // Standalone, unpackaged scene fixtures have no Wang bundle.
  if (preload === undefined) return {run: items => Promise.all(items.map(item => item.run())), close() {}};
  if (!/^[0-9a-f]{64}$/.test(preload)) throw Error("invalid Wang preload digest");
  const [payload, binary] = await Promise.all([
    download("preload.json", 1024*1024),
    game === undefined ? assetCache.load("wang_wasm.wasm") : gameBinary(),
  ]);
  if (await sha256(payload) !== preload) throw Error("preload.json digest mismatch");
  // Reuse the verified gameplay runtime without loading gameplay into the asset VM.
  const runtime = game === undefined ? binary : (await import("./gameplay.mjs")).splitBundle(binary).wasm;
  return createAssetDispatcher(runtime, payload);
}

async function start() {
  const preferred = new URLSearchParams(location.search).get("graphics") ?? canvas.dataset.graphicsBackend ?? "auto";
  const qualityName = canvas.dataset.quality;
  if (qualityName !== undefined && !["low", "medium", "high", "ultra"].includes(qualityName)) {
    throw Error("Invalid quality tier: " + qualityName);
  }
  let qualityScale = qualityName === "low" ? 0.67 : qualityName === "medium" ? 0.75 : 1;
  const vsmOn = !!navigator.gpu && (qualityName === "high" || qualityName === "ultra" || canvas.dataset.vsm !== undefined);
  const smooth3D = !sprites && qualityName !== "low" && qualityName !== "medium";
  const [graphics, loader] = await Promise.all([browserGraphics(canvas,navigator.gpu,preferred), startupLoader()]);
  const {device,context,format} = graphics;
  canvas = graphics.canvas;
  const media=await installMedia(canvas,canvas.hasAttribute("data-media") ? await asset("be-media.json").then(r=>r.json()) : null);
  canvas.dataset.graphics = graphics.backend;
  if (graphics.reason) {
    canvas.dataset.graphicsFallback = graphics.reason;
    Logger.info("WebGPU unavailable, using WebGL2:", graphics.reason);
  }
  if (device) {
    device.lost.then(info => fail(Error("GPU 设备断开，请刷新页面。" + info.message)));
    device.addEventListener("uncapturederror", event => fail(event.error));
  }
  let volume = null, postModule;
  if (canvas.dataset.post !== undefined || (device && canvas.dataset.presentation !== undefined)) {
    postModule = await import("./post.mjs");
  }
  if (canvas.dataset.post !== undefined) {
    volume = postModule.validatePost(JSON.parse(canvas.dataset.post));
    if (!volume.enabled) throw Error("Invalid Web post processing marker");
  }
  if (!device) {
    const {createWebGL2} = await import("./webgl2.mjs");
    gl = await createWebGL2(canvas,sprites,fail,volume,smooth3D);
  }
  let vsm = null, vsmFrame = 0, vsmBox = null, computeGi = null, giDenoise = null;
  const useVsm = vsmOn && !gl && !sprites;
  const [scene, code, config, baseTexture, baseAudio] = await loader.run([
    {priority: 2, run: initialScene},
    {priority: 1, run: () => gl ? null : asset(sprites ? "sprites.wgsl" : useVsm ? "player_vsm.wgsl" : "player.wgsl").then(r => r.text())},
    {priority: 3, run: () => asset("updates.json").then(r => r.json()).then(feed => updateConfig(canvas.dataset,feed))},
    {priority: 1, run: () => asset("base.betex").then(r => r.arrayBuffer())},
    {speculative: true, run: () => asset("base.beaudio").then(r => r.arrayBuffer()).catch(err => Logger.warn("Audio load failed:", err.message))},
  ]);
  const {uniforms, vertices, maxLayer, behavior} = scene;
  if (useVsm) {
    const {createVirtualShadowMap3D} = await import("./virtual_shadow_map_3d.mjs");
    const sun = new Float32Array(uniforms.subarray(16, 19));
    const len = Math.hypot(sun[0], sun[1], sun[2]);
    const dir = len > 0.0001 ? [sun[0] / len, sun[1] / len, sun[2] / len] : undefined;
    vsm = await createVirtualShadowMap3D(device, format, dir ? lightBasisOf(dir) : undefined);
    const {createRtAccel} = await import("./rt_accel.mjs");
    const probes = qualityName === "ultra" ? 864 : 256;
    computeGi = await createRtAccel(device, vertices, {
      probes, rays: 16, boundsMin: [-2.5, -1.0, -2.5], boundsMax: [2.5, 2.5, 2.5],
      sun: dir || [0.35, 0.9, 0.25],
    });
    const [probe, denoise] = await loader.run([
      {run: () => asset("rt_probe.wgsl").then(r => r.text())},
      {run: () => asset("temporal_gi.wgsl").then(r => r.text())},
    ]);
    const probeMod = device.createShaderModule({code: probe});
    const denoiseMod = device.createShaderModule({code: denoise});
    const rtPipeline = await device.createComputePipelineAsync({layout:"auto", compute:{module:probeMod, entryPoint:"main"}});
    const giDenoisePipeline = await device.createComputePipelineAsync({layout:"auto", compute:{module:denoiseMod, entryPoint:"main"}});
    const giCurrent = device.createBuffer({size:probes*32, usage:GPUBufferUsage.STORAGE});
    const giHistory = device.createBuffer({size:probes*32, usage:GPUBufferUsage.STORAGE});
    const giTParams = device.createBuffer({size:16, usage:GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
    const rtBind = device.createBindGroup({layout:rtPipeline.getBindGroupLayout(0), entries:[
      {binding:0, resource:{buffer:computeGi.paramsBuffer}},
      {binding:1, resource:{buffer:computeGi.nodeBuffer}},
      {binding:2, resource:{buffer:computeGi.indexBuffer}},
      {binding:3, resource:{buffer:computeGi.triBuffer}},
      {binding:4, resource:{buffer:giCurrent}},
    ]});
    const denoiseBind = device.createBindGroup({layout:giDenoisePipeline.getBindGroupLayout(0), entries:[
      {binding:0, resource:{buffer:giTParams}},
      {binding:1, resource:{buffer:giCurrent}},
      {binding:2, resource:{buffer:giHistory}},
    ]});
    giDenoise = {rtPipeline, giDenoisePipeline, rtBind, denoiseBind, giTParams, giHistory, giCurrent, probes};
    canvas.dataset.giProbes = String(probes);
    canvas.dataset.giBvhNodes = String(computeGi.bvh.nodes.length);
  }
  const embedded = decodeTexture(new Uint8Array(baseTexture));
  checkEmbedded(maxLayer, embedded, config);
  if (sprites) checkAtlas(embedded);
  const module = device?.createShaderModule({code});
  const vsmLayout = useVsm ? device.createBindGroupLayout({entries: [
    {binding: 0, visibility: GPUShaderStage.VERTEX, buffer: {type: "uniform"}},
    {binding: 1, visibility: GPUShaderStage.FRAGMENT, texture: {sampleType: "float", viewDimension: "2d-array"}},
    {binding: 2, visibility: GPUShaderStage.FRAGMENT, sampler: {type: "filtering"}},
    {binding: 3, visibility: GPUShaderStage.FRAGMENT, buffer: {type: "uniform"}},
    {binding: 4, visibility: GPUShaderStage.FRAGMENT, texture: {sampleType: "depth"}},
    {binding: 5, visibility: GPUShaderStage.FRAGMENT, buffer: {type: "read-only-storage"}},
    {binding: 6, visibility: GPUShaderStage.FRAGMENT, buffer: {type: "uniform"}},
    {binding: 7, visibility: GPUShaderStage.FRAGMENT, buffer: {type: "read-only-storage"}},
  ]}) : null;
  // On high-density screens the drawable already supersamples logical pixels.
  const samples = smooth3D && (devicePixelRatio < 1.5 || qualityName==="ultra") ? 4 : 1;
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
    layout: vsm ? device.createPipelineLayout({bindGroupLayouts: [vsmLayout]}) : "auto",
    multisample: {count:samples},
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
  // Optional virtual-geometry cluster path: baked VGSP/VGG1 assets when
  // exported with -VirtualGeometry, otherwise multi-level live clusters built
  // from the decoded BEM3 VBO on high/ultra tiers. Both use compute cull with
  // tile visibility-mask feedback and a deferred visibility buffer.
  let virtualGeometry = null, virtualGeometryFrameCamera = null, visibilityBuffer = null, frameViewProj = null;
  let liveClusterBuilder = null;
  async function initClusterPath(clusters, geometry, cameraFn, maskShader, vbShader) {
    const vg = await import("./virtual_geometry.mjs");
    frameViewProj = vg.frameViewProj;
    const vb = await import("./visibility_buffer.mjs");
    virtualGeometry = await vg.createVirtualGeometryPipeline(device, format, await asset("virtual-geometry.wgsl").then(r => r.text()), {baked: true});
    virtualGeometry.upload(clusters, geometry);
    virtualGeometryFrameCamera = cameraFn;
    visibilityBuffer = await vb.createVisibilityBuffer(device, format, vbShader,
      {width: canvas.width, height: canvas.height, cameraBuffer: virtualGeometry.uniform,
        visibleIds: virtualGeometry.buffers.ids});
    await virtualGeometry.attachMask(maskShader, visibilityBuffer.maskParams, visibilityBuffer.maskBuffer, virtualGeometry.uniform);
    canvas.dataset.visibilityBuffer = "1";
    canvas.dataset.vgMaskFeedback = "1";
    canvas.dataset.vgClusters = String(clusters.length);
    canvas.dataset.vgTriangles = String(geometry.indexCount ? geometry.indexCount / 3 : geometry.indices.length / 3);
  }
  if (device && canvas.dataset.virtualGeometry !== undefined) {
    const vg = await import("./virtual_geometry.mjs");
    const manifest = JSON.parse(await asset("virtual-geometry.json").then(r => r.text()));
    const loadPage = async id => new Uint8Array(await asset(`page-${id}.vgp`).then(r => r.arrayBuffer()));
    const [baked, geometryBytes, vbShader, maskShader] = await loader.run([
      {run: () => vg.loadBakedClusters(manifest, loadPage, {geometry: true, concurrency: 1})},
      {run: () => asset("virtual-geometry.bin").then(r => r.arrayBuffer()).then(b => new Uint8Array(b))},
      {run: () => asset("visibility_buffer.wgsl").then(r => r.text())},
      {run: () => asset("virtual-geometry-cull-mask.wgsl").then(r => r.text())},
    ]);
    await initClusterPath(baked.clusters, vg.decodeGeometry(geometryBytes), vg.frameCamera, maskShader, vbShader);
    canvas.dataset.vgPages = String(baked.reports.length);
    canvas.dataset.vgLive = "0";
  } else if (device && !sprites && useVsm && canvas.dataset.geometryPages === undefined) {
    // The separate live-cluster visualization is an overlay. A paged Player
    // already draws its scene with the original materials and pose bindings.
    const live = await import("./live_clusters.mjs");
    const [vbShader, maskShader] = await loader.run([
      {run: () => asset("visibility_buffer.wgsl").then(r => r.text())},
      {run: () => asset("virtual-geometry-cull-mask.wgsl").then(r => r.text())},
    ]);
    const built = live.buildLiveClusters(vertices);
    liveClusterBuilder = live;
    const cameraFn = (c, aspect) => live.cameraFromViewProj(uniforms.subarray(0, 16), aspect);
    await initClusterPath(built.clusters, built.geometry, cameraFn, maskShader, vbShader);
    canvas.dataset.vgLive = "1";
    canvas.dataset.vgLevels = String(built.levels);
  }
  loader.close();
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
    return geometryPages(data, page => {
      if (gl) return gl.upload(page);
      const buffer = device.createBuffer({size:page.byteLength, usage:GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST});
      try { device.queue.writeBuffer(buffer,0,page); return buffer; }
      catch (error) { buffer.destroy(); throw error; }
    });
  }
  const batch = sprites ? new Float32Array(8192) : null;
  let count = 0;
  let vbo = sprites ? device?.createBuffer({size:batch.byteLength,usage:GPUBufferUsage.VERTEX|GPUBufferUsage.COPY_DST})
                    : await upload(vertices);
  function updateCasters(stream) {
    if (!vsm) return;
    const casters = new Float32Array(stream.length / 11 * 3);
    for (let i = 0, j = 0; i < stream.length; i += 11) {
      casters[j++] = stream[i]; casters[j++] = stream[i+1]; casters[j++] = stream[i+2];
    }
    vsmBox = vsm.setCasterTriangles(casters);
    canvas.dataset.vsmCasters = String(casters.length / 9);
    delete canvas.dataset.vsmDirty;
  }
  updateCasters(vertices);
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
            : [{binding: 2, resource: sampler},
               ...(vsm ? [
                 {binding: 3, resource: {buffer: vsm.sceneUniform}},
                 {binding: 4, resource: vsm.atlasView},
                 {binding: 5, resource: {buffer: vsm.pageTableBuffer}},
                 {binding: 6, resource: {buffer: computeGi.paramsBuffer}},
                 {binding: 7, resource: {buffer: giDenoise ? giDenoise.giHistory : computeGi.probeBuffer}},
               ] : [])]),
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
        Logger.warn("Texture refresh rejected:", error.message);
      }
    });
  }

  let depth, msaa, last, request, elapsed = 0, activeVersion = "0", sceneVersion = "0", firstFrameLogged=false;
  let frames=0, sampleStart, resized=false;
  const audio = audioPlayer(canvas, new Uint8Array(baseAudio));
  const project = await projectControls(audio,uniforms);
  const drawParticles = gl ? null : await project?.particles?.createPass(device,format,samples);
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
  if (canvas.dataset.presentation !== undefined) {
    if (!device || !project) {
      canvas.dataset.presentationError = "Signed presentation requires a WebGPU project player";
    } else try {
      const {createPresentation} = await import("./presentation-render.mjs");
      presentation = await createPresentation({canvas,device,format,postModule,wake:schedule,uniformSize:uniforms.length,
        replacePost(next) { post?.destroy(); post=next; }});
      if (failed) { presentation.close(); return; }
    } catch (error) {
      canvas.dataset.presentationError=error.message;
      Logger.warn("Presentation unavailable:",error.message);
    }
  }
  const aspect = canvas.width / canvas.height;
  function resize() {
    presentation?.resize();
    const limit = Math.min(8192, gl ? gl.limit : device.limits.maxTextureDimension2D);
    const physical = canvas.getBoundingClientRect().width * devicePixelRatio * qualityScale;
    const width = Math.min(limit, limit * aspect, physical);
    const w=Math.max(1, Math.round(width)), h=Math.max(1, Math.round(width / aspect));
    if (resized && canvas.width===w && canvas.height===h) return;
    resized=true;
    canvas.width=w;canvas.height=h;
    if (sprites) {
      uniforms[0] = canvas.width;
      uniforms[1] = canvas.height;
      count = 0;
      schedule();
      return;
    }
    visibilityBuffer?.resize(canvas.width, canvas.height);
    uniforms[21] = canvas.height / canvas.width;
    uniforms[25] = project && canvas.height > canvas.width ? canvas.width / canvas.height : 1;
    if (gl) { schedule(); return; }
    depth?.destroy();
    msaa?.destroy();
    if (samples>1) msaa=device.createTexture({
      size:[w,h],format,sampleCount:samples,usage:GPUTextureUsage.RENDER_ATTACHMENT,
    });
    depth = device.createTexture({
      size: [w,h], format: "depth24plus", sampleCount:samples, usage: GPUTextureUsage.RENDER_ATTACHMENT,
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
      if (media.video && firstFrameLogged) {
        // A full-screen movie obscures the game. Don't burn GPU time or
        // accumulate ticks to replay on dismissal.
        last=sampleStart=undefined;frames=0;schedule();return;
      }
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
      const sceneUniforms = presentation ? presentation.frame(uniforms,ticks,project.presentationSignals(),
        Math.trunc(uniforms[29]),sprites) : uniforms;
      const pages = sprites ? null : vbo.select(sceneUniforms);
      if (pages) {
        canvas.dataset.geometryResident=String(vbo.resident);
        canvas.dataset.geometryVisible=String(pages.length);
      }
      if (gl) {
        gl.draw({uniforms,vbo,pages,detail,batch:refreshed ? batch : null,count,
          width:canvas.width,height:canvas.height,particles:project?.particles});
      } else {
        device.queue.writeBuffer(ubo, 0, sceneUniforms, 0, sprites ? 2 : sceneUniforms.length);
        const encoder = device.createCommandEncoder();
        if (computeGi && giDenoise && (canvas.dataset.giFrame === undefined || (ticks && vsmFrame % 30 === 0))) {
          const sun = uniforms.subarray(16, 19);
          const len = Math.hypot(sun[0], sun[1], sun[2]);
          const sunDir = len > 0.0001 ? [sun[0]/len, sun[1]/len, sun[2]/len] : [0.35, 0.9, 0.25];
          device.queue.writeBuffer(computeGi.paramsBuffer, 0, computeGi.pack(sunDir));
          device.queue.writeBuffer(giDenoise.giTParams, 0,
            new Uint32Array([giDenoise.probes, canvas.dataset.giFrame === undefined ? 65536 : 16384, 0, 0]));
          const rp = encoder.beginComputePass();
          rp.setPipeline(giDenoise.rtPipeline); rp.setBindGroup(0, giDenoise.rtBind);
          rp.dispatchWorkgroups(Math.ceil(giDenoise.probes / 64)); rp.end();
          const dp = encoder.beginComputePass();
          dp.setPipeline(giDenoise.giDenoisePipeline); dp.setBindGroup(0, giDenoise.denoiseBind);
          dp.dispatchWorkgroups(Math.ceil(giDenoise.probes / 64)); dp.end();
          canvas.dataset.giFrame = String((Number(canvas.dataset.giFrame) || 0) + 1);
          canvas.dataset.giTriangles = String(computeGi.bvh.triangles);
        }
        if (vsm && (!sprites && !paused || canvas.dataset.vsmDirty === undefined)) {
          const stats = vsm.renderDepth(encoder, {
            keys: [4, 5, 6, 7], frame: ++vsmFrame,
            casterBox: canvas.dataset.vsmDirty === undefined || vsmFrame % 30 === 0 ? vsmBox : null,
          });
          canvas.dataset.vsmDirty = String(stats.dirty);
          canvas.dataset.vsmResident = String(stats.resident);
          canvas.dataset.vsmRedraws = String(stats.redraws);
        }
        const canvasView = context.getCurrentTexture().createView();
        const sceneView = post ? post.target(canvas.width,canvas.height) : canvasView;
        const pass = encoder.beginRenderPass({
          colorAttachments: [{
            view: msaa ? msaa.createView() : sceneView, resolveTarget: msaa ? sceneView : undefined,
            clearValue: [21/255, 33/255, 56/255, 1], loadOp: "clear", storeOp: msaa ? "discard" : "store",
          }],
          depthStencilAttachment: sprites ? undefined : {
            view: depth.createView(), depthClearValue: 1, depthLoadOp: "clear", depthStoreOp: "discard",
          },
        });
        pass.setPipeline(pipeline);
        pass.setBindGroup(0, detail.group);
        if (sprites) { pass.setVertexBuffer(0,vbo); pass.draw(6,count); }
        else for (const page of pages) {
          pass.setVertexBuffer(0,page);
          pass.draw(page.size / 44);
        }
        drawParticles?.(pass,canvas.width,canvas.height,sceneUniforms);
        pass.end();
        if (virtualGeometry && visibilityBuffer && sceneUniforms===uniforms) {
          const vgCamera = virtualGeometryFrameCamera(virtualGeometry.clusters, canvas.width / canvas.height);
          if (vgCamera) {
            virtualGeometry.encodeCull(encoder, {camera: vgCamera, limit: 1.0e12});
            visibilityBuffer.encode(encoder, {
              vg: virtualGeometry, cameraData: frameViewProj(vgCamera),
              targetView: sceneView, load: true,
            });
            canvas.dataset.vgVisible = String(virtualGeometry.count);
          }
        }
        // CSS fits the canvas to the page, so the full drawable is the picture.
        post?.draw(encoder,canvasView);
        presentation?.draw(encoder,canvasView);
        device.queue.submit([encoder.finish()]);
      }
      if (sampleStart===undefined) sampleStart=now;
      else frames++;
      if (now-sampleStart>=1000) {
        canvas.dataset.fps=String(Math.round(1000*frames/(now-sampleStart)));
        sampleStart=now;frames=0;
      }
      if (!firstFrameLogged) {
        firstFrameLogged=true;
        Logger.info("BlackEngine frame rendered");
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
    } catch (error) { virtualGeometry?.destroy(); fail(error); }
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
    last = sampleStart = undefined;frames=0;
    if (!document.hidden) schedule();
  });
  window.addEventListener("pagehide", event => {
    last = undefined;
    if (!event.persisted) { depth?.destroy(); msaa?.destroy(); presentation?.close(); post?.destroy(); gl?.destroy(); }
  });
  resize();
  window.addEventListener("resize", resize);
  function watchDensity() {
    matchMedia(`(resolution: ${devicePixelRatio}dppx)`).addEventListener("change",()=>{
      resize();watchDensity();
    },{once:true});
  }
  watchDensity();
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
      updateCasters(values.subarray(table ? VERTEX_OFFSET : 21));
      uniforms.set(values.subarray(0, 21)); // Preserve aspect, animation and independent BE1 override.
      if (liveClusterBuilder && virtualGeometry && visibilityBuffer) {
        const built = liveClusterBuilder.buildLiveClusters(values.subarray(table ? VERTEX_OFFSET : 21));
        virtualGeometry.upload(built.clusters, built.geometry);
        virtualGeometry.rebindMask();
        visibilityBuffer.rebind(virtualGeometry.uniform, virtualGeometry.buffers.ids);
        canvas.dataset.vgClusters = String(built.clusters.length);
        canvas.dataset.vgTriangles = String(built.geometry.indexCount / 3);
      }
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
  }, (version,speed,settings,reuse,quality)=>{
    if (failed) throw Error("renderer unavailable for live quality");
    const finish=quality ? (accepted)=>{
      if (!accepted) return;
      const scales=[0.67,0.75,1,1];
      qualityScale=scales[quality.tier] ?? 1;
      canvas.dataset.qualityTier=String(quality.tier);
      canvas.dataset.qualityOverrides=quality.overrides.map(([k,v])=>k+"="+v).join(",");
      canvas.dataset.qualityVersion=String(version);
      resize();
      schedule();
    } : null;
    return accepted=>{ if (finish) finish(accepted); };
  }, ()=>!failed).catch(err => Logger.warn("Updates disabled:", err.message));
  // Wait for the local restore decision, never for network I/O. No project
  // frame may advance with baked settings while a saved project bundle is being verified.
  if (!ready) { await updates;ready=true;schedule(); }
}

start().catch(fail);
