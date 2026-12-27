// Browser glue for a packaged Wang Embed ABI 2 interpreter. The player
// verifies both packaged artifacts before calling this data-only host.
const valueSize = 40; // repr(C) WangValue on wasm32
const configSize = 44;
const encoder = new TextEncoder();
const decoder = new TextDecoder("utf-8",{fatal:true});
const format = "be.post/1";

export async function openPresentationRuntime(wasm, archive) {
  const {instance} = await WebAssembly.instantiate(wasm,{});
  const api = instance.exports;
  if (api.wang_embed_abi_version?.() !== 2 || api.wang_embed_web_scratch_version?.() !== 1) {
    throw Error("presentation requires the Wang Embed wasm32 ABI");
  }
  const {memory} = api;
  function reserve(size) {
    const base = api.wang_embed_web_scratch_reserve(size);
    if (!base) throw Error("presentation VM scratch limit exceeded");
    return base;
  }
  function view() { return new DataView(memory.buffer); }
  function activate() {
    const base = reserve(configSize+4);
    const bytes = new Uint8Array(memory.buffer);
    bytes.fill(0, base, base+configSize+4);
    view().setInt32(base+32, 1, true); // single_thread, no FFI or native pointer capability
    if (api.wang_embed_init(base,base+configSize) !== 0) throw Error("cannot open presentation VM");
    return view().getUint32(base+configSize,true);
  }
  const engine = activate();
  const base = reserve(archive.byteLength);
  new Uint8Array(memory.buffer,base,archive.byteLength).set(new Uint8Array(archive));
  if (api.wang_embed_load_bytecode(engine,base,archive.byteLength) !== 0) {
    api.wang_embed_shutdown(engine);
    api.wang_embed_web_scratch_clear();
    throw Error("invalid packaged presentation WBC");
  }

  function run(name,args=[]) {
    const strings = args.map(value=>typeof value === "string" ? encoder.encode(value) : null);
    const header = (args.length+1) * valueSize;
    const nameBytes = encoder.encode(name);
    const offset = reserve(header + nameBytes.length + strings.reduce((n,s)=>n+(s?.byteLength || 0),0));
    const data = new Uint8Array(memory.buffer);
    const record = view();
    data.fill(0,offset,offset+header);
    for (let i=0, pos=offset+header+nameBytes.length; i<args.length; ++i) {
      const field = offset+i*valueSize;
      const text = strings[i];
      if (text) {
        record.setInt32(field,5,true);
        record.setUint32(field+32,pos,true);
        record.setUint32(field+36,text.byteLength,true);
        data.set(text,pos);
        pos+=text.byteLength;
      } else if (typeof args[i] === "bigint") {
        record.setInt32(field,9,true);
        record.setBigUint64(field+16,args[i],true);
      } else {
        record.setInt32(field,2,true);
        record.setBigInt64(field+8,BigInt(args[i]),true);
      }
    }
    data.set(nameBytes,offset+header);
    const output = offset+args.length*valueSize;
    const status = api.wang_embed_call(engine,0,0,offset+header,nameBytes.length,offset,args.length,output);
    if (status !== 0) throw Error(`presentation VM ${name} returned ${status}`);
    return output;
  }

  function handle(name,args) {
    run(name,args);
    const value = api.wang_embed_result_handle(engine);
    if (!value) throw Error(`presentation VM ${name} returned no value`);
    return value;
  }

  function string(name,args) {
    const at = run(name,args), data = view();
    // An empty string need not point at a meaningful address.
    if (data.getInt32(at,true) !== 5) throw Error(`invalid presentation ${name} result`);
    const bytes = data.getUint32(at+36,true);
    if (bytes > 8192) throw Error(`oversized presentation ${name}`);
    return bytes ? decoder.decode(new Uint8Array(memory.buffer,data.getUint32(at+32,true),bytes)) : "";
  }

  function numbers(name,args,out) {
    const result = handle(name,args);
    try {
      const at = reserve(valueSize);
      if (api.wang_embed_value_len(engine,result,at) !== 0 || view().getUint32(at,true) !== out.length) {
        throw Error(`invalid presentation ${name} result length`);
      }
      for (let i=0;i<out.length;++i) {
        if (api.wang_embed_value_get_index(engine,result,i,at) !== 0) throw Error(`invalid presentation ${name} item`);
        const record = view();
        const kind = record.getInt32(at,true);
        const n = kind===4 ? record.getFloat64(at+24,true) :
          kind===2 ? Number(record.getBigInt64(at+8,true)) : Number.NaN;
        if (!Number.isFinite(n)) throw Error(`invalid presentation ${name} number`);
        out[i] = n;
      }
      return out;
    } finally { api.wang_embed_value_release(engine,result); }
  }

  let current = handle("presentation_create",[]);
  let active = false;
  const packed = new Float64Array(19);
  const sample = {camera:new Float32Array(16), finished:false, fade:0, opacity:0, caption:""};
  return {
    prepare({timeline,director,post},language="en") {
      const candidate = handle("presentation_prepare",[current,timeline,director,post]);
      try {
        const error = string("presentation_error",[candidate]);
        if (error) throw Error(error);
        const [enabled,brightness,contrast,saturation,vignette_strength,vignette_radius,bloom_threshold,bloom_strength,tonemap] =
          numbers("presentation_grade",[candidate],new Float64Array(9));
        // Reject an invalid pose at the checkpoint before persisting the head.
        numbers("presentation_frame",[candidate,0,0,0,language],new Float64Array(19));
        return {candidate, volume:{format,enabled:!!enabled,brightness,contrast,saturation,vignette_strength,vignette_radius,
          bloom_threshold,bloom_strength,tonemap:!!tonemap}};
      } catch (error) {
        api.wang_embed_value_release(engine,candidate);
        throw error;
      }
    },
    activate(candidate) {
      api.wang_embed_value_release(engine,current);
      current = candidate;
      active = true;
    },
    discard(candidate) { api.wang_embed_value_release(engine,candidate); },
    frame(ticks,signals,score,language) {
      if (!active) return null;
      numbers("presentation_frame",[current,ticks,signals,score,language],packed);
      sample.camera.set(packed.subarray(3));
      sample.finished = !!packed[0];
      sample.fade = packed[1];
      sample.opacity = packed[2];
      sample.caption = string("presentation_caption",[current]);
      return sample;
    },
    close() {
      api.wang_embed_shutdown(engine);
      api.wang_embed_web_scratch_clear();
    },
  };
}
