'use strict';
// BlackEngine display ABI. The device only consumes passes, it never simulates a scene.
function createDevice(gl, index, memory, image) {
  const resources=new Map(), pipelines=new Map(), linking=new Map();
  const compileQueue=Object.keys(index.shaders).filter(k=>k.endsWith('.vert')).map(k=>k.slice(0,-5));
  const anisotropy=gl.getExtension('EXT_texture_filter_anisotropic');
  const samplers=['sheet','vapor','grain','elevation','leaves','turf','strata','cliff_normal','snow_normal'];
  const fields=Object.create(null);
  index['shaders/uniforms'].split('\n').forEach(line=>{
    const parts=line.split(' ');
    fields[parts[0]]=Number(parts[1]);
  });
  const attributes=['position','normal','uv','uv2','color','custom','instanceMatrix'];
  const widths=[3,3,2,2,4,4,3,3,3,3];
  let serial=0, active, viewport, state=-1;
  const bound=[];
  const save=value=>{resources.set(++serial,value);return serial;};
  const glBuffer=(target,data)=>{
    const obj=gl.createBuffer();
    gl.bindBuffer(target,obj);
    gl.bufferData(target,data,gl.STATIC_DRAW);
    return obj;
  };
  function buffer(ptr,size,indexPtr=ptr,indexSize=size) {
    const data=new Uint8Array(memory(),ptr,size);
    const indices=new Uint8Array(memory(),indexPtr,indexSize);
    // GL disallows aliasing an element buffer with a vertex buffer.
    gl.bindVertexArray(null);
    return save({vertices:glBuffer(gl.ARRAY_BUFFER,data),
      indices:indexSize?glBuffer(gl.ELEMENT_ARRAY_BUFFER,indices):null,layouts:new Map()});
  }
  function texture(ptr,w,h,d,type,flags) {
    const value=gl.createTexture(), target=d>1?gl.TEXTURE_3D:gl.TEXTURE_2D;
    bound.length=0;
    gl.bindTexture(target,value);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT,1);
    const filter=(flags&1)?gl.NEAREST:gl.LINEAR;
    const wrap=(flags&2)?gl.REPEAT:gl.CLAMP_TO_EDGE;
    gl.texParameteri(target,gl.TEXTURE_WRAP_S,wrap);
    gl.texParameteri(target,gl.TEXTURE_WRAP_T,d>1?gl.CLAMP_TO_EDGE:wrap);
    if(d>1) gl.texParameteri(target,gl.TEXTURE_WRAP_R,wrap);
    gl.texParameteri(target,gl.TEXTURE_MAG_FILTER,filter);
    gl.texParameteri(target,gl.TEXTURE_MIN_FILTER,(flags&4)?gl.LINEAR_MIPMAP_LINEAR:filter);
    if(!ptr) gl.texImage2D(target,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image());
    else if(d>1) gl.texImage3D(target,0,gl.R8,w,h,d,0,gl.RED,gl.UNSIGNED_BYTE,new Uint8Array(memory(),ptr,w*h*d));
    else if(type===2) gl.texImage2D(target,0,gl.R32F,w,h,0,gl.RED,gl.FLOAT,new Float32Array(memory(),ptr,w*h));
    else gl.texImage2D(target,0,type?gl.R8:gl.RGBA,w,h,0,type?gl.RED:gl.RGBA,gl.UNSIGNED_BYTE,
                       new Uint8Array(memory(),ptr,w*h*(type?1:4)));
    if(flags&4) {
      gl.generateMipmap(target);
      if(anisotropy) gl.texParameterf(target,anisotropy.TEXTURE_MAX_ANISOTROPY_EXT,
        Math.min(4,gl.getParameter(anisotropy.MAX_TEXTURE_MAX_ANISOTROPY_EXT)));
    }
    return save({texture:value,target});
  }
  function dispose(id) {
    const r=resources.get(id);
    if(r.texture) gl.deleteTexture(r.texture);
    else {
      for(const vao of r.layouts.values()) gl.deleteVertexArray(vao);
      gl.deleteBuffer(r.vertices);
      if(r.indices) gl.deleteBuffer(r.indices);
    }
    resources.delete(id);
  }
  function link(name) {
    const program=gl.createProgram();
    const shaders=[];
    for(const ext of ['vert','frag']){
      const source=index.shaders[name+'.'+ext];
      if(!source) throw Error('Missing shader '+name);
      const shader=gl.createShader(ext==='vert'?gl.VERTEX_SHADER:gl.FRAGMENT_SHADER);
      gl.shaderSource(shader,source);
      gl.compileShader(shader);
      gl.attachShader(program,shader);
      shaders.push({shader,ext});
    }
    attributes.forEach((key,i)=>gl.bindAttribLocation(program,i,key));
    gl.linkProgram(program);
    linking.set(name,{program,shaders});
  }
  function pipeline(name) {
    if(pipelines.has(name)) return pipelines.get(name);
    if(!linking.has(name)) link(name);
    const {program,shaders}=linking.get(name);
    linking.delete(name);
    const linked=gl.getProgramParameter(program,gl.LINK_STATUS);
    for(const {shader,ext} of shaders) {
      if(!linked && !gl.getShaderParameter(shader,gl.COMPILE_STATUS))
        throw Error(name+'.'+ext+': '+gl.getShaderInfoLog(shader));
      gl.deleteShader(shader);
    }
    if(!linked) throw Error(name+': '+gl.getProgramInfoLog(program));
    gl.useProgram(program);
    const uniforms=[],units=[],slots=[];
    attributes.forEach((k,i)=>{
      if(gl.getAttribLocation(program,k)!==-1) {
        slots.push(i);
        if(i===6) slots.push(7,8,9);
      }
    });
    const count=gl.getProgramParameter(program,gl.ACTIVE_UNIFORMS);
    for(let i=0;i<count;++i) {
      const u=gl.getActiveUniform(program,i), loc=gl.getUniformLocation(program,u.name);
      if(u.type===gl.SAMPLER_2D || u.type===gl.SAMPLER_3D) {
        const slot=Math.max(0,samplers.indexOf(u.name));
        gl.uniform1i(loc,slot);
        units.push(slot);
      } else {
        if(fields[u.name]===undefined) throw Error('Unknown uniform '+u.name);
        const size=u.type===gl.FLOAT_MAT4?16:u.type===gl.FLOAT_VEC4?4:u.type===gl.FLOAT_VEC3?3:u.type===gl.FLOAT_VEC2?2:1;
        uniforms.push({type:u.type,loc,offset:fields[u.name],last:new Int32Array(size),dirty:true});
      }
    }
    active=null;
    const obj={program,uniforms,slots,units,layout:slots.join(',')+':'};
    pipelines.set(name,obj);
    return obj;
  }
  function beginFrame(w,h) {
    const scale=Math.min(w/index.profile.width,h/index.profile.height);
    const width=Math.round(scale*index.profile.width),height=Math.round(scale*index.profile.height);
    viewport=[(w-width)>>1,(h-height)>>1,width,height];
    gl.disable(gl.SCISSOR_TEST);
    gl.depthMask(true);
    state=-1;
    gl.clearColor(0,0,0,1);
    gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);
    gl.viewport(...viewport);
    gl.scissor(...viewport);
    gl.enable(gl.SCISSOR_TEST);
    gl.depthFunc(gl.LEQUAL);
    gl.blendFuncSeparate(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA,gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
  }
  function submit(ptr,params,flags,textures,mesh,offsets,start,count,vertices,instances) {
    const heap=memory();
    const bytes=new Uint8Array(heap);
    let key='';
    for(let i=ptr;bytes[i];++i) key+=String.fromCharCode(bytes[i]);
    const p=pipeline(key);
    if(p!==active) {
      gl.useProgram(p.program);
      active=p;
    }
    if(state!==flags) {
      (flags&1)?gl.enable(gl.DEPTH_TEST):gl.disable(gl.DEPTH_TEST);
      (flags&4)?gl.enable(gl.BLEND):gl.disable(gl.BLEND);
      gl.depthMask(!!(flags&2));
      state=flags;
    }
    const floats=new Float32Array(heap,params,512), ints=new Int32Array(heap,params,512);
    for(const u of p.uniforms) {
      const n=u.offset,l=u.loc;
      // Uniform state belongs to the linked program. Compare raw bits so
      // signed zero, ints and floats use exactly the same cache rule.
      for(let i=0;i<u.last.length;++i) {
        const v=ints[n+i];
        if(u.last[i]!==v) {u.last[i]=v;u.dirty=true;}
      }
      if(!u.dirty) continue;
      u.dirty=false;
      switch(u.type) {
        case gl.INT:case gl.BOOL:gl.uniform1i(l,ints[n]);break;
        case gl.FLOAT:gl.uniform1f(l,floats[n]);break;
        case gl.FLOAT_VEC2:gl.uniform2f(l,floats[n],floats[n+1]);break;
        case gl.FLOAT_VEC3:gl.uniform3f(l,floats[n],floats[n+1],floats[n+2]);break;
        case gl.FLOAT_VEC4:gl.uniform4f(l,floats[n],floats[n+1],floats[n+2],floats[n+3]);break;
        case gl.FLOAT_MAT4:gl.uniformMatrix4fv(l,false,floats.subarray(n,n+16));break;
        default:throw Error('Unsupported uniform '+u.type);
      }
    }
    const ids=new Int32Array(heap,textures,9);
    for(const unit of p.units) {
      if(bound[unit]===ids[unit]) continue;
      const r=resources.get(ids[unit]);
      if(r) {gl.activeTexture(gl.TEXTURE0+unit);gl.bindTexture(r.target,r.texture);bound[unit]=ids[unit];}
    }
    if(!mesh) {gl.bindVertexArray(null);gl.drawArrays(gl.TRIANGLE_STRIP,0,4);return;}
    const r=resources.get(mesh), streams=new Uint32Array(heap,offsets,7);
    bindLayout(r,p,streams);
    if(count) gl.drawElementsInstanced(gl.TRIANGLES,count,gl.UNSIGNED_INT,start,instances);
    else gl.drawArraysInstanced(gl.TRIANGLES,0,vertices,instances);
  }
  function bindLayout(r,p,streams) {
    const keyVAO=p.layout+streams.join(',');
    let vao=r.layouts.get(keyVAO);
    if(vao) gl.bindVertexArray(vao);
    else {
      vao=gl.createVertexArray();
      r.layouts.set(keyVAO,vao);
      gl.bindVertexArray(vao);
      gl.bindBuffer(gl.ARRAY_BUFFER,r.vertices);
      for(const i of p.slots) {
        if(i<5 && streams[i]===0xffffffff) {
          const v=i===4?1:0;
          gl.vertexAttrib4f(i,v,v,v,1);
          continue;
        }
        gl.enableVertexAttribArray(i);
        gl.vertexAttribDivisor(i,i<5?0:1);
        gl.vertexAttribPointer(i,widths[i],gl.FLOAT,false,i<5?widths[i]*4:64,
          i<6?streams[i]:streams[6]+(i-6)*12);
      }
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,r.indices);
    }
  }
  // Submit all links before I/O completes. Querying status immediately after
  // each individual compile forces a synchronous GPU process round trip.
  function startPrograms() {for(const name of compileQueue) link(name);}
  function finishPrograms() {
    for(const name of compileQueue) pipeline(name);
    // Linking alone can leave native pipeline creation until draw time. Use
    // each real vertex layout and blend mode, with a degenerate triangle.
    // This also covers materials not present in the initial scene.
    const streams=new Uint32Array(7);
    const mesh={vertices:glBuffer(gl.ARRAY_BUFFER,new Float32Array(16)),
                indices:glBuffer(gl.ELEMENT_ARRAY_BUFFER,new Uint32Array(3)),layouts:new Map()};
    gl.enable(gl.DEPTH_TEST);
    gl.blendFuncSeparate(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA,gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
    for(const p of pipelines.values()) {
      if(!p.slots.length) continue;
      gl.useProgram(p.program);
      bindLayout(mesh,p,streams);
      gl.disable(gl.BLEND);
      gl.drawElementsInstanced(gl.TRIANGLES,3,gl.UNSIGNED_INT,0,1);
      gl.enable(gl.BLEND);
      gl.drawElementsInstanced(gl.TRIANGLES,3,gl.UNSIGNED_INT,0,1);
    }
    gl.bindVertexArray(null);
    for(const vao of mesh.layouts.values()) gl.deleteVertexArray(vao);
    gl.deleteBuffer(mesh.vertices);
    gl.deleteBuffer(mesh.indices);
    active=null;
  }
  // Some WebGL bridges accept tens of frames before blocking a draw call.
  // Poll without waiting on the JS thread. Commands remain in submission order.
  const queue=[];
  let sync=!!(gl.fenceSync && gl.clientWaitSync && gl.deleteSync);
  function reset() {
    for(const fence of queue) gl.deleteSync(fence);
    queue.length=0;
  }
  function pending(limit) {
    while(queue.length>=limit) {
      const state=gl.clientWaitSync(queue[0],0,0);
      if(state===gl.TIMEOUT_EXPIRED) return true;
      if(state===gl.WAIT_FAILED) {reset();sync=false;break;}
      gl.deleteSync(queue.shift());
    }
    return false;
  }
  function finishFrame() {
    // The next frame clears the entire depth attachment. Avoid storing it
    // across the multisample resolve on tile-based GPUs.
    if(gl.invalidateFramebuffer) gl.invalidateFramebuffer(gl.FRAMEBUFFER,[gl.DEPTH]);
    if(!sync) return;
    const fence=gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE,0);
    if(fence) {queue.push(fence);gl.flush();}
  }
  return {buffer,texture,dispose,beginFrame,submit,startPrograms,finishPrograms,pending,finishFrame,reset};
}
