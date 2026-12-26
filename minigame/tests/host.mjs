import assert from 'node:assert/strict';

// Deterministic contract double, not a WGSL interpreter or device probe.
// verify-package runs the real shader on a browser adapter separately.
function imageSize(bytes) {
  if (bytes[0]===0x89 && bytes.toString('latin1',1,4)==='PNG')
    return {width:bytes.readUInt32BE(16),height:bytes.readUInt32BE(20)};
  if (bytes[0]===0xff && bytes[1]===0xd8) {
    for (let p=2;p+4<=bytes.length;) {
      assert.equal(bytes[p],0xff);
      while (bytes[p]===0xff) p++;
      const marker=bytes[p++];
      if (marker===0xd9 || marker===0xda) break;
      const length=bytes.readUInt16BE(p);
      if ([0xc0,0xc1,0xc2].includes(marker))
        return {width:bytes.readUInt16BE(p+5),height:bytes.readUInt16BE(p+3)};
      p+=length;
    }
  }
  throw Error('Unsupported test image');
}
function graphics({limit=4096,format='bgra8unorm'}={}) {
  const contexts=[],draws=[],uploads=[],uniforms=[],viewports=[],atlases=[],shaders=[],hdLayers=[];
  const resources=new Set(),listeners=new Map(),postDraws=[],targets=[];
  const VERTEX=32,UNIFORM=64;
  let lose,configured;
  const lost=new Promise(resolve=>{lose=resolve;});
  function track(object) {
    resources.add(object);
    object.destroy=()=>{assert(resources.delete(object),'double GPU destroy');};
    return object;
  }
  function atlas(texture,size) {
    assert(resources.has(texture));
    assert.equal(texture.format,'rgba8unorm');
    assert(texture.usage&2); // COPY_DST
    assert(texture.usage&4); // TEXTURE_BINDING
    for (const s of [texture.size,size])
      assert.deepEqual([s.width??s[0],s.height??s[1]],[512,512]);
    if (texture.size.length) assert(texture.size[2]===1);
  }
  const queue={
    copyExternalImageToTexture({source,flipY},{texture,premultipliedAlpha,origin},size) {
      assert(resources.has(texture));
      assert(!flipY && !premultipliedAlpha);
      const [w,h,d]=[size.width??size[0],size.height??size[1],size.depthOrArrayLayers??size[2]??1];
      if (d===1 && w===512 && h===512 && texture.size[0]===512 && texture.size[1]===512) {
        atlas(texture,size);
        assert.deepEqual([source.width,source.height],[512,512]);
        assert(texture.usage&16); // RENDER_ATTACHMENT for external copies
        atlases.push(source);
        return;
      }
      assert(texture.usage&2 && texture.usage&4 && texture.usage&16); // COPY_DST | TEXTURE_BINDING | RENDER_ATTACHMENT
      assert.equal(texture.format,'rgba8unorm');
      assert.deepEqual(Array.from(texture.size),[texture.size[0],texture.size[1],texture.size[2]]);
      assert(w===texture.size[0] && h===texture.size[1] && d===1);
      assert(Array.isArray(origin) && origin[0]===0 && origin[1]===0 && origin[2]>=0 && origin[2]<texture.size[2]);
      assert.deepEqual([source.width,source.height],[w,h]);
      hdLayers.push({layer:origin[2],source});
    },
    writeTexture({texture},bytes,layout,size) {
      if (texture.size && texture.size[0]===1 && texture.size[1]===1 && texture.size[2]===1) {
        assert(resources.has(texture));assert.equal(bytes.byteLength,4);return;
      }
      atlas(texture,size);
      assert.equal(bytes.byteLength,512*512*4);assert.equal(layout.bytesPerRow,2048);
      atlases.push(bytes);
    },
    writeBuffer(buffer,offset,data,start=0,count=data.length-start) {
      // WebGPU offsets into typed arrays count elements; GPU offsets count bytes.
      assert(resources.has(buffer));assert(buffer.usage&8); // COPY_DST
      assert.equal(offset,0);assert.equal(data.BYTES_PER_ELEMENT,4);
      assert(start>=0 && count>0 && start+count<=data.length && count*4<=buffer.size);
      const bytes=new Uint8Array(data.buffer,data.byteOffset+4*start,4*count);
      if (buffer.usage&UNIFORM) uniforms.push(Array.from(data.subarray(start,start+count)));
      else {
        assert(buffer.usage&VERTEX);assert.equal(count%8,0);
        uploads.push(bytes.slice());
      }
    },
    submit(commands) {
      assert.equal(commands.length,1);
      const [batch]=commands;
      assert(batch.finished && !batch.submitted && configured);
      const [cmd,post]=batch.passes;
      assert.deepEqual(cmd.viewport,cmd.scissor);
      assert.equal(cmd.pipeline,pipeline);
      if (post) {
        assert.equal(batch.passes.length,2);
        assert.equal(post.pipeline,postPipeline);
        assert(resources.has(cmd.view) && cmd.view!==context);
        assert.equal(post.group.get(0),cmd.view);
        assert.equal(post.view,context);
        assert.deepEqual(post.scissor,cmd.viewport);
        assert.deepEqual(uniforms.at(-1),cmd.viewport);
        postDraws.push(post.scissor);
      } else assert.equal(cmd.view,context);
      batch.submitted=true;
      draws.push(cmd.instances);viewports.push(cmd.viewport);
    }
  };
  function createCommandEncoder() {
    const batch={passes:[]};
    return {
      beginRenderPass({colorAttachments:[attachment]}) {
        assert(!batch.finished && (!batch.passes.length || batch.passes.at(-1).ended));
        const cmd={view:attachment.view};
        batch.passes.push(cmd);
        assert.deepEqual(Array.from(attachment.clearValue),[0,0,0,1]);
        assert.equal(attachment.loadOp,'clear');assert.equal(attachment.storeOp,'store');
        return {
          setPipeline(p){cmd.pipeline=p;},
          setBindGroup(i,group){assert.equal(i,0);cmd.group=group;},
          setVertexBuffer(i,buffer){
            assert.equal(i,0);assert(resources.has(buffer) && (buffer.usage&VERTEX));cmd.buffer=buffer;
          },
          setViewport(x,y,w,h,min,max) {
            assert.deepEqual([min,max],[0,1]);
            assert(x>=0 && y>=0 && w>0 && h>0 && x+w<=canvas.width && y+h<=canvas.height);
            cmd.viewport=[x,y,w,h];
          },
          setScissorRect(x,y,w,h){cmd.scissor=[x,y,w,h];},
          draw(n,instances=1,first=0,base=0) {
            if (cmd.pipeline===postPipeline) {
              assert(cmd.group && !cmd.buffer && !cmd.instances && !cmd.ended);
              assert.deepEqual([n,instances,first,base],[3,1,0,0]);
              cmd.instances=instances;
              return;
            }
            assert(cmd.pipeline && cmd.group && cmd.buffer && cmd.viewport && !cmd.instances && !cmd.ended);
            assert.equal(atlases.length,1);assert(uniforms.length);
            assert.deepEqual([n,first,base],[6,0,0]);
            assert.equal(instances,uploads.at(-1).byteLength/32);
            cmd.instances=instances;
          },
          end(){assert(cmd.instances && !cmd.ended);cmd.ended=true;}
        };
      },
      finish(){assert(batch.passes.at(-1).ended && !batch.finished);batch.finished=true;return batch;}
    };
  }
  const pipeline={getBindGroupLayout(index){assert.equal(index,0);return this;}};
  const postPipeline={...pipeline};
  const device={
    limits:{maxTextureDimension2D:limit},queue,lost,createCommandEncoder,
    createBuffer(desc){return track({...desc});},
    createTexture(desc){
      if (!(desc.usage&2)) {
        assert(desc.usage&16 && desc.usage&4);
        assert.equal(desc.format,format);
        const {size}=desc;
        targets.push([size.width??size[0],size.height??size[1]]);
        assert.deepEqual(targets.at(-1),[canvas.width,canvas.height]);
      }
      return track({...desc,createView(){return this;}});
    },
    createShaderModule({code}){shaders.push(code);return {code};},
    createRenderPipelineAsync(desc){return Promise.resolve(this.createRenderPipeline(desc));},
    createRenderPipeline({label,vertex,fragment}) {
      assert.equal(vertex.module,fragment.module);
      assert.deepEqual([vertex.entryPoint,fragment.entryPoint],['vertex','fragment']);
      if (label==='BlackEngine Post FX') {
        assert(!vertex.buffers?.length);
        assert.equal(fragment.targets[0].format,format);
        return postPipeline;
      }
      const [layout]=vertex.buffers;
      assert.equal(layout.stepMode,'instance');assert.equal(layout.arrayStride,32);
      assert.deepEqual(Array.from(layout.attributes,a=>[a.shaderLocation,a.offset,a.format]),
        [[0,0,'float32x4'],[1,16,'float32x4']]);
      const [target]=fragment.targets;
      assert.equal(target.format,format);
      assert.equal(target.blend.color.srcFactor,'src-alpha');
      assert.equal(target.blend.color.dstFactor,'one-minus-src-alpha');
      assert.equal(target.blend.alpha.srcFactor,'one');
      assert.equal(target.blend.alpha.dstFactor,'one-minus-src-alpha');
      return pipeline;
    },
    createBindGroup({layout,entries}) {
      const byId=new Map(Array.from(entries,e=>[e.binding,e.resource]));
      if (layout===postPipeline) {
        assert(resources.has(byId.get(0)));
        const {buffer}=byId.get(1);
        assert(resources.has(buffer) && buffer.usage&UNIFORM);
        assert.equal(buffer.size,16);
        return byId;
      }
      assert.equal(layout,pipeline);
      assert(resources.has(byId.get(0).buffer) && (byId.get(0).buffer.usage&UNIFORM));
      assert(resources.has(byId.get(1)));
      assert(resources.has(byId.get(2))); // HD layer array view
      assert(byId.get(3) && byId.get(3).sampler,'missing HD sampler');
      assert.equal(byId.get(3).magFilter,'linear');assert.equal(byId.get(3).addressModeU,'clamp-to-edge');
      return byId;
    },
    createSampler(desc){return {...desc,sampler:true};},
    addEventListener(name,fn){assert(!listeners.has(name));listeners.set(name,fn);},
    removeEventListener(name,fn){assert.equal(listeners.get(name),fn);listeners.delete(name);}
  };
  const adapter={limits:device.limits,async requestDevice(){return track(device);}};
  const gpu={async requestAdapter(){return adapter;},getPreferredCanvasFormat:()=>format};
  const context={
    configure(desc){
      assert.equal(desc.device,device);assert.equal(desc.format,format);
      assert(desc.usage&16);assert.equal(desc.alphaMode,'opaque');
      configured=true;
    },
    unconfigure(){configured=false;},
    getCurrentTexture(){
      assert(configured && resources.has(device));
      return {createView:()=>context};
    }
  };
  const canvas={getContext(name){
    contexts.push(name);assert.equal(name,'webgpu','unexpected graphics fallback');return context;
  }};
  return {gpu,adapter,device,context,canvas,contexts,draws,uploads,uniforms,viewports,atlases,shaders,postDraws,targets,hdLayers,
    async lose(){lose({reason:'unknown',message:'adapter reset'});await lost;},
    fault(message){listeners.get('uncapturederror')({error:{message},preventDefault(){}});},
    clean(){
      assert(contexts.every(name=>name==='webgpu'),'non-WebGPU context requested');
      assert(!configured);assert.equal(resources.size,0);assert.equal(listeners.size,0);
    }
  };
}

export function platform({load,wx=true,binary=false,binaryView=false,...options}={}) {
  let handle=0,canvasCount=0,queued,window={windowWidth:800,windowHeight:600,pixelRatio:2};
  const events=new Map(),played=[],voices=new Set();
  const gfx=graphics(options);
  const api={
    gpu:gfx.gpu,
    createCanvas(){assert.equal(++canvasCount,1);return gfx.canvas;},
    createImage(){return {
      addEventListener:wx ? undefined : function(type,fn){this['on'+type]=fn;},
      set src(path){
        if(load) {
          const bytes=load(path);
          const size=imageSize(bytes);
          this.width=size.width;this.height=size.height;
        } else this.width=this.height=512;
        queueMicrotask(()=>this.onload());
      }
    };},
    createInnerAudioContext(){
      const v={
        onError(fn){this.error=fn;},
        play(){
          if(load) {
            const wav=load(this.src);
            assert.equal(wav.toString('ascii',0,4),'RIFF');
            assert.equal(wav.toString('ascii',8,12),'WAVE');
          }
          assert(!this.active);played.push(this.src);this.active=true;
        },
        stop(){this.active=false;},
        destroy(){assert(voices.delete(this));}
      };
      voices.add(v);return v;
    }
  };
  if (binary) api.getFileSystemManager=()=>({
    readFile({filePath,success,fail}) {
      queueMicrotask(()=>{
        let data;
        try {data=load(filePath);}
        catch (error) {fail(error);return;}
        const bytes=Uint8Array.from(data);
        success({data:binaryView ? bytes : bytes.buffer});
      });
    }
  });
  api[wx?'getWindowInfo':'getSystemInfoSync']=()=>window;
  for (const event of ['Show','Hide','TouchStart','TouchMove','TouchCancel','TouchEnd','WindowResize']) {
    api['on'+event]=fn=>{assert(!events.has(event));events.set(event,fn);};
    api['off'+event]=fn=>{assert.equal(events.get(event),fn);events.delete(event);};
  }
  const clock={
    requestAnimationFrame(fn){assert.equal(queued,undefined);queued=fn;return handle++;},
    cancelAnimationFrame(id){assert.equal(id,handle-1);queued=undefined;}
  };
  return {...gfx,api,clock,played,voices,
    pump(ms){const fn=queued;queued=undefined;assert(fn,'missing animation request');fn(ms);},
    stopped(){assert.equal(queued,undefined);},
    touch(name,x,y,identifier=1){
      const point=wx ? {identifier,clientX:x,clientY:y} : {identifier,pageX:x,pageY:y};
      events.get('Touch'+name)({changedTouches:[point]});
    },
    emit(name,event){events.get(name)(event);},
    resize(w,h){window={...window,windowWidth:w,windowHeight:h};events.get('WindowResize')();},
    clean(){
      this.stopped();gfx.clean();assert.equal(events.size,0);assert.equal(voices.size,0);
    }
  };
}
