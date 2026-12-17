import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {Script} from 'node:vm'

const html=readFileSync(new URL('./input-report.html',import.meta.url),'utf8')
const code=new Script(html.match(/<script>([\s\S]*?)<\/script>/)[1],{filename:'input-report.html'})
const digest='4c'.repeat(32)
const hits=[
  {action:'search',id:0,x:100,y:80,w:300,h:40},
  {action:'clear',id:0,x:360,y:80,w:40,h:40}
]
function sample(){
  const plan=['preedit\t地图','capture','commit\t中国','expect\tquery\tCafé中国','capture']
  const trace=plan.map((line,i)=>{
    const row={op:line.split('\t')[0],step:i+1,events:1,messages:0,preset:'studio',focus:'search',
      query:'Café🌍',preedit:'地图',caret:4,anchor:5,caretX:158,scroll:2}
    if(i>=2)Object.assign(row,{query:'Café中国',preedit:'',caret:6,anchor:6})
    if(row.op==='capture')Object.assign(row,{hits:structuredClone(hits),image:'step-'+(i+1)+'.png',imageSha256:digest})
    return row
  })
  return {schema:'blackengine.studio-input/1',steps:5,checks:1,closed:true,ok:true,failedStep:0,
    reason:'',observed:'',planSha256:digest,trace,plan,frames:['step-2.png','step-5.png']}
}
function failure(){
  const d=sample()
  d.plan=['expect\tquery\t猫','capture']
  d.trace=[{...d.trace[1],step:1,op:'expect',image:'step-1.png'}]
  return {...d,ok:false,steps:1,failedStep:1,frames:['step-1.png'],reason:'expectation_failed',observed:'Café🌍'}
}

// Minimal DOM and manually completable image requests. No browser, disk
// images or host inputs. Unexpected URL use and HTML injection fail here.
function report(data=sample(),deferred=false){
  const nodes=new Map(),requests=[],listeners={}
  function element(name){
    let content=''
    const classes=new Set()
    return {
      tagName:name.toUpperCase(),hidden:false,disabled:false,children:[],attrs:{},style:{},clientWidth:300,clientHeight:160,
      classList:{add:s=>classes.add(s),toggle:(s,on)=>on ? classes.add(s) : classes.delete(s),contains:s=>classes.has(s)},
      get textContent(){return content+this.children.map(child=>child.textContent).join('')},
      set textContent(value){this.children=[];content=String(value)},
      set innerHTML(value){assert.fail('untrusted HTML '+value)},
      append(...children){this.children.push(...children)},
      replaceChildren(...children){content='';this.children=children},
      setAttribute(name,value){this.attrs[name]=value},
      scrollIntoView(){},
      click(){if(!this.disabled)this.onclick?.()},
      getBoundingClientRect(){return this.rect || {left:10,top:20,width:960,height:540}}
    }
  }
  for(const [,tag,name,id] of html.matchAll(/(<(\w+)[^>]*\bid="([^"]+)"[^>]*>)/g)){
    const node=element(name)
    node.hidden=/\bhidden\b/.test(tag)
    nodes.set(id,node)
  }
  const $=id=>{assert.ok(nodes.has(id),'missing element '+id);return nodes.get(id)}
  $('report').textContent=JSON.stringify(data)
  function finish(i,kind='load',width=1920,height=1080){
    const img=requests[i]
    Object.assign(img,{naturalWidth:width,naturalHeight:height})
    img['on'+kind]({type:kind})
  }
  class Image {
    set src(path){
      assert.match(path,/^step-[1-9]\d{0,2}\.png$/)
      this.path=path
      requests.push(this)
      if(!deferred)finish(requests.length-1)
    }
  }
  const document={getElementById:$,createElement:element,addEventListener:(key,fn)=>{listeners[key]=fn}}
  code.runInNewContext({document,Image},{timeout:1000})
  const key=(key,target=$('viewport'))=>listeners.keydown({key,target,preventDefault(){}})
  const choose=(id,n)=>{$(id).value=String(n);$(id).onchange()}
  return {$,key,choose,requests,finish}
}

test('offline template accepts exactly one JSON injection and no external code',()=>{
  assert.equal(html.split('__BE_DATA__').length,2)
  assert.match(html,/img-src file:/)
  assert.match(html,/connect-src 'none'/)
  assert.doesNotMatch(html,/<script[^>]+src=|\.innerHTML|insertAdjacentHTML|fetch\(/i)
})

test('reverse selection is measured in Unicode scalars, preedit only replaces it in the preview',()=>{
  const {$,requests}=report()
  assert.equal($('error').textContent,'')
  assert.equal($('status').textContent,'检查通过')
  assert.deepEqual(requests.map(img=>img.path),['step-2.png','step-5.png'])
  assert.equal($('query').textContent,'Café🌍')
  assert.equal($('query').children.find(c=>c.tagName==='MARK').textContent,'🌍')
  assert.equal($('preview').textContent,'Café地图')
  assert.equal($('preview').children.find(c=>c.tagName==='INS').textContent,'地图')
  assert.equal($('displayCaret').textContent,'6')
  assert.equal($('selection').textContent,'1')
  assert.equal($('caretX').textContent,'158 px')
  assert.equal($('photoHash').textContent,digest)
})

test('keyframes, individual steps, expectation values and unfocused snapshots do not reuse stale pixels',()=>{
  const d=sample()
  Object.assign(d.trace[4],{focus:'none',preset:'admin',query:'',anchor:6,caret:6})
  const {$,key,choose}=report(d)
  key('ArrowRight')
  assert.equal($('photo').children[0].path,'step-5.png')
  assert.equal($('composition').hidden,true)
  assert.equal($('displayCaret').textContent,'—')
  assert.equal($('preset').textContent,'后台管理')
  key('ArrowUp')
  assert.equal($('actual').textContent,'"Café中国"')
  assert.equal($('expected').textContent,'"Café中国"')
  assert.equal($('scene').hidden,true)
  assert.equal($('photo').children.length,0)
  assert.equal($('zoom').disabled,true)
  key('Home')
  assert.equal($('stepList').value,'1')
  key('End',$('stepList'))
  assert.equal($('stepList').value,'1')
  choose('stepList',0)
  key('ArrowRight')
  assert.equal($('stepList').value,'1')
  key('End')
  assert.equal($('stepList').value,'4')
})

test('overlapping hits follow reverse registration order and pixel mapping includes native zoom and scroll',()=>{
  const {$,key,choose}=report()
  key('h')
  assert.equal($('overlay').children.length,3)
  assert.equal($('overlay').children[2].className,'cursor')
  const scene=$('scene')
  scene.onclick({clientX:190,clientY:60})
  assert.equal($('targets').value,'1')
  assert.match($('geometry').textContent,/X 360/)
  scene.onclick({clientX:210,clientY:60})
  assert.equal($('targets').value,'-1')
  key('1')
  assert.equal($('viewport').classList.contains('actual'),true)
  choose('targets',1)
  assert.equal($('viewport').scrollLeft,230)
  scene.rect={left:-220,top:0,width:1920,height:1080}
  scene.onpointermove({clientX:150,clientY:100})
  assert.equal($('position').textContent,'X 370  Y 100')
  scene.onclick({clientX:150,clientY:100})
  assert.equal($('targets').value,'1')
})

test('an assertion can fail before the first planned capture and still supply automatic screenshot evidence',()=>{
  const {$}=report(failure())
  assert.equal($('error').textContent,'')
  assert.equal($('status').textContent,'执行失败')
  assert.equal($('failure').hidden,false)
  assert.match($('reason').textContent,/第 1 步失败.*1 步未执行/)
  assert.equal($('actual').textContent,'"Café🌍"')
  assert.equal($('expected').textContent,'"猫"')
  assert.equal($('photo').children[0].path,'step-1.png')
})

test('failed capture, missing mandatory captures, inconsistent results and incomplete metadata cannot pass',()=>{
  const d=failure()
  d.reason='capture_failed'
  delete d.trace[0].image
  delete d.trace[0].imageSha256
  d.frames=[]
  const failed=report(d)
  assert.equal(failed.$('status').textContent,'执行失败')
  assert.equal(failed.requests.length,0)
  for(const change of [
    d=>delete d.trace[1].image,
    d=>delete d.trace[1].imageSha256,
    d=>d.trace[1].hits=[],
    d=>d.trace[1].hits[0].w=0,
    d=>d.frames.reverse(),
    d=>d.trace[1].anchor=6,
    d=>d.trace[0].step=99,
    d=>d.plan[3]='expect\tquery\twrong',
    d=>d.planSha256='invalid',
    d=>d.checks=0,
    d=>d.trace.pop()
  ]){
    const data=sample()
    change(data)
    const {$,requests}=report(data)
    assert.equal($('app').hidden,true)
    assert.equal($('status').textContent,'记录无效')
    assert.equal(requests.length,0)
  }
  const unclosed=sample();unclosed.closed=false
  assert.equal(report(unclosed).$('status').textContent,'窗口未关闭')
})

test('all frames must decode at the native resolution before showing a pass, including unseen frames',()=>{
  for(const kind of ['error','load']){
    const {$,finish}=report(sample(),true)
    finish(0)
    assert.match($('status').textContent,/读取截图/)
    finish(1,kind,1280,720)
    assert.equal($('status').textContent,'截图异常')
    assert.match($('missingText').textContent,/步骤 5/)
    $('goMissing').click()
    finish(2,kind,1280,720)
    assert.equal($('photo').children.length,0)
    assert.equal($('scene').hidden,true)
    assert.match($('placeholder').textContent,/step-5\.png/)
  }
})

test('a late image never replaces the selected step',()=>{
  const {$,key,finish}=report(sample(),true)
  key('End')
  finish(2)
  finish(0)
  finish(1)
  assert.equal($('photo').children[0].path,'step-5.png')
  assert.equal($('status').textContent,'检查通过')
})

test('file names are bound to the step, and untrusted text never becomes DOM markup',()=>{
  for(const path of ['../step-2.png','https://example.invalid/a.png','file:///c:/secret.png','step-02.png','step-3.png']){
    const d=sample();d.frames[0]=d.trace[1].image=path
    const result=report(d)
    assert.equal(result.$('status').textContent,'记录无效')
    assert.equal(result.requests.length,0)
  }
  const d=sample(),payload='<img src=x onerror=alert(1)>'
  Object.assign(d.trace[1],{query:payload,anchor:0,caret:0})
  d.trace[1].hits[0].action=payload
  const {$}=report(d)
  assert.equal($('query').textContent,payload)
  assert.equal($('targets').children[1].textContent,payload+'  #0')
})
