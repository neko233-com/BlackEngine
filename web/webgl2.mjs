// Browser WebGL2 host. The Wang vertex streams, uniforms and instance order
// are shared with player.wgsl, sprites.wgsl and the Wang emitter ABI.
const preamble = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
precision highp sampler2DArray;
vec3 unpackRGB(uint rgb) {
  return vec3(rgb >> 16u, (rgb >> 8u) & 255u, rgb & 255u) / 255.0;
}
`;

const meshVertex = `
layout(location=0) in vec3 position;
layout(location=1) in vec3 normal;
layout(location=2) in float color;
layout(location=3) in vec3 pivot;
layout(location=4) in float material;
layout(std140) uniform Camera {
  mat4 vp;
  vec4 sun;
  vec4 frame;
  vec4 motion; // lift, portrait fit, two padding floats
  vec4 poses[17];
};
out vec3 albedo;
out vec2 uv;
flat out uint layer;
vec3 yaw(vec3 v, float angle) {
  float s=sin(angle), c=cos(angle);
  return vec3(c*v.x+s*v.z, v.y, c*v.z-s*v.x);
}
void main() {
  uint actor=uint(material)>>10u, surface=uint(material)&1023u;
  uint bits=surface<2u ? surface*7u : surface-256u;
  vec4 pose=actor>0u ? poses[actor] : vec4(0);
  float spin=float(bits&1u);
  float angle=frame.z*spin+pose.w;
  vec3 local=position-pivot;
  vec3 p=yaw(local,angle)+pivot+vec3(0,motion.x*spin,0)+pose.xyz;
  // BE2 uses OpenGL clip depth directly, including its negative half.
  gl_Position=vp*vec4(yaw(p,poses[0].x),1);
  gl_Position.xy*=vec2(frame.y,1)*motion.y;
  if (pose.w==100.0) gl_Position=vec4(2,2,2,1);
  float diffuse=max(0.0,dot(yaw(normal,angle),-sun.xyz));
  uint rgb=uint((bits&2u)!=0u && frame.w>=0.0 ? frame.w : color);
  albedo=unpackRGB(rgb)*clamp(frame.x+diffuse*sun.w,0.0,1.0);
  vec3 a=abs(normal);
  uv=a.x>=a.y && a.x>=a.z ? local.zy : (a.y>=a.z ? local.xz : local.xy);
  layer=bits>>2u;
}`;

const meshFragment = `
in vec3 albedo;
in vec2 uv;
flat in uint layer;
uniform sampler2DArray detail;
out vec4 result;
void main() {
  vec3 rgb=albedo;
  if (layer>0u && layer<=uint(textureSize(detail,0).z)) {
    vec4 texel=textureLod(detail,vec3(uv,float(layer-1u)),0.0);
    rgb*=mix(vec3(1),texel.rgb,texel.a);
  }
  result=vec4(rgb,1);
}`;

const spriteVertex = `
layout(location=0) in vec4 rect;
layout(location=1) in vec4 style;
uniform vec2 viewport;
out vec2 uv;
flat out ivec2 origin;
flat out int hdLayer;
flat out vec4 tint;
void main() {
  int i=gl_VertexID;
  uv=vec2((i==1||i==4||i==5)?1.0:0.0,(i==2||i==3||i==5)?1.0:0.0);
  vec2 delta=(uv-0.5)*abs(rect.zw)*viewport;
  float c=cos(style.w), s=sin(style.w);
  vec2 center=rect.xy+mat2(c,s,-s,c)*delta/viewport;
  gl_Position=vec4(center*vec2(2,-2)+vec2(-1,1),0,1);
  if (rect.z<0.0) uv.x=1.0-uv.x;
  int tile=int(style.x);
  // HD layer protocol (shared with WGL/Vulkan/Metal/WGSL): tile >= 4096
  // selects a full-resolution texture-array layer.
  hdLayer=tile>=4096 ? tile-4096 : -1;
  origin=ivec2(tile%16,tile/16)*32;
  tint=vec4(unpackRGB(uint(style.y)),style.z);
}`;
const spriteFragment = `
in vec2 uv;
flat in ivec2 origin;
flat in int hdLayer;
flat in vec4 tint;
uniform sampler2D atlas;
uniform sampler2DArray hdMap;
out vec4 result;
void main() {
  if (hdLayer>=0) {
    result=textureLod(hdMap,vec3(uv,float(hdLayer)),0.0)*tint;
    return;
  }
  ivec2 p=clamp(ivec2(floor(uv*32.0+1.0/8192.0)),ivec2(0),ivec2(31));
  result=texelFetch(atlas,origin+p,0)*tint;
}`;

const particleVertex = `
layout(location=0) in vec4 center;
layout(location=1) in vec4 style;
out vec2 corner;
flat out vec4 tint;
void main() {
  int i=gl_VertexID;
  // Same six corners as web/particles.mjs particleVertex.
  corner=i==0 ? vec2(-1.0,-1.0)
       : i==1 ? vec2( 1.0,-1.0)
       : i==2 || i==4 ? vec2( 1.0, 1.0)
       : i==5 ? vec2(-1.0, 1.0) : vec2(-1.0,-1.0);
  gl_Position=vec4(center.xy+corner*style.xy,center.zw);
  tint=vec4(unpackRGB(uint(style.z)),style.w);
}`;
const particleFragment = `
in vec2 corner;
flat in vec4 tint;
out vec4 result;
void main() {
  result=vec4(tint.rgb,tint.a*max(0.0,1.0-dot(corner,corner)));
}`;

const screenVertex = `
void main(){
  gl_Position=vec4(gl_VertexID==1 ? 3 : -1,gl_VertexID==2 ? 3 : -1,0,1);
}`;
// Same be.post/1 arithmetic as minigame/runtime/post.js. Only validated
// numeric uniforms cross the boundary. No project-provided shader text.
const postFragment = `
uniform sampler2D scene;
uniform ivec4 bounds;
uniform vec4 tone;
uniform vec4 lens;
out vec4 result;
float luma(vec3 c){return dot(c,vec3(54,183,19))/256.0;}
void main(){
  ivec2 pixel=ivec2(gl_FragCoord.xy);
  vec4 src=texelFetch(scene,pixel,0);
  vec3 rgb=floor(src.rgb*255.0+0.5);
  if(lens.y>0.0){
    vec3 glow=vec3(0.0);
    for(int j=-2;j<=2;j++) for(int i=-2;i<=2;i++){
      ivec2 p=clamp(pixel+ivec2(i,j),bounds.xy,bounds.xy+bounds.zw-ivec2(1));
      vec3 c=floor(texelFetch(scene,p,0).rgb*255.0+0.5);
      if(luma(c)>lens.x)glow+=c*float((3-abs(i))*(3-abs(j)));
    }
    rgb=min(rgb+glow*(lens.y/(81.0*256.0)),vec3(255.0));
  }
  if(tone.w>0.0)rgb=(rgb*255.0)/(rgb+255.0);
  rgb=clamp((rgb-128.0)*(tone.y/256.0)+128.0+tone.x,0.0,255.0);
  vec3 gray=vec3(luma(rgb));
  rgb=gray+(rgb-gray)*(tone.z/256.0);
  if(lens.z>0.0 && lens.w<256.0){
    vec2 wh=vec2(bounds.zw);
    vec2 d=vec2(pixel-bounds.xy)*2.0+1.0-wh;
    float r=lens.w/256.0;
    float fade=clamp((dot(d,d)/dot(wh,wh)-r*r)/(1.0-r*r),0.0,1.0);
    rgb*=1.0-fade*(lens.z/256.0);
  }
  result=vec4(rgb/255.0,src.a);
}`;

// The canvas belongs exclusively to this renderer. A context loss ends that
// session. Staged assets have independent lifetimes until accepted or rejected.
export function createWebGL2(canvas,sprites,fail,volume=null,smooth=false) {
  const gl=canvas.getContext("webgl2",{alpha:false,antialias:smooth && !volume && !sprites,depth:!sprites,stencil:false});
  if (!gl || typeof gl.drawArraysInstanced!=="function") throw Error("WebGL2 unavailable");
  const limits=gl.getParameter(gl.MAX_VIEWPORT_DIMS);
  const limit=Math.min(gl.getParameter(gl.MAX_TEXTURE_SIZE),gl.getParameter(gl.MAX_RENDERBUFFER_SIZE),limits[0],limits[1]);
  const target=sprites ? gl.TEXTURE_2D : gl.TEXTURE_2D_ARRAY;
  const release=new Set();
  let closed=false;
  function lost() {
    if (closed) return;
    destroy();
    fail(Error("WebGL2 context lost"));
  }
  function available() {
    if (closed || gl.isContextLost()) throw Error("Inactive WebGL2 renderer");
  }
  function check(action) {
    const error=gl.getError();
    if (error!==gl.NO_ERROR) throw Error("WebGL2 "+action+" failed: "+error);
  }
  function destroy() {
    if (closed) return;
    closed=true;
    if (canvas.removeEventListener) canvas.removeEventListener("webglcontextlost",lost);
    gl.useProgram(null);
    gl.bindVertexArray(null);
    for (const dispose of release) dispose();
  }
  function own(cleanup) {
    const dispose=()=>{ if (release.delete(dispose)) cleanup(); };
    release.add(dispose);
    return dispose;
  }
  function alloc(object) {
    if (!object) throw Error("WebGL2 allocation failed");
    return object;
  }
  function program(vs,fs) {
    const p=alloc(gl.createProgram());
    own(()=>gl.deleteProgram(p));
    for (const [type,src] of [[gl.VERTEX_SHADER,vs],[gl.FRAGMENT_SHADER,fs]]) {
      const shader=alloc(gl.createShader(type));
      try {
        gl.shaderSource(shader,preamble+src);
        gl.compileShader(shader);
        if (!gl.getShaderParameter(shader,gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader));
        gl.attachShader(p,shader);
      } finally { gl.deleteShader(shader); }
    }
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p,gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(p));
    return p;
  }
  function buffer(instances,data) {
    const handle=alloc(gl.createBuffer());
    const vao=gl.createVertexArray();
    const dispose=own(()=>{gl.deleteVertexArray(vao);gl.deleteBuffer(handle);});
    try {
      gl.bindVertexArray(alloc(vao));
      gl.bindBuffer(gl.ARRAY_BUFFER,handle);
      gl.bufferData(gl.ARRAY_BUFFER,data,instances ? gl.DYNAMIC_DRAW : gl.STATIC_DRAW);
      const layout=instances ? [4,4] : [3,3,1,3,1];
      let offset=0;
      for (let i=0;i<layout.length;i++) {
        gl.enableVertexAttribArray(i);
        gl.vertexAttribPointer(i,layout[i],gl.FLOAT,false,instances?32:44,offset);
        if (instances) gl.vertexAttribDivisor(i,1);
        offset+=layout[i]*4;
      }
      gl.bindVertexArray(null);
      check("vertex upload");
      return {handle,vao,size:instances ? data : data.byteLength,destroy:dispose};
    } catch (error) { dispose();throw error; }
  }
  function upload(data) {
    available();
    if (sprites || !(data instanceof Float32Array) || !data.length || data.length%33) throw Error("Invalid BE2 triangle stream");
    return buffer(false,data);
  }
  function uploadTexture({width,height,layers,pixels,image}) {
    available();
    if (![width,height,layers].every(Number.isInteger) || width<1 || height<1 || width>limit || height>limit ||
        layers<1 || layers>64 || (sprites && (layers!==1 || width!==512 || height!==512)) ||
        (image ? (!sprites || image.width!==width || image.height!==height) :
          (!ArrayBuffer.isView(pixels) || pixels.BYTES_PER_ELEMENT!==1 || pixels.length!==width*height*layers*4)))
      throw Error("Invalid WebGL2 texture");
    const handle=alloc(gl.createTexture());
    const dispose=own(()=>gl.deleteTexture(handle));
    try {
      gl.bindTexture(target,handle);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,false);
      gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL,false);
      gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL,gl.NONE);
      const filter=sprites ? gl.NEAREST : gl.LINEAR;
      gl.texParameteri(target,gl.TEXTURE_MIN_FILTER,filter);
      gl.texParameteri(target,gl.TEXTURE_MAG_FILTER,filter);
      if (image) gl.texImage2D(target,0,gl.RGBA8,gl.RGBA,gl.UNSIGNED_BYTE,image);
      else if (sprites) gl.texImage2D(target,0,gl.RGBA8,width,height,0,gl.RGBA,gl.UNSIGNED_BYTE,pixels);
      else gl.texImage3D(target,0,gl.RGBA8,width,height,layers,0,gl.RGBA,gl.UNSIGNED_BYTE,pixels);
      check("texture upload");
      return {texture:{handle,destroy:dispose}};
    } catch (error) { dispose();throw error; }
  }
  // Full-resolution HD art layers (tile >= 4096) live in a linearly filtered
  // 2D texture array. Layers may be decoded images (PNG/WebP) or raw RGBA.
  function uploadArray({width,height,layers,pixels,images}) {
    available();
    const count=Array.isArray(images) ? images.length : layers;
    if (![width,height,count].every(Number.isInteger) || width<1 || height<1 || width>limit || height>limit ||
        count<1 || count>64) throw Error("Invalid WebGL2 HD layer texture");
    if (images) {
      if (!Array.isArray(images) || images.length!==count || pixels!==undefined)
        throw Error("Invalid WebGL2 HD layer images");
      for (const image of images) {
        if (!image || image.width!==width || image.height!==height)
          throw Error("Invalid WebGL2 HD layer image size");
      }
    } else if (!ArrayBuffer.isView(pixels) || pixels.BYTES_PER_ELEMENT!==1 || pixels.length!==width*height*count*4)
      throw Error("Invalid WebGL2 HD layer pixels");
    const handle=alloc(gl.createTexture());
    const dispose=own(()=>gl.deleteTexture(handle));
    try {
      gl.bindTexture(gl.TEXTURE_2D_ARRAY,handle);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,false);
      gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL,false);
      gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL,gl.NONE);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_MIN_FILTER,gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
      if (images) {
        gl.texImage3D(gl.TEXTURE_2D_ARRAY,0,gl.RGBA8,width,height,count,0,gl.RGBA,gl.UNSIGNED_BYTE,null);
        for (let i=0;i<count;i++)
          gl.texSubImage3D(gl.TEXTURE_2D_ARRAY,0,0,0,i,width,height,1,gl.RGBA,gl.UNSIGNED_BYTE,images[i]);
      } else {
        gl.texImage3D(gl.TEXTURE_2D_ARRAY,0,gl.RGBA8,width,height,count,0,gl.RGBA,gl.UNSIGNED_BYTE,pixels);
      }
      check("HD texture upload");
      return {texture:{handle,destroy:dispose},width,height,layers:count};
    } catch (error) { dispose();throw error; }
  }

  // Allocate an empty 2D texture array so HD layers can be uploaded lazily.
  // Used by the mini-game runtime; browser player still uploads in one call.
  function createArrayTexture({width,height,layers}) {
    available();
    if (![width,height,layers].every(Number.isInteger) || width<1 || height<1 || width>limit || height>limit ||
        layers<1 || layers>64) throw Error("Invalid WebGL2 HD layer texture");
    const maxLayers=gl.getParameter(gl.MAX_ARRAY_TEXTURE_LAYERS);
    if (typeof maxLayers==="number" && maxLayers>0 && layers>maxLayers)
      throw Error("WebGL2 HD layer count exceeds MAX_ARRAY_TEXTURE_LAYERS");
    const handle=alloc(gl.createTexture());
    const dispose=own(()=>gl.deleteTexture(handle));
    const loadedLayers=new Set();
    try {
      gl.bindTexture(gl.TEXTURE_2D_ARRAY,handle);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,false);
      gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL,false);
      gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL,gl.NONE);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_MIN_FILTER,gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
      gl.texImage3D(gl.TEXTURE_2D_ARRAY,0,gl.RGBA8,width,height,layers,0,gl.RGBA,gl.UNSIGNED_BYTE,null);
      check("HD texture allocation");
      return {
        texture:{handle,destroy:dispose},width,height,layers,
        loaded(){return loadedLayers.size;},
        setLayer(index,source) {
          available();
          if (!Number.isInteger(index) || index<0 || index>=layers) throw Error("Invalid HD layer index");
          if (!source || typeof source!=="object") throw Error("Invalid HD layer source");
          if (source.image) {
            if (source.image.width!==width || source.image.height!==height)
              throw Error("Invalid HD layer image size");
          } else if (!ArrayBuffer.isView(source.pixels) || source.pixels.BYTES_PER_ELEMENT!==1 ||
                     source.pixels.length!==width*height*4) {
            throw Error("Invalid HD layer pixels");
          }
          gl.bindTexture(gl.TEXTURE_2D_ARRAY,handle);
          gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,false);
          gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL,false);
          gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL,gl.NONE);
          if (source.image)
            gl.texSubImage3D(gl.TEXTURE_2D_ARRAY,0,0,0,index,width,height,1,gl.RGBA,gl.UNSIGNED_BYTE,source.image);
          else
            gl.texSubImage3D(gl.TEXTURE_2D_ARRAY,0,0,0,index,width,height,1,gl.RGBA,gl.UNSIGNED_BYTE,source.pixels);
          check("HD layer upload");
          loadedLayers.add(index);
        }
      };
    } catch (error) { dispose();throw error; }
  }

  let base,viewport,hdLocation,hdFallback,camera,instances,particlePass,stream,post,bounds,frame,color,depth;
  let cached=0,fw=0,fh=0;
  function setupPost() {
    post=program(screenVertex,postFragment);
    gl.useProgram(post);
    bounds=gl.getUniformLocation(post,"bounds");
    gl.uniform4f(gl.getUniformLocation(post,"tone"),volume.brightness,volume.contrast,volume.saturation,+volume.tonemap);
    gl.uniform4f(gl.getUniformLocation(post,"lens"),volume.bloom_threshold,volume.bloom_strength,
      volume.vignette_strength,volume.vignette_radius);
    frame=alloc(gl.createFramebuffer());own(()=>gl.deleteFramebuffer(frame));
    color=alloc(gl.createTexture());own(()=>gl.deleteTexture(color));
    gl.bindTexture(gl.TEXTURE_2D,color);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.NEAREST);
    if (!sprites) { depth=alloc(gl.createRenderbuffer());own(()=>gl.deleteRenderbuffer(depth)); }
  }
  function resize(w,h) {
    if (fw===w && fh===h) return;
    gl.bindTexture(gl.TEXTURE_2D,color);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA8,w,h,0,gl.RGBA,gl.UNSIGNED_BYTE,null);
    gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,color,0);
    if (depth) {
      gl.bindRenderbuffer(gl.RENDERBUFFER,depth);
      gl.renderbufferStorage(gl.RENDERBUFFER,gl.DEPTH_COMPONENT24,w,h);
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER,gl.DEPTH_ATTACHMENT,gl.RENDERBUFFER,depth);
    }
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE) throw Error("Incomplete WebGL2 post surface");
    check("post resize");
    fw=w;fh=h;
  }
  function blend() {
    gl.enable(gl.BLEND);
    gl.blendFuncSeparate(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA,gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
    gl.disable(gl.CULL_FACE);
  }
  function drawParticles(particles,width,height,uniforms) {
    if (!particles || !particles.mode) return;
    if (!particlePass) {
      particlePass=program(particleVertex,particleFragment);
      stream=buffer(true,4096*32);
    }
    const data=particles.draw(width,height,uniforms);
    if (!particles.count) return;
    gl.useProgram(particlePass);
    gl.bindVertexArray(stream.vao);
    gl.bindBuffer(gl.ARRAY_BUFFER,stream.handle);
    gl.bufferSubData(gl.ARRAY_BUFFER,0,data);
    blend();
    gl.depthMask(false);
    if (particles.mode===1) gl.depthFunc(gl.LEQUAL);
    else gl.disable(gl.DEPTH_TEST);
    gl.drawArraysInstanced(gl.TRIANGLES,0,6,particles.count);
  }
  function draw({uniforms,vbo,pages,detail,hd,batch,start=0,count,width,height,view,particles}) {
    available();
    const w=gl.drawingBufferWidth,h=gl.drawingBufferHeight;
    const x=view ? (view.left!==undefined ? view.left : (view.x!==undefined ? view.x : 0)) : 0;
    const vw=view ? (view.vw!==undefined ? view.vw : (view.width!==undefined ? view.width : w)) : w;
    const vh=view ? (view.vh!==undefined ? view.vh : (view.height!==undefined ? view.height : h)) : h;
    const top=view ? (view.top!==undefined ? view.top : (view.y!==undefined ? view.y : 0)) : 0;
    const y=h-vh-top;
    gl.bindFramebuffer(gl.FRAMEBUFFER,post ? frame : null);
    if (post) resize(w,h);
    gl.viewport(x,y,vw,vh);
    gl.disable(gl.SCISSOR_TEST);
    gl.depthMask(true);
    if (view) gl.clearColor(0,0,0,1);
    else gl.clearColor(21/255,33/255,56/255,1);
    gl.clear(gl.COLOR_BUFFER_BIT | (sprites ? 0 : gl.DEPTH_BUFFER_BIT));
    gl.useProgram(base);
    if (sprites) {
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D,detail.texture.handle);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D_ARRAY,hd ? hd.texture.handle : hdFallback);
      gl.activeTexture(gl.TEXTURE0);
      if (!Number.isInteger(count) || count<0 || count>1024 || (!batch && count!==cached)) throw Error("Invalid sprite count");
      gl.bindVertexArray(instances.vao);
      if (batch && count) {
        if (!(batch instanceof Float32Array) || !Number.isInteger(start) || start<0 || start+count*8>batch.length)
          throw Error("Invalid sprite instances");
        gl.bindBuffer(gl.ARRAY_BUFFER,instances.handle);
        gl.bufferSubData(gl.ARRAY_BUFFER,0,batch,start,count*8);
        cached=count;
      }
      gl.uniform2f(viewport,width,height);
      blend();
      gl.disable(gl.DEPTH_TEST);
      gl.drawArraysInstanced(gl.TRIANGLES,0,6,count);
    } else {
      gl.bindTexture(target,detail.texture.handle);
      gl.enable(gl.CULL_FACE);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LESS);
      gl.disable(gl.BLEND);
      gl.bindBuffer(gl.UNIFORM_BUFFER,camera);
      gl.bufferSubData(gl.UNIFORM_BUFFER,0,uniforms,0,96);
      for (const page of pages ?? [vbo]) {
        gl.bindVertexArray(page.vao);
        gl.drawArrays(gl.TRIANGLES,0,page.size/44);
      }
    }
    drawParticles(particles,width,height,uniforms);
    if (post) {
      gl.bindFramebuffer(gl.FRAMEBUFFER,null);
      if (view) gl.clear(gl.COLOR_BUFFER_BIT);
      gl.disable(gl.BLEND);gl.disable(gl.DEPTH_TEST);gl.disable(gl.CULL_FACE);
      gl.bindVertexArray(null);
      gl.useProgram(post);
      gl.uniform4i(bounds,x,y,vw,vh);
      gl.bindTexture(gl.TEXTURE_2D,color);
      gl.drawArrays(gl.TRIANGLES,0,3);
    }
  }

  try {
    if (canvas.addEventListener) canvas.addEventListener("webglcontextlost",lost);
    gl.disable(gl.DITHER);
    base=sprites ? program(spriteVertex,spriteFragment) : program(meshVertex,meshFragment);
    if (sprites) {
      viewport=gl.getUniformLocation(base,"viewport");
      hdLocation=gl.getUniformLocation(base,"hdMap");
      gl.useProgram(base);
      gl.uniform1i(gl.getUniformLocation(base,"atlas"),0);
      gl.uniform1i(hdLocation,1);
      instances=buffer(true,1024*32);
      // 1x1 white array layer keeps the HD sampler complete when a project
      // does not use tile >= 4096 layers.
      hdFallback=alloc(gl.createTexture());own(()=>gl.deleteTexture(hdFallback));
      gl.bindTexture(gl.TEXTURE_2D_ARRAY,hdFallback);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_MIN_FILTER,gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D_ARRAY,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
      gl.texImage3D(gl.TEXTURE_2D_ARRAY,0,gl.RGBA8,1,1,1,0,gl.RGBA,gl.UNSIGNED_BYTE,new Uint8Array([255,255,255,255]));
    } else {
      camera=alloc(gl.createBuffer());own(()=>gl.deleteBuffer(camera));
      gl.bindBuffer(gl.UNIFORM_BUFFER,camera);
      gl.bufferData(gl.UNIFORM_BUFFER,96*4,gl.DYNAMIC_DRAW);
      gl.uniformBlockBinding(base,gl.getUniformBlockIndex(base,"Camera"),0);
      gl.bindBufferBase(gl.UNIFORM_BUFFER,0,camera);
    }
    if (volume && volume.enabled) setupPost();
    check("setup");
    return {limit,upload,uploadTexture,uploadArray,createArrayTexture,draw,destroy};
  } catch (error) { destroy();throw error; }
}
