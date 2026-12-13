import {strict as assert} from 'node:assert';
import {readFile,mkdir} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {join} from 'node:path';
const {chromium}=createRequire(import.meta.url)('playwright-core');
const [landscape,portrait,output]=process.argv.slice(2);
await mkdir(output,{recursive:true});
const browser=await chromium.launch({channel:'msedge',headless:true});
try {
  for(const [name,dir,w,h] of [['landscape',landscape,1920,1080],['portrait',portrait,1206,2622]]){
    const page=await browser.newPage({viewport:{width:428,height:926},deviceScaleFactor:2,hasTouch:true});
    const bad=[];
    page.on('pageerror',e=>bad.push(e.message));
    await page.addInitScript(()=>{
      const write=GPUQueue.prototype.writeBuffer;
      GPUQueue.prototype.writeBuffer=function(buffer,offset,data,...rest){
        if(buffer.usage & GPUBufferUsage.UNIFORM) globalThis.fit=data[25];
        return write.call(this,buffer,offset,data,...rest);
      };
    });
    await page.route('**/*',async route=>{
      const url=new URL(route.request().url());
      const file=url.pathname.slice(1)||'index.html';
      if(url.origin!=='https://preview.invalid' || !/^[a-z_-]+\.[a-z]+$/.test(file))return route.abort();
      const type={mjs:'text/javascript',html:'text/html',wasm:'application/wasm',json:'application/json',
        png:'image/png',wgsl:'text/plain'}[file.split('.')[1]]||'application/octet-stream';
      await route.fulfill({body:await readFile(join(dir,file)),contentType:type});
    });
    await page.goto('https://preview.invalid/');
    await page.waitForSelector('canvas[data-triangles]',{timeout:15000});
    const count=Number(await page.locator('canvas').getAttribute('data-triangles'));
    const game=await page.locator('canvas').getAttribute('data-game')!==null;
    assert(count>=1 && count<=65536);
    if(await page.locator('canvas').getAttribute('data-base-scene')===null) assert.equal(count,32);
    assert.equal(await page.evaluate(async()=>{
      const image=new Image();
      image.src=document.querySelector('link[rel=icon]').href;
      await image.decode();
      return image.width;
    }),192);
    for(const viewport of [{width:428,height:926},{width:1280,height:720}]){
      await page.setViewportSize(viewport);
      await page.waitForFunction(([w,h])=>{
        const el=document.querySelector('canvas');
        const scale=Math.min(innerWidth/w,innerHeight/h)*devicePixelRatio;
        return Math.abs(el.width-w*scale)<=1 && Math.abs(el.height-h*scale)<=1;
      },[w,h],{timeout:5000});
      const size=await page.locator('canvas').evaluate(el=>[el.width,el.height]);
      const fit=game ? Math.min(1,size[0]/size[1]) : 1;
      assert(Math.abs((await page.evaluate(()=>globalThis.fit))-fit)<0.00001);
      console.log(name,viewport,'DPR 2 framebuffer',size);
      if(viewport.width===428) await page.screenshot({path:join(output,name+'.png')});
    }
    assert.deepEqual(bad,[]);
    await page.close();
  }
} finally { await browser.close(); }
