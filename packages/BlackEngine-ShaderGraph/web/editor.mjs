// Interactive ShaderGraph editor + real-time WebGPU preview.
// Every edit compiles through the current Wang Release compiler on the local
// dev server, then re-renders the fragment or PBR G-buffer shader on WebGPU.
const graphCanvas = document.getElementById("graph");
const ctx = graphCanvas.getContext("2d");
const previewCanvas = document.getElementById("preview");
const status = document.getElementById("status");
const selLabel = document.getElementById("sel");
const state = {ready:false, edits:0, compiles:0, selected:0, drag:null, error:"", lastPixels:[], mode:"fragment"};
window.__shaderGraphEditor = state;

let documentText, graph, layout, undoStack = [];
let device, context, format, pipeline, bindGroup, materialBuffer, texture, sampler, target;
let dragging = false, grabX = 0, grabY = 0;

const NODE_W = 118, NODE_H = 38;
const CHECKER = new Uint8Array(4 * 4 * 4);
for (let y = 0; y < 4; y++) for (let x = 0; x < 4; x++) {
  const o = (y * 4 + x) * 4, v = (x + y) % 2 === 0 ? 220 : 60;
  CHECKER[o] = v; CHECKER[o + 1] = v; CHECKER[o + 2] = v; CHECKER[o + 3] = 255;
}

function loadDocument(obj) {
  graph = structuredClone(obj.graph || obj);
  const rows = (obj.layout?.nodes || graph.nodes.map((n, i) => ({id:n.id, x:(i % 8) * 148, y:Math.floor(i / 8) * 64})));
  layout = {format:"be.shadergraph.layout/1", nodes:rows};
}

async function initGpu() {
  const adapter = await navigator.gpu.requestAdapter();
  device = await adapter.requestDevice();
  device.addEventListener("uncapturederror", e => { state.error = e.error.message; status.textContent = "gpu error: " + state.error; });
  format = navigator.gpu.getPreferredCanvasFormat();
  const preview2d = previewCanvas.getContext("2d");
  window.__shaderGraphEditor.preview2d = preview2d;
  materialBuffer = device.createBuffer({size:16, usage:GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
  device.queue.writeBuffer(materialBuffer, 0, new Float32Array([0.5, 0, 0, 0]));
  texture = device.createTexture({size:[4,4], format:"rgba8unorm", usage:GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST});
  device.queue.writeTexture({texture}, CHECKER, {bytesPerRow:16}, [4,4]);
  sampler = device.createSampler({magFilter:"linear", minFilter:"linear"});
  target = device.createTexture({size:[256,256], format, usage:GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC});
}

const FRAGMENT_SHADER = "@fragment fn fragment(input: FragmentInput) -> @location(0) vec4<f32> {";

async function compileAndRender() {
  try {
    const url = state.mode === "pbr" ? "/compile-pbr" : "/compile";
    const payload = state.mode === "pbr"
      ? {format:"be.shadergraph.pbr/1", name:"GuiPbr",
         vertex:{format:"be.shadergraph/1", name:"Flat", nodes:[
           {id:1,kind:"Scalar",value:0},{id:2,kind:"Output",color:1}]},
         g_buffer:{base_color:graph, metallic:250, roughness:420, normal:1000, emissive:0}}
      : graph;
    const res = await (await fetch(url, {method:"POST", body:JSON.stringify(payload)})).json();
    if (!res.ok) throw Error(res.error || "compile rejected");
    const entry = state.mode === "pbr" ? "fragment_main" : "fragment";
    let wgsl = res.wgsl;
    if (state.mode !== "pbr") {
      // ShaderGraph emits a fragment-only WGSL module; attach a fullscreen
      // triangle vertex stage with the same FragmentInput layout for preview.
      wgsl = `@vertex
fn vertex(@builtin(vertex_index) vi: u32) -> FragmentInput {
    var p = array<vec2<f32>, 3>(vec2<f32>(-1.0, -1.0), vec2<f32>(3.0, -1.0), vec2<f32>(-1.0, 3.0));
    var out: FragmentInput;
    out.clip = vec4<f32>(p[vi], 0.0, 1.0);
    out.uv = vec2<f32>((p[vi].x + 1.0) * 0.5, (1.0 - p[vi].y) * 0.5);
    out.color = vec4<f32>(1.0, 1.0, 1.0, 1.0);
    return out;
}
` + wgsl.replace("struct FragmentInput {", "struct FragmentInput {\n    @builtin(position) clip: vec4<f32>,");
    }
    const module = device.createShaderModule({code:wgsl});
    const info = await module.getCompilationInfo();
    const errors = info.messages.filter(m => m.type === "error");
    if (errors.length) throw Error(errors.map(e => e.lineNum + ":" + e.message).join(" | "));
    const layoutAuto = "auto";
    if (state.mode === "pbr") {
      const vsmLayout = device.createBindGroupLayout({entries:[
        {binding:0, visibility:GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT, buffer:{type:"uniform"}},
        {binding:1, visibility:GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT, texture:{}},
        {binding:2, visibility:GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT, sampler:{}},
        {binding:3, visibility:GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT, buffer:{type:"uniform"}},
        {binding:4, visibility:GPUShaderStage.FRAGMENT, texture:{sampleType:"depth"}},
        {binding:5, visibility:GPUShaderStage.FRAGMENT, buffer:{type:"read-only-storage"}},
        {binding:6, visibility:GPUShaderStage.FRAGMENT, buffer:{type:"uniform"}},
        {binding:7, visibility:GPUShaderStage.FRAGMENT, buffer:{type:"read-only-storage"}},
      ]});
      const depth = device.createTexture({size:[1,1], format:"depth32float", usage:GPUTextureUsage.TEXTURE_BINDING});
      device.pushErrorScope("validation");
      const gbuf = [0,1,2,3].map(() => device.createTexture({size:[256,256], format:"rgba8unorm",
        usage:GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC}));
      const emptyBuf = device.createBuffer({size:64, usage:GPUBufferUsage.UNIFORM | GPUBufferUsage.STORAGE});
      const sceneBuf = device.createBuffer({size:64, usage:GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST});
      device.queue.writeBuffer(sceneBuf, 0, new Float32Array([1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]));
      const mk = data => { const b = device.createBuffer({size:data.byteLength,
        usage:GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST}); device.queue.writeBuffer(b, 0, data); return b; };
      const vbPos = mk(new Float32Array([-1,-1,0, 3,-1,0, -1,3,0]));
      const vbNorm = mk(new Float32Array([0,0,1, 0,0,1, 0,0,1]));
      const vbUv = mk(new Float32Array([0,0, 1,0, 0,1]));
      const vbColor = mk(new Float32Array([1,1,1,1, 1,1,1,1, 1,1,1,1]));
      pipeline = await device.createRenderPipelineAsync({layout:device.createPipelineLayout({bindGroupLayouts:[vsmLayout]}),
        vertex:{module, entryPoint:"vertex_main", buffers:[
          {arrayStride:12, attributes:[{shaderLocation:0,offset:0,format:"float32x3"}]},
          {arrayStride:12, attributes:[{shaderLocation:1,offset:0,format:"float32x3"}]},
          {arrayStride:8, attributes:[{shaderLocation:2,offset:0,format:"float32x2"}]},
          {arrayStride:16, attributes:[{shaderLocation:3,offset:0,format:"float32x4"}]},
        ]},
        fragment:{module, entryPoint:"fragment_main", targets:gbuf.map(() => ({format:"rgba8unorm"}))},
        primitive:{topology:"triangle-list"}});
      bindGroup = device.createBindGroup({layout:vsmLayout, entries:[
        {binding:0, resource:{buffer:materialBuffer}},
        {binding:1, resource:texture.createView()},
        {binding:2, resource:sampler},
        {binding:3, resource:{buffer:sceneBuf}},
        {binding:4, resource:depth.createView()},
        {binding:5, resource:{buffer:emptyBuf}},
        {binding:6, resource:{buffer:emptyBuf}},
        {binding:7, resource:{buffer:emptyBuf}},
      ]});
      const enc = device.createCommandEncoder();
      const pass = enc.beginRenderPass({colorAttachments:gbuf.map(t => ({view:t.createView(),
        clearValue:{r:0,g:0,b:0,a:1}, loadOp:"clear", storeOp:"store"}))});
      pass.setPipeline(pipeline); pass.setBindGroup(0, bindGroup);
      pass.setVertexBuffer(0, vbPos); pass.setVertexBuffer(1, vbNorm); pass.setVertexBuffer(2, vbUv); pass.setVertexBuffer(3, vbColor);
      pass.draw(3); pass.end();
      device.queue.submit([enc.finish()]);
      const read = device.createBuffer({size:256*256*4, usage:GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
      const copy = device.createCommandEncoder();
      copy.copyTextureToBuffer({texture:gbuf[0]}, {buffer:read, bytesPerRow:256*4}, {width:256, height:256});
      device.queue.submit([copy.finish()]);
      const scopeErr = await device.popErrorScope();
      if (scopeErr) throw Error(scopeErr.message);
      await read.mapAsync(GPUMapMode.READ);
      const all = new Uint8Array(read.getMappedRange());
      state.lastPixels = Array.from(all.slice(0, 64));
      state.pbrCenter = Array.from(all.slice((128 * 256 + 128) * 4, (128 * 256 + 128) * 4 + 4));
      read.unmap(); read.destroy();
      status.textContent = "PBR G-buffer compiled + rendered 256x256";
      state.compiles++; state.error = ""; state.ready = true;
      return;
    }
    pipeline = await device.createRenderPipelineAsync({layout:layoutAuto,
      vertex:{module, entryPoint:"vertex"},
      fragment:{module, entryPoint:entry, targets:[{format}]},
      primitive:{topology:"triangle-list"}});
    bindGroup = device.createBindGroup({layout:pipeline.getBindGroupLayout(0), entries:[
      {binding:0, resource:{buffer:materialBuffer}},
      {binding:1, resource:texture.createView()},
      {binding:2, resource:sampler},
    ]});
    const enc = device.createCommandEncoder();
    const pass = enc.beginRenderPass({colorAttachments:[{view:target.createView(),
      clearValue:{r:0,g:0,b:0,a:1}, loadOp:"clear", storeOp:"store"}]});
    pass.setPipeline(pipeline); pass.setBindGroup(0, bindGroup); pass.draw(3); pass.end();
    device.queue.submit([enc.finish()]);
    const read = device.createBuffer({size:256*256*4, usage:GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ});
    const copy = device.createCommandEncoder();
    copy.copyTextureToBuffer({texture:target}, {buffer:read, bytesPerRow:256*4}, {width:256, height:256});
    device.queue.submit([copy.finish()]);
    await read.mapAsync(GPUMapMode.READ);
    const pixels = new Uint8Array(read.getMappedRange()).slice();
    read.unmap(); read.destroy();
    state.lastPixels = Array.from(pixels.slice(0, 64));
    const imgData = new ImageData(256, 256);
    const out = imgData.data;
    const bgra = format === "bgra8unorm";
    for (let i = 0; i < out.length; i += 4) {
      out[i] = bgra ? pixels[i + 2] : pixels[i];
      out[i + 1] = pixels[i + 1];
      out[i + 2] = bgra ? pixels[i] : pixels[i + 2];
      out[i + 3] = 255;
    }
    state.preview2d.putImageData(imgData, 0, 0);
    status.textContent = "compiled+rendered 256x256, pixels=" + Array.from(pixels.slice(0,4)).join(",") + ", edits=" + state.edits;
    state.compiles++; state.error = ""; state.ready = true;
  } catch (e) {
    state.error = String(e.message || e);
    status.textContent = "error: " + state.error;
  }
}

function commit(nextGraph, nextLayout) {
  undoStack.push({graph:structuredClone(graph), layout:structuredClone(layout)});
  if (undoStack.length > 32) undoStack.shift();
  graph = nextGraph; layout = nextLayout;
  state.edits++;
  drawGraph(); compileAndRender();
}

function posOf(id) {
  const row = layout.nodes.find(r => r.id === id);
  return row ? row : {x:0, y:0};
}
function maxId() { return Math.max(0, ...graph.nodes.map(n => n.id)); }

function drawGraph() {
  ctx.fillStyle = "#0d121e"; ctx.fillRect(0,0,graphCanvas.width,graphCanvas.height);
  ctx.strokeStyle = "#466aa8"; ctx.lineWidth = 2;
  for (const n of graph.nodes) {
    const p = posOf(n.id);
    for (const ref of [n.a, n.b, n.c]) {
      if (!ref) continue;
      const q = posOf(ref);
      ctx.beginPath(); ctx.moveTo(p.x+NODE_W, p.y+NODE_H/2);
      ctx.lineTo(q.x, q.y+NODE_H/2); ctx.stroke();
    }
  }
  for (const n of graph.nodes) {
    const p = posOf(n.id), active = n.id === state.selected;
    ctx.fillStyle = active ? "#4e3e9c" : "#203052";
    ctx.fillRect(p.x, p.y, NODE_W, NODE_H);
    ctx.fillStyle = "#78beff"; ctx.fillRect(p.x, p.y, NODE_W, 4);
    ctx.fillStyle = "#eef3ff"; ctx.font = "12px monospace";
    ctx.fillText(n.id + ":" + n.kind, p.x+8, p.y+24);
  }
  selLabel.textContent = state.selected ? (state.selected + ":" + (graph.nodes.find(n => n.id === state.selected)?.kind || "-")) : "-";
}

function hit(px, py) {
  for (let i = layout.nodes.length - 1; i >= 0; i--) {
    const p = layout.nodes[i];
    if (px >= p.x && px < p.x+NODE_W && py >= p.y && py < p.y+NODE_H) return p.id;
  }
  return 0;
}

graphCanvas.addEventListener("pointerdown", e => {
  const r = graphCanvas.getBoundingClientRect();
  const px = e.clientX - r.left, py = e.clientY - r.top;
  const id = hit(px, py);
  if (id) {
    const p = posOf(id);
    state.selected = id; dragging = true; grabX = px - p.x; grabY = py - p.y;
    graphCanvas.setPointerCapture(e.pointerId); drawGraph();
  }
});
graphCanvas.addEventListener("pointermove", e => {
  if (!dragging || !state.selected) return;
  const r = graphCanvas.getBoundingClientRect();
  const p = layout.nodes.find(x => x.id === state.selected);
  p.x = Math.round(e.clientX - r.left - grabX);
  p.y = Math.round(e.clientY - r.top - grabY);
  drawGraph();
});
graphCanvas.addEventListener("pointerup", () => {
  if (dragging) { dragging = false; state.edits++; compileAndRender(); }
});

document.getElementById("addScalar").onclick = () => {
  const ng = structuredClone(graph), nl = structuredClone(layout);
  const id = maxId() + 1;
  ng.nodes.push({id, kind:"Scalar", value:500});
  nl.nodes.push({id, x:40 + (id % 6) * 148, y:280});
  commit(ng, nl); state.selected = id; drawGraph();
};
document.getElementById("addSin").onclick = () => {
  const ng = structuredClone(graph), nl = structuredClone(layout);
  const id = maxId() + 1, src = graph.nodes.find(n => n.kind !== "Output").id;
  ng.nodes.push({id, kind:"Sin", a:src});
  nl.nodes.push({id, x:40 + (id % 6) * 148, y:340});
  commit(ng, nl); state.selected = id; drawGraph();
};
document.getElementById("delNode").onclick = () => {
  if (!state.selected) return;
  const n = graph.nodes.find(x => x.id === state.selected);
  if (!n || n.kind === "Output" || graph.nodes.some(x => x.a === n.id || x.b === n.id || x.c === n.id)) return;
  const ng = structuredClone(graph), nl = structuredClone(layout);
  ng.nodes = ng.nodes.filter(x => x.id !== n.id);
  nl.nodes = nl.nodes.filter(x => x.id !== n.id);
  state.selected = 0; commit(ng, nl);
};
document.getElementById("undo").onclick = () => {
  const prev = undoStack.pop();
  if (!prev) return;
  graph = prev.graph; layout = prev.layout; state.selected = 0;
  state.edits++; drawGraph(); compileAndRender();
};
document.getElementById("pbr").onclick = () => {
  state.mode = state.mode === "pbr" ? "fragment" : "pbr";
  compileAndRender();
};
document.getElementById("save").onclick = () => {
  const o = {format:"be.shadergraph.editor/1", graph, layout};
  const blob = new Blob([JSON.stringify(o, null, 2)], {type:"application/json"});
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob); a.download = "shadergraph.editor.json"; a.click();
};

await initGpu();
const initial = await (await fetch("/examples/Rim.shadergraph.json")).json();
loadDocument(initial);
drawGraph();
await compileAndRender();
