// Optional Web host. The evaluator is loaded on first use, never on import.
const utf8 = new TextDecoder("utf-8", {fatal: true});
function check(ok, reason) {
  if (!ok) throw new Error("Live2D: " + reason);
}
function unpack(buffer) {
  check(buffer instanceof ArrayBuffer && buffer.byteLength >= 8 && buffer.byteLength <= 276824072, "bundle size");
  const view = new DataView(buffer);
  const length = view.getUint32(4, true);
  check(view.getUint32(0) === 0x4c324431 && length <= 4194304 && length <= buffer.byteLength - 8, "bundle header");
  const table = JSON.parse(utf8.decode(new Uint8Array(buffer, 8, length)));
  check(table.format === "be.live2d/1" && Array.isArray(table.files) && table.files.length >= 2 &&
    table.files.length <= 4097, "file table");
  let offset = 8 + length;
  const files = new Map();
  for (const {name, bytes} of table.files) {
    check(typeof name === "string" && !files.has(name) && Number.isSafeInteger(bytes) &&
      bytes > 0 && bytes <= 134217728 && bytes <= buffer.byteLength - offset, "file span");
    files.set(name, new Uint8Array(buffer, offset, bytes));
    offset += bytes;
  }
  check(offset === buffer.byteLength, "trailing bytes");
  function read(name) {
    const data = files.get(name);
    check(data, "missing dependency " + name);
    return data;
  }
  function json(name) {
    const data = read(name);
    check(data.byteLength <= 4194304, "oversized JSON");
    return JSON.parse(utf8.decode(data));
  }
  const doc = json(table.files[0].name);
  check(doc.Version === 3 && Array.isArray(doc.FileReferences?.Textures), "expected model3");
  return {read, json, doc};
}

const mix = (a,b,t) => a + (b-a)*t;
function cubic(a,b,c,d,t) {
  const s = 1-t;
  return s*s*s*a + 3*t*s*s*b + 3*t*t*s*c + t*t*t*d;
}
function curveSampler(curve) {
  const points = curve.Segments;
  check(Array.isArray(points) && points.length >= 5 && points.every(Number.isFinite), "invalid motion curve");
  const segments = [];
  for (let i=2; i<points.length;) {
    const type=points[i], end=i+(type===1 ? 5 : 1);
    check([0,1,2,3].includes(type) && end+1<points.length && points[end]>points[i-2], "motion segment");
    segments.push({i,end,type});
    i=end+2;
  }
  return t => {
    if (t<=points[0]) return points[1];
    if (t>=points[points.length-2]) return points[points.length-1];
    let lo=0, hi=segments.length-1;
    while (lo<hi) {
      const mid=(lo+hi)>>1;
      if (t<points[segments[mid].end]) hi=mid; else lo=mid+1;
    }
    const {i,end,type}=segments[lo];
    if (type===2) return points[i-1];
    if (type===3) return points[end+1];
    if (type===0) return mix(points[i-1],points[end+1],(t-points[i-2])/(points[end]-points[i-2]));
    let a=0, b=1;
    for (let step=0;step<20;step++) {
      const u=(a+b)/2;
      if (cubic(points[i-2],points[i+1],points[i+3],points[i+5],u)<t) a=u; else b=u;
    }
    return cubic(points[i-1],points[i+2],points[i+4],points[i+6],(a+b)/2);
  };
}

function renderer(canvas, model, images) {
  const gl=canvas.getContext("webgl2",{alpha:true,premultipliedAlpha:true,antialias:true});
  check(gl, "WebGL2 unavailable");
  const resources=[];
  function create(kind) {
    const obj=gl["create"+kind]();
    check(obj,kind+" allocation");
    resources.push(()=>gl["delete"+kind](obj));
    return obj;
  }
  function dispose() {
    while (resources.length) resources.pop()();
  }
  function shader(type,src,program) {
    const s=gl.createShader(type);
    check(s,"shader allocation");
    try {
      gl.shaderSource(s,src);gl.compileShader(s);
      check(gl.getShaderParameter(s,gl.COMPILE_STATUS),gl.getShaderInfoLog(s));
      gl.attachShader(program,s);
    } finally {gl.deleteShader(s);}
  }
  function texture(image) {
    const tex=create("Texture");
    gl.bindTexture(gl.TEXTURE_2D,tex);
    for(const key of [gl.TEXTURE_MIN_FILTER,gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D,key,gl.LINEAR);
    for(const key of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D,key,gl.CLAMP_TO_EDGE);
    if(image) gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
    return tex;
  }
  try {
    const program=create("Program");
    shader(gl.VERTEX_SHADER,`#version 300 es
      layout(location=0) in vec2 pos;
      layout(location=1) in vec2 uv;
      uniform vec4 transform;
      out vec2 sampleUV;
      void main(){ gl_Position=vec4(pos*transform.xy+transform.zw,0.,1.); sampleUV=vec2(uv.x,1.-uv.y); }`,program);
    shader(gl.FRAGMENT_SHADER,`#version 300 es
      precision highp float;
      in vec2 sampleUV;
      uniform sampler2D art;
      uniform sampler2D clipMask;
      uniform vec2 size;
      uniform int clipMode;
      uniform float opacity;
      uniform vec3 mult;
      uniform vec3 screen;
      out vec4 rgba;
      void main(){
        vec4 c=texture(art,sampleUV);
        c.rgb*=mult;
        c.rgb+=screen*(vec3(1.)-c.rgb);
        float a=c.a*opacity;
        if(clipMode!=0){
          float mask=texture(clipMask,gl_FragCoord.xy/size).a;
          a*=clipMode==1?mask:1.-mask;
        }
        rgba=vec4(c.rgb*a,a);
      }`,program);
    gl.linkProgram(program);
    check(gl.getProgramParameter(program,gl.LINK_STATUS),gl.getProgramInfoLog(program));
    gl.useProgram(program);
    const loc=Object.fromEntries(["transform","art","clipMask","size","opacity","clipMode","mult","screen"]
      .map(name=>[name,gl.getUniformLocation(program,name)]));
    gl.uniform1i(loc.art,0);gl.uniform1i(loc.clipMask,1);
    const textures=images.map(texture);
    const d=model.drawables, info=model.canvasinfo;
    check(d.count>0 && d.count<=8192 && info.CanvasWidth>0 && info.CanvasHeight>0 && info.PixelsPerUnit>0,"invalid model");
    check(!model.offscreens?.count,"offscreen layer composition unsupported");
    const order=Array.from({length:d.count},(_,i)=>i);
    const shapes=order.map(i=>{
      const tex=textures[d.textureIndices[i]], vao=create("VertexArray");
      const indices=d.indices[i], positions=d.vertexPositions[i], uv=d.vertexUvs[i];
      check(tex && positions.length===uv.length && indices.length%3===0 && indices instanceof Uint16Array &&
        indices.every(v=>2*v<positions.length),"invalid drawable");
      gl.bindVertexArray(vao);
      const vbo=create("Buffer");
      gl.bindBuffer(gl.ARRAY_BUFFER,vbo);gl.bufferData(gl.ARRAY_BUFFER,positions.byteLength,gl.DYNAMIC_DRAW);
      gl.enableVertexAttribArray(0);gl.vertexAttribPointer(0,2,gl.FLOAT,false,0,0);
      gl.bindBuffer(gl.ARRAY_BUFFER,create("Buffer"));gl.bufferData(gl.ARRAY_BUFFER,uv,gl.STATIC_DRAW);
      gl.enableVertexAttribArray(1);gl.vertexAttribPointer(1,2,gl.FLOAT,false,0,0);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,create("Buffer"));gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,indices,gl.STATIC_DRAW);
      const masks=Array.from(d.masks?.[i] ?? []);
      check(masks.every(v=>v>=0 && v<d.count),"mask index");
      return {tex,vao,vbo,count:indices.length,masks,flags:d.constantFlags[i]};
    });
    let width=0,height=0;
    const fbo=create("Framebuffer"), mask=texture(null);
    function pass(i,maskPass,modelAlpha) {
      const shape=shapes[i];
      gl.uniform1i(loc.clipMode,!maskPass && shape.masks.length ? (shape.flags&8 ? 2 : 1) : 0);
      gl.uniform1f(loc.opacity,maskPass ? 1 : modelAlpha*d.opacities[i]);
      if(d.multiplyColors) gl.uniform3fv(loc.mult,d.multiplyColors,i*4,3); else gl.uniform3f(loc.mult,1,1,1);
      if(d.screenColors) gl.uniform3fv(loc.screen,d.screenColors,i*4,3); else gl.uniform3f(loc.screen,0,0,0);
      if(!maskPass && (shape.flags&1)) gl.blendFuncSeparate(gl.ONE,gl.ONE,gl.ZERO,gl.ONE);
      else if(!maskPass && (shape.flags&2)) gl.blendFuncSeparate(gl.DST_COLOR,gl.ONE_MINUS_SRC_ALPHA,gl.ZERO,gl.ONE);
      else gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
      gl.bindTexture(gl.TEXTURE_2D,shape.tex);
      gl.bindVertexArray(shape.vao);
      gl.bindBuffer(gl.ARRAY_BUFFER,shape.vbo);
      gl.bufferSubData(gl.ARRAY_BUFFER,0,d.vertexPositions[i]);
      gl.drawElements(gl.TRIANGLES,shape.count,gl.UNSIGNED_SHORT,0);
    }
    return {dispose,draw(alpha){
      check(!gl.isContextLost(),"WebGL context lost");
      gl.useProgram(program);gl.disable(gl.DEPTH_TEST);gl.disable(gl.CULL_FACE);gl.enable(gl.BLEND);
      gl.clearColor(0,0,0,0);
      gl.activeTexture(gl.TEXTURE1);
      if(width!==gl.drawingBufferWidth || height!==gl.drawingBufferHeight){
        width=gl.drawingBufferWidth;height=gl.drawingBufferHeight;
        gl.viewport(0,0,width,height);
        gl.bindTexture(gl.TEXTURE_2D,mask);
        gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,width,height,0,gl.RGBA,gl.UNSIGNED_BYTE,null);
        gl.bindFramebuffer(gl.FRAMEBUFFER,fbo);
        gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,mask,0);
        check(gl.checkFramebufferStatus(gl.FRAMEBUFFER)===gl.FRAMEBUFFER_COMPLETE,"mask framebuffer");
        const scale=2*Math.min(width/info.CanvasWidth,height/info.CanvasHeight);
        gl.uniform2f(loc.size,width,height);
        gl.uniform4f(loc.transform,scale*info.PixelsPerUnit/width,scale*info.PixelsPerUnit/height,
          scale*(info.CanvasOriginX-info.CanvasWidth/2)/width,scale*(info.CanvasHeight/2-info.CanvasOriginY)/height);
      }
      gl.bindFramebuffer(gl.FRAMEBUFFER,null);gl.clear(gl.COLOR_BUFFER_BIT);
      gl.activeTexture(gl.TEXTURE0);
      const ranks=model.getRenderOrders?.() ?? d.renderOrders;
      order.sort((a,b)=>ranks[a]-ranks[b] || a-b);
      for(const i of order){
        if(!(d.dynamicFlags[i]&1) || d.opacities[i]<=0) continue;
        const masks=shapes[i].masks;
        if(masks.length){
          gl.activeTexture(gl.TEXTURE1);gl.bindTexture(gl.TEXTURE_2D,textures[0]);gl.activeTexture(gl.TEXTURE0);
          gl.bindFramebuffer(gl.FRAMEBUFFER,fbo);gl.clear(gl.COLOR_BUFFER_BIT);
          for(const j of masks) pass(j,true,1);
          gl.bindFramebuffer(gl.FRAMEBUFFER,null);
          gl.activeTexture(gl.TEXTURE1);gl.bindTexture(gl.TEXTURE_2D,mask);gl.activeTexture(gl.TEXTURE0);
        }
        pass(i,false,alpha);
      }
      gl.bindVertexArray(null);
    }};
  } catch(error) { dispose();throw error; }
}

export async function openLive2D(canvas,{core,
  source=new URL("./be-live2d.bin",import.meta.url),signal}={}) {
  core ??= (await import("./be-live2d-core.mjs")).default;
  check(core?.Moc?.fromArrayBuffer && core.Model?.fromMoc,"incompatible model evaluator");
  if(!(source instanceof ArrayBuffer)){
    const response=await fetch(source,{signal});
    check(response.ok,"bundle request failed: "+response.status);
    source=await response.arrayBuffer();
  }
  const bundle=unpack(source), refs=bundle.doc.FileReferences;
  const raw=bundle.read(refs.Moc).slice().buffer;
  const validator=core.Moc.prototype?.hasMocConsistency;
  if(validator) check(validator.call(core.Moc.prototype,raw),"invalid MOC3");
  const moc=core.Moc.fromArrayBuffer(raw);
  check(moc,"MOC3 incompatible with Cubism Core");
  let model,graphics,closed=false;
  const images=[];
  function dispose(){
    if(closed) return;
    closed=true;
    try {graphics?.dispose();} finally {
      try {model?.release();} finally {moc._release();}
    }
  }
  try {
    model=core.Model.fromMoc(moc);
    check(model,"cannot create model");
    for(const name of refs.Textures){
      signal?.throwIfAborted();
      images.push(await createImageBitmap(new Blob([bundle.read(name)],{type:"image/png"}),
        {premultiplyAlpha:"none",colorSpaceConversion:"none"}));
    }
    graphics=renderer(canvas,model,images);
    const p=model.parameters, parts=model.parts;
    const ids=new Map(p.ids.map((id,i)=>[id,i]));
    const partIds=new Map(parts.ids.map((id,i)=>[id,i]));
    const initialParts=parts.opacities.slice();
    const groups=new Map((bundle.doc.Groups??[]).map(g=>[g.Name,g.Ids]));
    const override=new Map();
    let motion=null, expression=null, weight=1;
    function assign(i,x){
      if(i!==undefined) p.values[i]=Math.max(p.minimumValues[i],Math.min(p.maximumValues[i],x));
    }
    return {
      groups:Object.keys(refs.Motions??{}),expressions:(refs.Expressions??[]).map(x=>x.Name),
      play(group,index=0){
        check(!closed,"disposed");
        if(group===null){motion=null;return;}
        const entry=refs.Motions?.[group]?.[index];
        check(entry,"unknown motion");
        const track=bundle.json(entry.File);
        check(track.Meta.Duration>0,"invalid motion duration");
        motion={duration:track.Meta.Duration,loop:track.Meta.Loop,
          curves:track.Curves.map(c=>({target:c.Target,id:c.Id,at:curveSampler(c)}))};
      },
      expression(name,amount=1){
        check(!closed && amount>=0 && amount<=1,"invalid expression weight");
        if(name===null){expression=null;return;}
        const entry=refs.Expressions?.find(item=>item.Name===name);
        check(entry,"unknown expression");
        expression=bundle.json(entry.File).Parameters;weight=amount;
      },
      set(id,value){
        check(!closed && ids.has(id),"unknown parameter");
        if(value===null){override.delete(id);return;}
        check(Number.isFinite(value),"invalid parameter");
        override.set(id,value);
      },
      drawPacket(packet){
        check(!closed && packet.length===6+p.values.length+parts.opacities.length,"invalid model packet");
        p.values.set(packet.slice(6,6+p.values.length));
        parts.opacities.set(packet.slice(6+p.values.length));
        model.update();
        graphics.draw(packet[4]);
        model.drawables.resetDynamicFlags();
      },
      draw(seconds){
        check(!closed && Number.isFinite(seconds) && seconds>=0,"invalid draw");
        p.values.set(p.defaultValues);parts.opacities.set(initialParts);
        let opacity=1;
        if(motion){
          const t=motion.loop?seconds%motion.duration:Math.min(seconds,motion.duration);
          for(const c of motion.curves){
            const v=c.at(t);
            if(c.target==="Parameter") assign(ids.get(c.id),v);
            else if(c.target==="PartOpacity" && partIds.has(c.id)) parts.opacities[partIds.get(c.id)]=v;
            else if(c.target==="Model"){
              if(c.id==="Opacity") opacity=v;
              else for(const id of groups.get(c.id)??[]) assign(ids.get(id),v);
            }
          }
        }
        if(expression) for(const op of expression){
          const i=ids.get(op.Id);if(i===undefined) continue;
          const base=p.values[i];
          assign(i,mix(base,op.Blend==="Multiply"?base*op.Value:op.Blend==="Overwrite"?op.Value:base+op.Value,weight));
        }
        for(const [id,x] of override) assign(ids.get(id),x);
        model.update();
        graphics.draw(opacity);
        model.drawables.resetDynamicFlags();
      },
      dispose
    };
  } catch(error) {dispose();throw error;}
  finally {for(const bitmap of images) bitmap.close();}
}
