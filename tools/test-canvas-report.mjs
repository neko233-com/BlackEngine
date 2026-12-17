import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { Script } from 'node:vm'

// Run the actual inline report against a small in-memory playback surface.
// No browser, DOM package, clipboard, network or generated PNGs are needed.
const template = readFileSync(new URL('./preview-report.html', import.meta.url), 'utf8')
const script = new Script(template.match(/<script>([\s\S]*?)<\/script>/)[1], {filename:'preview-report.html'})
const frame = {
  file:'frame-000.png',hash:'-9123456789012345678',command:'canvas probe=0,0',time_ms:0,
  width:8,height:4,pixels:30,triangles:2,projection:'ortho',depth:1250,yaw:179,opacity:255,
  probeX:0,probeY:0,surface:0,target:0,localX:0,localY:0
}
const miss = {...frame,file:'frame-001.png',time_ms:100,projection:'perspective',depth:3000,
  yaw:-179,opacity:0,probeX:7,probeY:3,surface:-1,target:-1,localX:-1,localY:-1}
function v2(sample,tick,particles,targetUid) {
  const command="pwsh -NoProfile -File ./tools/be.ps1 preview canvas 'D:/UI/Relay station.canvas' "+
    `tick=${tick} ${sample.projection} probe=${sample.probeX},${sample.probeY} capture`
  return {...sample,tick,particles,targetUid,command}
}

function report(frames, mode='canvas', png={width:8,height:4}) {
  const noop=()=>{}
  const pen={beginPath:noop,stroke:noop,clearRect:noop,drawImage:noop,fill:noop,
    lineTo:(x,y)=>assert.ok(Number.isFinite(x+y)),arc:(x,y)=>assert.ok(Number.isFinite(x+y))}
  const rect={left:10,top:20,width:160,height:100}
  function element() {
    const classes=new Set()
    return {
      style:{},attrs:{},children:[],textContent:'',clientWidth:160,clientHeight:100,rect,
      classList:{add:k=>classes.add(k),toggle:k=>classes.has(k) ? !classes.delete(k) : !!classes.add(k)},
      setAttribute(k,v){this.attrs[k]=v},getAttribute(k){return this[k]??this.attrs[k]},
      getBoundingClientRect(){return this.rect},getContext:()=>pen,
      append(...nodes){this.children.push(...nodes);for(const n of nodes)n.isConnected=true},
      replaceChildren(...nodes){for(const n of this.children)n.isConnected=false;this.children=[];this.append(...nodes)}
    }
  }
  const nodes = new Map()
  for (const [,tag,id] of template.matchAll(/(<[^>]*\bid="([^"]+)"[^>]*>)/g)) {
    nodes.set(id,{...element(),hidden:/\bhidden\b/.test(tag),disabled:/\bdisabled\b/.test(tag)})
  }
  const $=id=>{assert.ok(nodes.has(id),id);return nodes.get(id)}
  $('report').textContent=JSON.stringify({mode,frames})
  $('rate').value='1'
  let tick, copied
  const env={
    document:{getElementById:$,createElement:element,addEventListener:noop},
    window:{addEventListener:noop},performance:{now:()=>0},
    navigator:{clipboard:{writeText:async value=>{copied=value}}},
    setTimeout:noop,clearTimeout:noop,requestAnimationFrame:fn=>{tick=fn;return 1},cancelAnimationFrame:()=>{tick=null},
    Image:class {
      constructor(){Object.assign(this,element(),{complete:true,naturalWidth:png.width,naturalHeight:png.height})}
      cloneNode(){return Object.assign(element(),{src:this.src})}
    },
    ResizeObserver:class {constructor(fn){this.fn=fn}observe(){this.fn()}}
  }
  script.runInNewContext(env,{timeout:1000})
  return {$,advance:t=>tick(t),copied:()=>copied,chart:i=>$('parameters').children[i].children}
}

test('canvas opens with no material or FOV data and retains zero IDs and raw opacity',()=>{
  const {$,chart}=report([frame])
  assert.equal($('error').textContent,'')
  assert.equal($('app').hidden,false)
  assert.equal($('heading').textContent,'空间 UI 序列')
  assert.equal($('colorRow').hidden,true)
  assert.equal($('probeInfo').hidden,false)
  assert.equal($('targetUidLabel').hidden,true)
  assert.equal($('targetUid').hidden,true)
  assert.equal($('parameters').children.length,3)
  assert.equal($('surfaceId').textContent,'0')
  assert.equal($('targetId').textContent,'0')
  assert.equal($('localPixel').textContent,'(0, 0)')
  assert.equal($('probeVerdict').textContent,'命中控件')
  assert.equal($('projection').textContent,'正交')
  assert.equal($('play').disabled,true)
  assert.equal($('hash').textContent,frame.hash)
  assert.equal(chart(0)[2].textContent,'1,250 mm')
  assert.equal(chart(1)[2].textContent,'179°')
  assert.equal(chart(2)[2].textContent,'255/255')
})

test('V2 displays a stable UID separately from row zero and preserves tick commands during reverse sampling',()=>{
  const first=v2(frame,2147483647,1024,2147483646)
  const last=v2(miss,0,0,0)
  const {$,advance,chart,copied}=report([first,last])
  assert.equal($('error').textContent,'')
  assert.equal($('targetUidLabel').hidden,false)
  assert.equal($('targetUid').hidden,false)
  assert.equal($('targetLabel').textContent,'控件行号')
  assert.equal($('targetId').textContent,'0')
  assert.equal($('targetUid').textContent,'2147483646')
  assert.equal(chart(3)[0].textContent,'粒子帧')
  assert.equal(chart(3)[2].textContent,'2,147,483,647')
  assert.equal(chart(4)[0].textContent,'粒子数')
  assert.equal(chart(4)[2].textContent,'1,024')
  assert.equal($('command').textContent,first.command)
  $('copyCommand').onclick()
  assert.equal(copied(),first.command)
  $('pin').onclick()
  $('play').onclick()
  advance(110)
  assert.match($('reference').textContent,/粒子帧 2147483647/)
  assert.match($('frame').textContent,/粒子帧 0/)
  assert.equal($('targetUid').textContent,'—')
  assert.equal($('targetId').textContent,'—')
  assert.equal(chart(3)[2].textContent,'0')
  assert.equal(chart(3)[3].textContent,'-2,147,483,647')
  assert.equal(chart(4)[2].textContent,'0')
  assert.equal($('command').textContent,last.command)
  $('copyCommand').onclick()
  assert.equal(copied(),last.command)
  $('prev').onclick()
  assert.equal($('targetUid').textContent,'2147483646')
  $('json').onclick()
  assert.deepEqual(JSON.parse(copied()).frames,[first,last])
})

test('V2 keeps local surface coordinates without a control and permits repeated particle ticks',()=>{
  const {$,chart}=report([v2(frame,42,24,1),v2({...frame,target:-1,time_ms:100},42,24,0)])
  assert.equal($('error').textContent,'')
  $('next').onclick()
  assert.equal($('probeVerdict').textContent,'命中表面，未命中控件')
  assert.equal($('localPixel').textContent,'(0, 0)')
  assert.equal($('targetUid').textContent,'—')
  assert.equal(chart(3)[3].textContent,'0')
  assert.equal(chart(4)[2].textContent,'24')
})

test('all V2 fields are required together, with no version changes within the sequence',()=>{
  const complete=v2(frame,0,0,1)
  for(const frames of [[frame,complete],[complete,miss]]) {
    const {$}=report(frames)
    assert.match($('error').textContent,/第 2 帧.*V1.*V2/)
    assert.equal($('picture').children.length,0)
  }
  const keys=['targetUid','tick','particles']
  for(let mask=1;mask<7;mask++){
    const partial={...frame}
    keys.forEach((key,i)=>{if(mask & (1<<i))partial[key]=complete[key]})
    const {$}=report([partial])
    assert.match($('error').textContent,/第 1 帧.*V2/)
    assert.equal($('picture').children.length,0)
  }
})

test('V2 rejects inconsistent target UIDs, non-integer values and out-of-range particle counters',()=>{
  const complete=v2(frame,0,24,1)
  const bad=[{targetUid:0},{targetUid:2147483647},{target:256},{target:-1},v2(miss,0,24,1),
    {tick:2147483648},{particles:1025}]
  for(const key of ['targetUid','particles','tick']){
    for(const value of [-1,1.25,'1',null,true])bad.push({[key]:value})
  }
  for(const patch of bad){
    const {$}=report([complete,{...complete,...patch}])
    assert.match($('error').textContent,/第 2 帧.*V2/,JSON.stringify(patch))
    assert.equal($('app').hidden,true)
    assert.equal($('picture').children.length,0)
  }
})

test('playback advances curves, wraps yaw delta and clears stale hits on a miss',()=>{
  const {$,advance,chart}=report([frame,miss])
  $('play').onclick()
  advance(110)
  assert.equal($('projection').textContent,'透视')
  assert.equal($('probeVerdict').textContent,'未命中表面')
  assert.match($('probeReason').textContent,/遮挡/)
  for(const id of ['surfaceId','targetId','localPixel'])assert.equal($(id).textContent,'—')
  assert.equal(chart(1)[3].textContent,'+2')
  assert.equal(chart(2)[2].textContent,'0/255')
  assert.equal($('probeCommand').textContent,'probe=7,3')
  $('prev').onclick()
  assert.equal($('file').textContent,frame.file)
  assert.equal($('play').attrs['aria-label'],'播放')
})

test('a visible surface without a control still has local coordinates',()=>{
  const {$}=report([{...frame,surface:15,target:-1,localX:231,localY:12}])
  assert.equal($('surfaceId').textContent,'15')
  assert.equal($('targetId').textContent,'—')
  assert.equal($('localPixel').textContent,'(231, 12)')
  assert.equal($('probeVerdict').textContent,'命中表面，未命中控件')
})

test('letterboxing, pixel centers, selection and copy do not mutate recorded hits',()=>{
  const {$,copied}=report([frame,miss])
  const holder=$('picture'), target=holder.children[0]
  const point=(clientX,clientY)=>({target,clientX,clientY})
  assert.equal($('recordedMark').style.left,'10px')
  assert.equal($('recordedMark').style.top,'20px')
  for(const p of [point(60,29),point(60,110),point(170,40)]) {
    holder.onpointermove(p)
    assert.equal($('cursorPixel').textContent,'—')
    holder.onclick(p)
    assert.equal($('probeCommand').textContent,'probe=0,0')
  }
  const corner=point(169.9,109.9)
  holder.onpointermove(corner)
  assert.equal($('cursorPixel').textContent,'(7, 3)')
  assert.equal($('probeCommand').textContent,'probe=0,0')
  holder.onclick(corner)
  holder.onpointerleave()
  $('copyProbe').onclick()
  assert.equal(copied(),'probe=7,3')
  assert.equal($('probePixel').textContent,'(0, 0)')
  assert.equal($('command').textContent,frame.command)
  assert.equal($('pickedMark').hidden,false)
  $('next').onclick()
  assert.equal($('pickedMark').hidden,true)
  assert.equal($('probeSource').textContent,'记录点')
})

test('1:1 scrolling uses the image rectangle, hiding offscreen marks',()=>{
  const {$}=report([frame])
  const holder=$('picture'), target=holder.children[0]
  target.rect={left:8,top:19,width:8,height:4}
  holder.clientWidth=4;holder.clientHeight=3
  $('zoom').onclick()
  holder.onscroll()
  assert.equal($('recordedMark').hidden,true)
  holder.onclick({target,clientX:11.3,clientY:21.7})
  assert.equal($('probeCommand').textContent,'probe=3,2')
  assert.equal($('pickedMark').style.left,'1.5px')
  assert.equal($('pickedMark').style.top,'1.5px')
})

test('invalid coordinates, inconsistent IDs, unsafe paths and invalid ranges are rejected before playback',()=>{
  for(const patch of [{projection:'other'},{depth:1.2},{yaw:null},{opacity:256},{opacity:-1},
    {probeX:-1},{probeY:4},{width:0},{height:1.5},{surface:-1},{target:-2},{localX:-1},
    {file:'../frame-1.png'},{pixels:-1},{triangles:0.25},{hash:123}]) {
    const {$}=report([frame,{...frame,...patch}])
    assert.match($('error').textContent,/第 2 帧/,JSON.stringify(patch))
    assert.equal($('picture').children.length,0)
  }
})

test('dimension mismatches never show a misleading probe overlay',()=>{
  const {$}=report([frame],'canvas',{width:16,height:8})
  assert.match($('loading').textContent,/尺寸与记录不符/)
  assert.equal($('picture').children.length,0)
  assert.equal($('recordedMark').hidden,true)
})

test('model, material, animation and audio reports keep their own charts and controls',()=>{
  const render={file:frame.file,command:'render',time_ms:0,width:8,height:4,hash:'0',pixels:32,
    triangles:2,color:'eecc99',fov:60,bloom:1,saturation:1,roughness:0.2,metallic:0.3}
  for(const [mode,n] of [['model',3],['material',5],['animation',5],['audio',1]]) {
    const sample=mode==='animation' ? {...render,x:0,y:0,z:0,yaw:12500} : mode==='audio' ?
      {...render,channels:1,rate:48000,frames:480,first:0,end:480,span_ms:10,peakLeft:200,pcmOffset:44} : render
    const {$,chart}=report([sample],mode)
    assert.equal($('error').textContent,'',mode)
    assert.equal($('probeTools').hidden,true)
    assert.equal($('probeInfo').hidden,true)
    assert.equal($('parameters').children.length,n)
    if(mode==='audio')assert.equal($('audition').hidden,false)
    else assert.equal($('color').textContent,'#eecc99')
    if(mode==='animation')assert.equal(chart(3)[2].textContent,'12.5°')
  }
})
