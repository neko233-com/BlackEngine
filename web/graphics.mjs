// Only fall back on capability/initialization failures. Broken assets and
// application errors must stay visible on the selected backend.
export async function browserGraphics(canvas, gpu, preferred = "auto") {
  if (!["auto", "webgpu", "webgl2"].includes(preferred)) throw Error("Unknown graphics backend: " + preferred);
  if (preferred === "webgl2") return {backend:"webgl2", canvas};
  let device, context;
  try {
    if (!gpu?.requestAdapter) throw Error("WebGPU unavailable");
    const adapter = await gpu.requestAdapter();
    if (!adapter) throw Error("No WebGPU adapter");
    device = await adapter.requestDevice();
    if (!device) throw Error("No WebGPU device");
    const format = gpu.getPreferredCanvasFormat();
    context = canvas.getContext("webgpu");
    if (!context) throw Error("No WebGPU canvas context");
    context.configure({device,format,alphaMode:"opaque"});
    return {backend:"webgpu", canvas, device, context, format};
  } catch (error) {
    try { context?.unconfigure(); } catch {}
    try { device?.destroy(); } catch {}
    if (preferred !== "auto") throw error;
    // A canvas is bound to its first context type. Swap it before installing
    // input handlers or creating audio and gameplay objects.
    if (context) {
      const fresh = canvas.cloneNode(false);
      canvas.replaceWith(fresh);
      canvas = fresh;
    }
    return {backend:"webgl2",canvas,reason:String(error?.message ?? error)};
  }
}
