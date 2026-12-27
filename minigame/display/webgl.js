'use strict';
// BlackEngine display ABI. The device only consumes passes, it never simulates a scene.
function createDevice(gl, index, memory, image) {
  const resources=new Map(), pipelines=new Map();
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
  let serial=0, active, viewport;
  const save=value=>{resources.set(++serial,value);return serial;};
  const glBuffer=(target,data)=>{
    const obj=gl.createBuffer();
    gl.bindBuffer(target,obj);
    gl.bufferData(target,data,gl.STATIC_DRAW);
    return obj;
  };
  function buffer(ptr,size) {
    const data=new Uint8Array(memory(),ptr,size);
    // GL disallows aliasing an element buffer with a vertex buffer.
    return save({vertices:glBuffer(gl.ARRAY_BUFFER,data),indices:glBuffer(gl.ELEMENT_ARRAY_BUFFER,data)});
  }
  function texture(ptr,w,h,d,type,flags) {
    const value=gl.createTexture(), target=d>1?gl.TEXTURE_3D:gl.TEXTURE_2D;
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
    else {gl.deleteBuffer(r.vertices);gl.deleteBuffer(r.indices);}
    resources.delete(id);
  }
  function pipeline(name) {
    if(pipelines.has(name)) return pipelines.get(name);
    const program=gl.createProgram();
    for(const ext of ['vert','frag']){
      const source=index.shaders[name+'.'+ext];
      if(!source) throw Error('Missing shader '+name);
      const shader=gl.createShader(ext==='vert'?gl.VERTEX_SHADER:gl.FRAGMENT_SHADER);
      gl.shaderSource(shader,source);
      gl.compileShader(shader);
      if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS)) throw Error(name+'.'+ext+': '+gl.getShaderInfoLog(shader));
      gl.attachShader(program,shader);
      gl.deleteShader(shader);
    }
    attributes.forEach((key,i)=>gl.bindAttribLocation(program,i,key));
    gl.linkProgram(program);
    if(!gl.getProgramParameter(program,gl.LINK_STATUS)) throw Error(name+': '+gl.getProgramInfoLog(program));
    gl.useProgram(program);
    const uniforms=[],units=[],slots=[];
    attributes.forEach((k,i)=>{
      if(gl.getAttribLocation(program,k)!==-1) {
        slots.push(i);
        if(i===6) slots.push(7,8,9);
      }
    });
    for(let i=0;i<gl.getProgramParameter(program,gl.ACTIVE_UNIFORMS);++i) {
      const u=gl.getActiveUniform(program,i), loc=gl.getUniformLocation(program,u.name);
      if(u.type===gl.SAMPLER_2D || u.type===gl.SAMPLER_3D) {
        const slot=Math.max(0,samplers.indexOf(u.name));
        gl.uniform1i(loc,slot);
        units.push(slot);
      } else {
        if(fields[u.name]===undefined) throw Error('Unknown uniform '+u.name);
        uniforms.push({type:u.type,loc,offset:fields[u.name]});
      }
    }
    active=null;
    const obj={program,uniforms,slots,units};
    pipelines.set(name,obj);
    return obj;
  }
  function beginFrame(w,h) {
    const scale=Math.min(w/index.profile.width,h/index.profile.height);
    const width=Math.round(scale*index.profile.width),height=Math.round(scale*index.profile.height);
    viewport=[(w-width)>>1,(h-height)>>1,width,height];
    gl.disable(gl.SCISSOR_TEST);
    gl.depthMask(true);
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
      for(let i=0;i<10;i++) {
        if(p.slots.indexOf(i)<0) gl.disableVertexAttribArray(i);
        else {gl.enableVertexAttribArray(i);gl.vertexAttribDivisor(i,i<5?0:1);}
      }
      active=p;
    }
    (flags&1)?gl.enable(gl.DEPTH_TEST):gl.disable(gl.DEPTH_TEST);
    (flags&4)?gl.enable(gl.BLEND):gl.disable(gl.BLEND);
    gl.depthMask(!!(flags&2));
    const floats=new Float32Array(heap,params,512), ints=new Int32Array(heap,params,512);
    for(const u of p.uniforms) {
      const n=u.offset,l=u.loc;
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
      const r=resources.get(ids[unit]);
      if(r) {gl.activeTexture(gl.TEXTURE0+unit);gl.bindTexture(r.target,r.texture);}
    }
    if(!mesh) {gl.drawArrays(gl.TRIANGLE_STRIP,0,4);return;}
    const r=resources.get(mesh), streams=new Uint32Array(heap,offsets,7);
    gl.bindBuffer(gl.ARRAY_BUFFER,r.vertices);
    for(const i of p.slots) gl.vertexAttribPointer(i,widths[i],gl.FLOAT,false,i<5?widths[i]*4:64,
      i<6?streams[i]:streams[6]+(i-6)*12);
    if(count) {
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,r.indices);
      gl.drawElementsInstanced(gl.TRIANGLES,count,gl.UNSIGNED_INT,start,instances);
    } else gl.drawArraysInstanced(gl.TRIANGLES,0,vertices,instances);
  }
  function warmProgram() {
    while(compileQueue.length) {
      const name=compileQueue.shift();
      if(!pipelines.has(name)) {pipeline(name);return;}
    }
  }
  return {buffer,texture,dispose,beginFrame,submit,warmProgram};
}
