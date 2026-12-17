'use strict';

// Both players compile the same shader. Only bounded numbers are emitted into
// WGSL. Never interpolate a field name or a fragment supplied by the project.
const ranges = {
  brightness:[-128,128], contrast:[0,512], saturation:[0,256],
  vignette_strength:[0,256], vignette_radius:[0,256],
  bloom_threshold:[0,255], bloom_strength:[0,256]
};

function validatePost(volume) {
  const keys=Object.keys(ranges);
  if (!volume || typeof volume!=='object' || Array.isArray(volume) ||
      Object.keys(volume).length!==keys.length+3 ||
      !['format','enabled','tonemap',...keys].every(k=>Object.prototype.hasOwnProperty.call(volume,k)) ||
      volume.format!=='be.post/1' || typeof volume.enabled!=='boolean' || typeof volume.tonemap!=='boolean')
    throw Error('Invalid be.post/1 volume');
  for (const k of keys) {
    const v=volume[k], [lo,hi]=ranges[k];
    if (!Number.isInteger(v) || v<lo || v>hi) throw Error('Invalid post setting: '+k);
  }
  return volume;
}

function shader(p) {
  // Coordinates use the backing surface; bloom taps and the vignette are
  // relative to the picture, not to the surrounding black bars.
  const bloom=p.bloom_strength===0?'':`
  var glow=vec3f(0.0);
  for (var y=-2; y<=2; y++) {
    for (var x=-2; x<=2; x++) {
      let q=clamp(pixel+vec2i(x,y),origin,origin+size-vec2i(1));
      let sampleRGB=floor(textureLoad(scene,q,0).rgb*255.0+0.5);
      if (luma(sampleRGB)>${p.bloom_threshold}.0) {
        glow+=sampleRGB*f32((3-abs(x))*(3-abs(y)));
      }
    }
  }
  rgb=min(rgb+glow*(${p.bloom_strength}.0/(81.0*256.0)),vec3f(255.0));`;
  const vignette=p.vignette_strength===0 || p.vignette_radius===256?'':`
  let wh=vec2f(size);
  let d=vec2f(pixel-origin)*2.0+1.0-wh;
  let radius=${p.vignette_radius}.0/256.0;
  let distance2=dot(d,d)/dot(wh,wh);
  let fade=clamp((distance2-radius*radius)/(1.0-radius*radius),0.0,1.0);
  rgb*=1.0-fade*(${p.vignette_strength}.0/256.0);`;
  return `
@group(0) @binding(0) var scene:texture_2d<f32>;
@group(0) @binding(1) var<uniform> bounds:vec4u;

@vertex fn vertex(@builtin(vertex_index) id:u32) -> @builtin(position) vec4f {
  return vec4f(select(-1.0,3.0,id==1u),select(-1.0,3.0,id==2u),0.0,1.0);
}

fn luma(rgb:vec3f) -> f32 {
  return dot(rgb,vec3f(54.0,183.0,19.0))/256.0;
}

@fragment fn fragment(@builtin(position) pos:vec4f) -> @location(0) vec4f {
  let pixel=vec2i(pos.xy);
  let origin=vec2i(bounds.xy);
  let size=vec2i(bounds.zw);
  let src=textureLoad(scene,pixel,0);
  var rgb=floor(src.rgb*255.0+0.5);
  ${bloom}
  ${p.tonemap?'rgb=(rgb*255.0)/(rgb+255.0);':''}
  rgb=clamp((rgb-128.0)*(${p.contrast}.0/256.0)+128.0+(${p.brightness}.0),vec3f(0.0),vec3f(255.0));
  let gray=vec3f(luma(rgb));
  rgb=gray+(rgb-gray)*(${p.saturation}.0/256.0);
  ${vignette}
  return vec4f(rgb/255.0,src.a);
}`;
}

async function createPost(device,format,volume) {
  if (!validatePost(volume).enabled) return null;
  if (format!=='bgra8unorm' && format!=='rgba8unorm') throw Error('Expected 8-bit WebGPU canvas');
  const label='BlackEngine Post FX';
  const module=device.createShaderModule({label,code:shader(volume)});
  const descriptor={label,layout:'auto',vertex:{module,entryPoint:'vertex'},
    fragment:{module,entryPoint:'fragment',targets:[{format}]}};
  const pipeline=typeof device.createRenderPipelineAsync==='function'
    ? await device.createRenderPipelineAsync(descriptor) : device.createRenderPipeline(descriptor);
  const layout=pipeline.getBindGroupLayout(0);
  // Mini-game hosts need not expose the WebGPU flag globals.
  const buffer=device.createBuffer({label,size:16,usage:64|8}); // UNIFORM | COPY_DST
  const values=new Uint32Array(4);
  let surface,closed=false;

  function target(width,height) {
    if (closed) throw Error('Post pass closed');
    if (surface && width===surface.width && height===surface.height) return surface.view;
    const max=device.limits.maxTextureDimension2D;
    if (!Number.isInteger(width) || !Number.isInteger(height) || width<1 || height<1 ||
        width>max || height>max) throw Error('Invalid post surface dimensions');
    const texture=device.createTexture({label,format,size:[width,height],usage:16|4}); // RENDER_ATTACHMENT | TEXTURE_BINDING
    try {
      const view=texture.createView();
      const group=device.createBindGroup({label,layout,entries:[
        {binding:0,resource:view},{binding:1,resource:{buffer}}
      ]});
      if (surface) surface.texture.destroy();
      surface={width,height,texture,view,group};
      return view;
    } catch (error) {
      texture.destroy();
      throw error;
    }
  }

  function draw(encoder,canvasView,rect) {
    if (!surface) throw Error('Post target not ready');
    const {width,height,group}=surface;
    const x=rect?rect.left:0, y=rect?rect.top:0;
    const w=rect?rect.vw:width, h=rect?rect.vh:height;
    if (!Number.isInteger(x) || !Number.isInteger(y) || !Number.isInteger(w) || !Number.isInteger(h) ||
        x<0 || y<0 || w<1 || h<1 || x+w>width || y+h>height) throw Error('Invalid post viewport');
    if (values[0]!==x || values[1]!==y || values[2]!==w || values[3]!==h) {
      values[0]=x; values[1]=y; values[2]=w; values[3]=h;
      device.queue.writeBuffer(buffer,0,values);
    }
    const pass=encoder.beginRenderPass({label,colorAttachments:[{
      view:canvasView,clearValue:[0,0,0,1],loadOp:'clear',storeOp:'store'
    }]});
    pass.setScissorRect(x,y,w,h);
    pass.setPipeline(pipeline);
    pass.setBindGroup(0,group);
    pass.draw(3);
    pass.end();
  }

  function destroy() {
    if (closed) return;
    closed=true;
    if (surface) surface.texture.destroy();
    surface=undefined;
    buffer.destroy();
  }
  return {target,draw,destroy};
}

module.exports={validatePost,createPost};
