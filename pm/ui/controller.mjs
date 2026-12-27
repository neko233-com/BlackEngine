export function mountPm({createPatch,createBoardModel,createTimeline,createFlows,createCollaboration,createDeliverables}){
  const model=createBoardModel()
  const {roles,states,list,day,iso,assert,validPath,encode,decode,validate,detailKeys}=model
  const $ = q => document.querySelector(q)
  const template = document.documentElement.outerHTML
  const colors = {todo:'#969ead',doing:'#48c6ff',review:'#ffbe73',done:'#81de77',blocked:'#ff757a'}
  const accents = ['#ba92ff','#68d6c8','#66baff','#ffa64e','#ef8fb8']
  const types = {'2d':'2D 美术','3d':'3D 美术',motion:'动画',audio:'音频',surface:'材质',other:'其他'}
  const today = () => { const d=new Date();return iso(Math.floor((d.getTime()-d.getTimezoneOffset()*60000)/86400000)) }
  const esc = value => String(value).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]))
  const mark = (color,text) => '<i class="dot" style="background:'+color+'"></i>'+esc(text)
  const options = values => Object.entries(values).map(([k,v])=>'<option value="'+k+'">'+esc(v)+'</option>').join('')
  const hue = role => accents[Object.keys(roles).indexOf(role)%accents.length]
  let data=validate(JSON.parse($('#seed').textContent)),base=encode(data),tab='timeline',directory=null,inventory=[]
  let dirty=false,pending=null,revision=data.revision
  async function digest(text){
    if(!globalThis.crypto?.subtle)return ''
    const bytes=new TextEncoder().encode(text??'')
    const hash=new Uint8Array(await crypto.subtle.digest('SHA-256',bytes))
    return Array.from(hash,x=>x.toString(16).padStart(2,'0')).join('')
  }
  document.body.replaceChildren($('#shell').content.cloneNode(true))
  const content=$('#content'),dialog=$('dialog'),form=$('#form')
  function notice(s){$('#notice').textContent=s}
  function change(d){
    const next=validate(d)
    assert(data.history.every((h,i)=>JSON.stringify(h)===JSON.stringify(next.history[i])),'不能覆盖已有改版记录')
    data=next;dirty=base!==encode(data);data.revision=dirty?'':revision
    draw()
  }
  function kind(name){
    const ext=name.split('.').at(-1).toLowerCase()
    for(const [id,s] of Object.entries({audio:'wav mp3 aif aiff flac ogg opus wma aac m4a audio beaudio',motion:'clip anim animation bvh atlas skel spine','3d':'obj glb gltf fbx dae stl blend bemesh mesh ply','2d':'png jpg jpeg tga svg psd psb webp bmp heic sprite betex texture atlas gif',surface:'shader mat material mtl wshader glsl hlsl'})){
      if(s.split(' ').includes(ext))return id
    }
    return 'other'
  }

  function status(t){
    return mark(colors[t.status],states[t.status])+(t.blocked?' <span class="flag" title="前置未完成">◆</span>':'')
  }
  function owner(t){
    return t.owner?'<i style="background:'+accents[t.owner.codePointAt(0)%accents.length]+'">'+esc([...t.owner][0])+'</i>'+esc(t.owner):'—'
  }
  function heading(names){return '<table><thead><tr>'+names.map(n=>'<th>'+n+'</th>').join('')+'</tr></thead><tbody>'}
  const inactive=t=>t.details.disposition==='cut'||(!data.backend&&t.role==='backend')
  const ctx={get data(){return data},get directory(){return directory},...model,heading,field,esc,modal,change,owner,status,inactive,download,content,hue,today}
  const {deliveryTable,deliveryFields,deliveryExport,deliveryMedia}=createDeliverables(ctx)
  const {collaborationTable,collaborationFields}=createCollaboration(ctx)
  const {flowTable,editFlow,historyTable,revision:editRevision}=createFlows(ctx)
  const {timeline}=createTimeline(ctx)
  let visible=[]
  function draw(){
    const q=$('#query').value.toLowerCase().trim(),role=$('#role').value,state=$('#state').value
    const matches=s=>s.toLowerCase().includes(q)
    const files=tab==='files'
    $('#project').textContent='项目 · '+data.project+'  ﹀'
    document.title=(dirty?'* ':'')+data.project+' · blackengine-PM'
    $('#dirty').textContent=dirty?'尚未保存':''
    $('#create').textContent=files?'＋ 添加标签':tab==='flows'?'＋ 新增数据流':tab==='team'?'＋ 记录改版':'＋ 新建任务'
    $('h1').textContent={timeline:'项目排期',tasks:'任务列表',roles:'岗位交付',files:'素材库',flows:'数据循环',team:'协作与改版'}[tab]
    $('#dept').hidden=tab!=='roles'
    $('#backend').textContent=data.backend?'后端 · 已启用':'后端 · 已划掉'
    $('#role').hidden=tab==='flows'
    $('#state').hidden=files||tab==='flows'
    document.querySelectorAll('[data-tab]').forEach(b=>b.classList.toggle('active',b.dataset.tab===tab))
    let html='',n=0
    if(tab==='flows'){
      html=flowTable(q);n=data.flows.length
    }else if(files){
      const all=new Map(inventory.map(path=>[path.toLowerCase(),{path,tags:''}]))
      for(const a of data.assets)all.set(a.path.toLowerCase(),a)
      html=heading(['素材路径','类型','标签','关联任务'])
      for(const {path,tags} of all.values()){
        const type=kind(path)
        if(role&&type!==role||!matches(path+' '+tags))continue
        n++
        html+='<tr tabindex="0" data-asset="'+esc(path)+'"><td>'+esc(path)+'</td><td>'+types[type]+'</td><td>'+esc(tags||'—')+'</td><td>'+esc(data.tasks.filter(t=>t.asset.toLowerCase()===path.toLowerCase()).map(t=>t.title).join(' / '))+'</td></tr>'
      }
      html+='</tbody></table>'
    }else{
      const rows=data.tasks.filter(t=>(!role||role===t.role)&&(!state||(state==='blocked'||state==='conflict'?t[state]:state===t.status))&&matches([t.id,t.title,t.owner,t.asset,...Object.values(t.details)].join(' ')))
      visible=rows;n=rows.length
      if(tab==='roles')html=deliveryTable(rows,role)
      else if(tab==='team')html=historyTable()+collaborationTable(rows)
      else if(n&&tab==='timeline')html=timeline(rows)
      else html=heading(['任务 ID','任务名称','状态','岗位','负责人','开始','结束','前置任务','关联文件'])+rows.map(t=>'<tr class="'+(inactive(t)?'inactive':'')+'" data-id="'+t.id+'" tabindex="0"><td>'+t.id+'</td><td>'+esc(t.title)+'</td><td>'+status(t)+'</td><td>'+roles[t.role]+'</td><td class="'+(t.conflict?'flag':'')+'">'+owner(t)+'</td><td>'+t.start+'</td><td>'+t.end+'</td><td>'+esc(t.depends)+'</td><td>'+esc(t.asset)+'</td></tr>').join('')+'</tbody></table>'
    }
    $('#count').textContent=(files?'素材 ':tab==='flows'?'数据流 ':'任务 ')+n+' 项'
    content.innerHTML=n||['roles','team','flows'].includes(tab)?html:'<div class="empty">'+(q||role||state?'没有匹配项':files?'从项目菜单打开文件夹，或添加素材路径和标签':'点击「新建任务」安排第一项工作')+'</div>'
    deliveryMedia(document).catch(e=>notice(e.message))
    $('#legend').innerHTML=files?esc('已标记 '+data.assetCount+' 个文件'):[...Object.keys(states),'blocked'].map(k=>'<span>'+mark(colors[k],(states[k]||'前置阻塞')+' ('+(k==='blocked'?data.blockedCount:data.tasks.filter(t=>t.status===k).length)+')')+'</span>').join('')+'<span class="flag">排期重叠 '+data.conflictCount+'</span>'
  }
  function switchTab(name){
    tab=name;$('#query').value=''
    $('#role').innerHTML='<option value="">'+(name==='files'?'全部类型':'全部岗位')+'</option>'+options(name==='files'?types:roles)
    $('#state').hidden=name==='files'
    $('#state').innerHTML='<option value="">全部状态</option>'+options({...states,blocked:'前置阻塞',conflict:'排期重叠'})
    content.scrollTop=content.scrollLeft=0;draw()
  }

  function field(name,title,value,kind='text',wide=false,lock=false){
    const control=typeof kind==='string'?'<input type="'+kind+'" name="'+name+'" value="'+esc(value)+'" '+(lock?'readonly':'')+'>':'<select name="'+name+'">'+options(kind)+'</select>'
    return '<label class="'+(wide?'full':'')+'">'+title+control+'</label>'
  }
  function modal(title,inner,action,remove,label='应用'){
    $('#fields').innerHTML='<h2>'+title+'</h2>'+inner
    $('#apply').textContent=label
    $('#remove').hidden=!remove
    $('#issue').textContent=''
    form.onsubmit=async e=>{
      e.preventDefault()
      try{await action(Object.fromEntries(new FormData(form)));dialog.close()}
      catch(err){$('#issue').textContent=err.message}
    }
    $('#remove').onclick=()=>{
      if(confirm('确认删除这条记录？')){
        try{remove();dialog.close()}catch(err){$('#issue').textContent=err.message}
      }
    }
    dialog.showModal()
  }
  function editTask(id){
    let i=1
    while(data.tasks.some(t=>t.id==='t'+i)||data.history.some(h=>list(h.taskIds).includes('t'+i)))i++
    const record=data.tasks.find(t=>t.id===id)
    const t=record||{id:'t'+i,title:'',owner:'',start:today(),end:today(),role:$('#role').value||'design',depends:'',asset:'',status:'todo'}
    const extras=()=>'<div class="extra" id="delivery">'+deliveryFields(t)+'</div>'+collaborationFields(t)
    modal(record?'编辑任务':'新建任务',
      field('title','任务名称',t.title,'text',true)+field('id','任务 ID',t.id,'text',false,!!record)+field('role','岗位',t.role,roles)+
      field('owner','负责人',t.owner)+field('status','状态',t.status,states)+field('start','开始日期',t.start,'date')+field('end','结束日期',t.end,'date')+
      field('depends','前置任务 ID（英文逗号分隔）',t.depends,'text',true)+field('asset','关联素材路径',t.asset,'text',true)+extras(),
      next=>{
        next.details=detailsFrom(next)
        change({...data,tasks:record?data.tasks.map(x=>x===record?next:x):[...data.tasks,next]})
      },
      record?()=>change({...data,tasks:data.tasks.filter(x=>x!==record)}):null)
    function detailsFrom(obj){return Object.fromEntries(detailKeys.filter(k=>obj['d_'+k]).map(k=>[k,obj['d_'+k]]))}
    form.elements.role.onchange=()=>{
      $('#delivery').innerHTML=deliveryFields({...t,role:form.elements.role.value,details:detailsFrom(Object.fromEntries(new FormData(form)))})
    }
    form.elements.role.value=t.role
    form.elements.status.value=t.status
  }
  function editAsset(path=''){
    const record=data.assets.find(a=>a.path===path)
    const rest=data.assets.filter(a=>a!==record)
    modal('编辑素材标签',field('path','项目路径',path,'text',true,!!path)+field('tags','标签（英文逗号分隔）',record?.tags||'','text',true),
      next=>change({...data,assets:[...rest,next]}),record?()=>change({...data,assets:rest}):null)
  }
  function activate(e){
    const flow=e.target.closest('[data-flow]')
    if(flow)return editFlow(flow.dataset.flow)
    const row=e.target.closest('[data-id],[data-asset]')
    if(!row)return
    if(row.dataset.id)editTask(row.dataset.id);else editAsset(row.dataset.asset)
  }
  content.addEventListener('keydown',e=>{if(e.key==='Enter')activate(e)})
  let dragged=false
  content.addEventListener('click',e=>{if(!dragged)activate(e)})
  content.addEventListener('pointerdown',e=>{
    dragged=false
    const bar=e.target.closest('.bar')
    if(!bar||e.button!==0)return
    const id=bar.closest('[data-id]').dataset.id
    pending={id,bar,x:e.clientX,pointer:e.pointerId,resize:e.target.tagName==='EM',width:bar.offsetWidth,delta:0}
    bar.setPointerCapture(e.pointerId)
  })
  content.addEventListener('pointermove',e=>{
    if(!pending||pending.pointer!==e.pointerId)return
    const p=pending, dx=e.clientX-p.x, scale=Number(p.bar.dataset.scale)
    if(Math.abs(dx)>4)dragged=true
    p.delta=Math.round(dx/scale)
    p.bar.classList.add('drag')
    if(p.resize)p.bar.style.width=Math.max(4,p.width+p.delta*scale)+'px'
    else p.bar.style.transform='translateX('+p.delta*scale+'px)'
  })
  function finish(e,commit){
    if(!pending||e?.pointerId!==undefined&&pending.pointer!==e.pointerId)return
    const p=pending;pending=null
    if(p.bar.hasPointerCapture(p.pointer))p.bar.releasePointerCapture(p.pointer)
    if(!dragged){p.bar.classList.remove('drag');return}
    try{
      if(!commit||!p.delta){draw();return}
      change({...data,tasks:data.tasks.map(t=>t.id===p.id?{...t,start:p.resize?t.start:iso(day(t.start)+p.delta),end:iso(day(t.end)+p.delta)}:t)})
    }catch(err){draw();notice(err.message)}
  }
  content.addEventListener('pointerup',e=>finish(e,true))
  content.addEventListener('pointercancel',e=>finish(e,false))
  content.addEventListener('lostpointercapture',e=>finish(e,false))
  window.addEventListener('blur',()=>finish(null,false))
  window.addEventListener('keydown',e=>{
    if(e.key==='Escape')finish(null,false)
    if(e.ctrlKey&&e.key.toLowerCase()==='s'){e.preventDefault();if(!dialog.open)save().catch(err=>notice(err.message))}
  })
  function download(name,text,type){
    const a=document.createElement('a')
    a.href=URL.createObjectURL(new Blob([text],{type:type+';charset=utf-8'}));a.download=name
    a.click();setTimeout(()=>URL.revokeObjectURL(a.href),5000)
  }
  function exportPage(format){
    const rows=data.tasks.map(t=>'<tr><td>'+esc(t.title)+'</td><td>'+roles[t.role]+'</td><td>'+esc(t.owner)+'</td><td>'+states[t.status]+'</td><td>'+t.start+' — '+t.end+'</td><td>'+esc(t.depends)+'</td><td>'+esc(t.asset)+'</td></tr>').join('')
    const tags=data.assets.map(a=>'<tr><td>'+esc(a.path)+'</td><td>'+esc(a.tags)+'</td></tr>').join('')
    const page='<!doctype html><html lang="zh-CN">'+document.head.outerHTML+'<body><header><b>blackengine-PM</b>'+esc(data.project)+'</header><main><h1>项目排期</h1>'+heading(['任务','岗位','负责人','状态','排期','前置','文件'])+rows+'</tbody></table><h2>素材库</h2>'+heading(['文件','标签'])+tags+'</tbody></table></main>'
    if(format==='static')return page+'<main><h2>岗位交付</h2>'+deliveryTable(data.tasks,'')+'<h2>数据循环</h2>'+flowTable()+'<h2>协作与改版</h2>'+historyTable()+collaborationTable(data.tasks)+'</main></body></html>'
    const json=JSON.stringify(data).replaceAll('<','\\u003c').replaceAll('>','\\u003e').replaceAll('&','\\u0026')
    return page+'<script type="application/json" id="seed">'+json+'<\/script>'+template.slice(template.indexOf('<template id="shell">'))
  }
  $('#export').onclick=()=>modal('导出项目',field('format','文件类型','html',{html:'可编辑 HTML',static:'静态 HTML',json:'项目 JSON',tsv:'项目 production.tsv',patch:'Agent 改动清单 · JSONL'},true),
    ({format})=>{
      if(format==='patch'){
        assert(revision,'没有可核对的基线，请打开项目目录或从原生 PM 重新导出 HTML')
        const patch=createPatch(model,decode(base),data,revision)
        download('production.patch.jsonl',JSON.stringify(patch)+'\n','application/x-ndjson')
      }
      else if(format==='tsv')download('production.tsv',encode(data),'text/tab-separated-values')
      else if(format==='json')download('production.json',JSON.stringify(data,null,2),'application/json')
      else download('blackengine-PM.html',exportPage(format),'text/html')
    },null,'导出')

  async function readBoard(root,folder='PM'){
    try{
      const editor=await root.getDirectoryHandle(folder)
      const handle=await editor.getFileHandle('production.tsv'),file=await handle.getFile()
      assert(file.size>0&&file.size<=65536,'项目文件为空或超限')
      return new TextDecoder('utf-8',{fatal:true,ignoreBOM:true}).decode(await file.arrayBuffer())
    }catch(e){if(e.name==='NotFoundError')return null;throw e}
  }
  let original=null,scanId=0
  async function scan(root){
    const token=++scanId, rows=[],queue=[[root,'']]
    let dirs=0,examined=0
    while(queue.length&&dirs<512&&examined<32768&&rows.length<8192){
      const [dir,prefix]=queue.shift();dirs++
      for await(const [name,entry] of dir.entries()){
        if(token!==scanId)return
        const path=prefix+name
        if(++examined>=32768||rows.length>=8192)break
        if(name.startsWith('.')||/^(pm|editor)\/production\.tsv/i.test(path))continue
        if(entry.kind==='directory'){
          if(!prefix&&!['assets','src','Editor','PM'].includes(name))continue
          if(path.split('/').length<=16&&queue.length+dirs<512)queue.push([entry,path+'/'])
        }else if(validPath(path))rows.push(path)
      }
    }
    if(token!==scanId)return
    inventory=rows.sort();notice('已扫描 '+rows.length+' 个文件'+(dirs>=512||examined>=32768||rows.length>=8192?' · 达到扫描上限':''))
    if(tab==='files')draw()
  }
  async function openFolder(){
    assert(window.showDirectoryPicker,'请用支持目录访问的浏览器打开，或导入 TSV / JSON')
    if(dirty&&!confirm('放弃未保存的修改并切换项目？'))return
    const next=await showDirectoryPicker({mode:'read'})
    const raw=await readBoard(next)??await readBoard(next,'Editor')
    const result=raw===null?validate({tasks:[],assets:[]}):decode(raw)
    result.project=next.name
    revision=await digest(raw);result.revision=revision
    data=result;directory=next;original=raw;dirty=false;base=encode(data);inventory=[]
    switchTab(tab);await scan(next)
  }
  async function save(){
    if(!directory){
      download('production.tsv',encode(data),'text/tab-separated-values')
      notice('已导出 TSV。要直接写回，请先从项目菜单打开文件夹。');return
    }
    const next=encode(data),root=directory,baseline=original
    assert(await root.requestPermission({mode:'readwrite'})==='granted','未获得写入权限')
    const conflict='磁盘文件已变化，请先导出当前草稿再重新打开目录'
    const currentBoard=await readBoard(root)
    assert((currentBoard??await readBoard(root,'Editor'))===baseline&&directory===root,conflict)
    const editor=await root.getDirectoryHandle('PM',{create:true})
    const handle=await editor.getFileHandle('production.tsv',{create:true})
    const out=await handle.createWritable({mode:'exclusive'})
    try{
      const current=await handle.getFile()
      assert(current.size<=65536&&await current.text()===(currentBoard??'')&&directory===root,conflict)
      await out.write(next)
      const latest=await handle.getFile()
      assert(directory===root&&latest.size<=65536&&await latest.text()===(currentBoard??''),conflict)
      await out.close()
    }catch(e){await out.abort().catch(()=>{});throw e}
    if(directory!==root)return
    original=base=next;revision=''
    dirty=base!==encode(data);data.revision=''
    const saved=await digest(next)
    if(root!==directory||original!==next)return
    revision=saved;data.revision=dirty?'':revision
    draw();notice('已保存 PM/production.tsv')
  }
  function run(action){return async()=>{try{await action()}catch(e){if(e.name!=='AbortError')notice(e.message)}}}
  $('#project').onclick=run(openFolder)
  $('#save').onclick=run(save)
  $('#load').onclick=()=>$('#upload').click()
  $('#upload').onchange=run(async()=>{
    const file=$('#upload').files[0];$('#upload').value=''
    if(!file||dirty&&!confirm('导入会替换当前未保存的草稿，继续？'))return
    assert(file.size<=4*1024*1024,'文件过大')
    const candidate=decode(new TextDecoder('utf-8',{fatal:true,ignoreBOM:true}).decode(await file.arrayBuffer()))
    candidate.project=data.project;change(candidate);notice('已导入草稿，请检查后保存')
  })
  $('#cancel').onclick=()=>dialog.close()
  $('#create').onclick=()=>tab==='files'?editAsset():tab==='flows'?editFlow():tab==='team'?editRevision():editTask()
  $('#backend').onclick=()=>change({...data,backend:!data.backend})
  $('#md').onclick=()=>deliveryExport('md',visible,$('#role').value)
  $('#deptHtml').onclick=()=>deliveryExport('html',visible,$('#role').value)
  document.querySelectorAll('[data-tab]').forEach(b=>b.onclick=()=>switchTab(b.dataset.tab))
  for(const q of ['#query','#state','#role'])$(q).oninput=draw
  window.addEventListener('resize',()=>{if(!pending)draw()})
  window.addEventListener('beforeunload',e=>{if(dirty){e.preventDefault();e.returnValue=''}})
  switchTab('timeline')
}
