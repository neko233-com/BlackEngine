export function createDeliverables(ctx){
  const {heading,field,esc,states,roles,status,download}=ctx
  // Inlined in the PM closure. Both downloads and the live view share column
  // selection so changing a task's role never hides a filled handoff field.
  const deliveryLabels = {
    sketch:'草图',final:'定稿',effect:'效果图',scene:'场景',prefab:'预制体',filename:'文件名',
    module:'模块',doc:'文档',deliverable:'交付物',notes:'备注'
  }
  const deliveryReportLabels={
    ...deliveryLabels,model:'模型 / 版本',progress:'进度',scope:'互斥范围',evidence:'交接证据',
    revisionName:'改版名',decision:'改向依据',disposition:'处理方式'
  }
  const deliveryProfiles = {
    design:     {module:'系统 / 玩法',doc:'策划文档',sketch:'原型草图',effect:'目标效果'},
    code:       {module:'程序模块',filename:'源码文件',doc:'接口文档',scene:'验证场景'},
    frontend:   {module:'界面模块',effect:'界面效果图',scene:'场景',prefab:'预制体',filename:'脚本文件',doc:'交互文档'},
    backend:    {module:'服务模块',doc:'接口文档',filename:'服务文件'},
    art:        {sketch:'草图',final:'定稿',effect:'效果图',scene:'场景',prefab:'预制体',filename:'文件名'},
    animation:  {sketch:'动作草图',final:'动画成片',effect:'动作效果',prefab:'角色预制体',scene:'验证场景',filename:'动画文件'},
    cinematic:  {scene:'镜头场景',sketch:'分镜草图',effect:'镜头效果',final:'成片',filename:'镜头文件',doc:'分镜脚本'},
    audio:      {filename:'音频文件',sketch:'小样',final:'成品音频',effect:'效果描述',scene:'播放场景',prefab:'关联预制体',module:'音轨 / 触发点',doc:'音频清单'},
    pv:         {doc:'宣传脚本',sketch:'分镜',effect:'封面效果',final:'宣传片',filename:'成片文件'},
    qa:         {module:'测试模块',scene:'复现场景',doc:'测试用例',effect:'问题截图',filename:'测试报告'},
    release:    {module:'平台 / 版本',filename:'构建文件',doc:'发布清单'},
    publishing: {module:'渠道 / 地区',doc:'上架文档',effect:'宣传图',final:'最终素材',filename:'提交文件'}
  }
  function deliveryProfile(role) {
    return {...(Object.hasOwn(deliveryProfiles,role)?deliveryProfiles[role]:{}),deliverable:'交付物',notes:'备注'}
  }
  function deliveryFields(t) {
    const profile=deliveryProfile(t.role)
    const primary=[],other=[]
    for(const key of new Set([...Object.keys(profile),...Object.keys(deliveryLabels)])){
      const value=t.details?.[key]||''
      const content=field('d_'+key,profile[key]||deliveryLabels[key],value,'text',key==='notes'||key==='deliverable')
      const group=profile[key]||value?primary:other
      group.push(content)
    }
    return '<strong class="full">交付信息</strong><small class="full small">文件请填写项目相对路径，如 assets/ui/home.png</small>'+
      primary.join('')+(other.length?'<details class="full"><summary>其他交付字段</summary><div style="display:grid;gap:12px;margin-top:12px">'+other.join('')+'</div></details>':'')
  }
  function deliveryGroups(rows,role) {
    const tags=new Map((ctx.data.assets||[]).map(a=>[a.path.toLowerCase(),a.tags]))
    const all=Object.hasOwn(roles,role)?[role]:Object.keys(roles)
    return all.map(key=>{
      const tasks=rows.filter(t=>t.role===key), disabled=key==='backend'&&ctx.data.backend===false
      const profile=deliveryProfile(key)
      const extra=Object.keys(deliveryReportLabels).filter(k=>!profile[k]&&tasks.some(t=>t.details?.[k]))
      const cols={id:'任务 ID',title:'任务名称',owner:'负责人',status:'状态',start:'开始',end:'结束',
        ...profile,...Object.fromEntries(extra.map(k=>[k,deliveryReportLabels[k]])),asset:'关联文件',tags:'资源标签',depends:'前置任务'}
      const values=t=>Object.keys(cols).map(k=>{
        if(k==='status')return [states[t.status],t.blocked?'前置阻塞':'',t.conflict?'排期重叠':''].filter(Boolean).join(' · ')
        if(k==='tags')return tags.get((t.asset||'').toLowerCase())||''
        if(k==='progress'&&t.details?.progress)return t.details.progress+'%'
        if(k==='disposition'&&t.details?.disposition)return ({keep:'保留',cut:'取消',rework:'返工',review:'待评估'})[t.details.disposition]||''
        return String((Object.hasOwn(deliveryReportLabels,k)?t.details?.[k]:t[k])||'')
      })
      return {key,disabled,tasks,cols,values,title:roles[key]+'管理表'+(disabled?' · 已停用':'')}
    }).filter(g=>g.tasks.length||all.length===1)
  }
  const deliveryTypes={
    png:'image/png',jpg:'image/jpeg',jpeg:'image/jpeg',webp:'image/webp',
    wav:'audio/wav',mp3:'audio/mpeg',ogg:'audio/ogg',opus:'audio/ogg',flac:'audio/flac',m4a:'audio/mp4',aac:'audio/aac'
  }
  function deliveryType(path) {
    if(typeof path!=='string'||!path||path.length>240||path.includes('..'))return ''
    const parts=path.split('/')
    if(parts.length>16||parts.some(p=>!p||p!==p.trim()||p.startsWith('.')||p.endsWith('.')||
      /[\\%:#?*<>"|\u0000-\u001f\u007f-\u009f\u061c\u200b-\u200f\u2028-\u202e\u2066-\u2069\ufeff]/u.test(p)||
      /^(?:con|conin\$|conout\$|prn|aux|nul|(?:com|lpt)[1-9¹²³])$/i.test(p.split('.')[0].trim())))return ''
    const ext=/\.([a-z0-9]+)$/i.exec(parts.at(-1))?.[1].toLowerCase()
    return Object.hasOwn(deliveryTypes,ext)?deliveryTypes[ext]:''
  }
  function deliveryCell(t,key,value) {
    if(key==='status')return status(t)+(t.conflict?' <span class="flag">排期重叠</span>':'')
    if(!value)return '<span class="small">—</span>'
    if(t.role==='audio'&&key==='effect')return esc(value)
    const type=['sketch','final','effect','filename','asset','deliverable'].includes(key)?deliveryType(value):''
    if(!type)return esc(value)
    const name=esc(value.split('/').at(-1)),attr=' hidden data-delivery-media="'+esc(value)+'"'
    const box=type.startsWith('image/')?'<img'+attr+' width="128" height="84" alt="'+name+'" style="object-fit:contain;background:#101217;border-radius:10px">':
      '<audio'+attr+' preload="none" controls aria-label="'+name+'" style="width:240px;height:36px"></audio>'
    return '<div title="'+esc(value)+'" style="display:grid;gap:5px">'+box+'<span>'+name+'</span></div>'
  }
  function deliveryMarkup(groups,live) {
    return groups.map(g=>{
      const keys=Object.keys(g.cols)
      const title='<h2 style="margin:18px 15px;font-size:18px">'+(g.disabled?'<s>'+esc(g.title)+'</s>':esc(g.title))+' · '+g.tasks.length+'</h2>'
      const rows=g.tasks.map(t=>{
        const disabled=g.disabled||t.details?.disposition==='cut'
        const attr=live?' data-id="'+esc(t.id)+'" tabindex="0"'+(disabled?' class="inactive"':''):''
        const cells=g.values(t).map((v,i)=>{
          const k=keys[i]
          const value=live&&!disabled?deliveryCell(t,k,v):esc(v||'—')
          const width=['start','end'].includes(k)?116:['title','notes','asset','deliverable'].includes(k)?176:106
          return '<td style="min-width:'+width+'px">'+(disabled?'<s>'+value+'</s>':value)+'</td>'
        })
        return '<tr'+attr+'>'+cells.join('')+'</tr>'
      })
      return '<section>'+title+heading(Object.values(g.cols))+rows.join('')+'</tbody></table></section>'
    }).join('')
  }
  function deliveryTable(rows,role) {
    return deliveryMarkup(deliveryGroups(rows,role),true)
  }
  function deliveryMarkdown(value) {
    // Do not turn imported titles, filenames or notes into links, HTML or cells.
    return String(value).replace(/[\r\n]+/g,' ').replace(/[&<>|\\*_\x60~[\]()!:#@]/g,c=>'&#'+c.charCodeAt(0)+';')
  }
  function deliveryExport(format,rows,role) {
    const groups=deliveryGroups(rows,role)
    const title=(ctx.data.project||'项目')+' · 岗位管理表'
    const base='blackengine-PM-'+(Object.hasOwn(roles,role)?role:'all')
    if(format==='md'||format==='markdown'){
      const lines=['# '+deliveryMarkdown(title),'']
      for(const g of groups){
        const heads=Object.values(g.cols)
        lines.push('## '+deliveryMarkdown(g.title),'','| '+heads.join(' | ')+' |','| '+heads.map(()=>'---').join(' | ')+' |')
        for(const t of g.tasks){
          const cells=g.values(t).map(v=>deliveryMarkdown(v||'—'))
          const disabled=g.disabled||t.details?.disposition==='cut'
          lines.push('| '+cells.map(c=>disabled?'~~'+c+'~~':c).join(' | ')+' |')
        }
        lines.push('')
      }
      return download(base+'.md',lines.join('\n'),'text/markdown')
    }
    if(format!=='html'&&format!=='static')throw Error('仅支持 Markdown 或 HTML 管理表')
    const page='<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">'+
      '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; style-src \'unsafe-inline\'; base-uri \'none\'; form-action \'none\'">'+
      '<meta name="viewport" content="width=device-width,initial-scale=1"><title>'+esc(title)+'</title>'+
      '<style>body{font:15px/1.5 system-ui;margin:24px;background:#f6f7fc;color:#202332}section{margin:20px 0;background:white;border:1px solid #d9dce9;border-radius:14px;overflow:auto}table{border-collapse:collapse;width:100%}th,td{text-align:left;padding:12px;border-top:1px solid #d9dce9;overflow-wrap:anywhere}th{background:#eeeafc;white-space:nowrap}s{color:#66697a}@media print{@page{size:A3 landscape;margin:10mm}body{margin:0;font-size:9pt}section{overflow:visible}table{table-layout:fixed}td,th{min-width:0!important;white-space:normal;padding:4px}tr{break-inside:avoid}}</style></head>'+
      '<body><h1>'+esc(title)+'</h1>'+deliveryMarkup(groups,false)+'</body></html>'
    return download(base+'.html',page,'text/html')
  }

  // Sniff a bounded prefix before handing a typed local Blob to the browser.
  // A positive result is the image's pixel count, or 0 for recognized audio.
  function deliveryInspect(type,head) {
    const bytes=new Uint8Array(head),view=new DataView(head)
    const is=(at,s)=>[...s].every((ch,i)=>bytes[at+i]===ch.charCodeAt(0))
    const pixels=(w,h)=>w>0&&h>0&&w<=8192&&h<=8192&&w*h<=16777216?w*h:-1
    if(bytes.length<12)return -1
    if(type==='image/png'&&is(0,'\x89PNG\r\n\x1a\n')&&bytes.length>=33&&is(12,'IHDR')){
      for(let i=8;i+8<=bytes.length;i+=12+view.getUint32(i)){
        if(is(i+4,'acTL'))return -1
        if(is(i+4,'IDAT'))return pixels(view.getUint32(16),view.getUint32(20))
      }
    }
    if(type==='image/jpeg'&&is(0,'\xff\xd8')){
      let i=2
      while(i+8<bytes.length&&bytes[i++]===255){
        while(bytes[i]===255)i++
        const marker=bytes[i++]
        if(i+7>bytes.length||marker===0xda||marker===0xd9)break
        const size=view.getUint16(i)
        if(size<2)break
        if([0xc0,0xc1,0xc2].includes(marker))return pixels(view.getUint16(i+5),view.getUint16(i+3))
        i+=size
      }
    }
    if(type==='image/webp'&&bytes.length>=30&&is(0,'RIFF')&&is(8,'WEBP')){
      if(is(12,'VP8 ')&&is(23,'\x9d\x01\x2a'))return pixels(view.getUint16(26,true)&16383,view.getUint16(28,true)&16383)
      if(is(12,'VP8L')&&bytes[20]===47){
        const n=view.getUint32(21,true)
        return pixels(1+(n&16383),1+((n>>>14)&16383))
      }
      if(is(12,'VP8X')&&!(bytes[20]&2)){
        const dim=i=>1+bytes[i]+256*bytes[i+1]+65536*bytes[i+2]
        return pixels(dim(24),dim(27))
      }
    }
    if(type==='audio/wav'&&is(0,'RIFF')&&is(8,'WAVE'))return 0
    if(type==='audio/flac'&&is(0,'fLaC'))return 0
    if(type==='audio/mpeg'&&(is(0,'ID3')||(bytes[0]===255&&(bytes[1]&0xe6)===0xe2)))return 0
    if(type==='audio/aac'&&bytes[0]===255&&(bytes[1]&0xf6)===0xf0)return 0
    if(type==='audio/mp4'&&is(4,'ftyp')&&['M4A ','isom','mp42'].some(brand=>is(8,brand)))return 0
    if(type==='audio/ogg'&&is(0,'OggS')&&bytes.length>27){
      const packet=27+bytes[26]
      if(is(packet,'OpusHead')||is(packet,'\x01vorbis'))return 0
    }
    return -1
  }

  let deliverySession=null,deliveryBusy=0
  const deliveryQueue=[]
  function deliveryNoEdit(event){event.stopPropagation()}
  function deliveryUnload(s,job) {
    if(!job.url)return
    for(const node of job.nodes){
      if(node.tagName==='AUDIO')node.pause()
      node.hidden=true
      node.removeAttribute('src')
      if(node.tagName==='AUDIO')node.load()
    }
    URL.revokeObjectURL(job.url)
    s.bytes-=job.size;s.pixels-=job.pixels;s.count--
    job.url=''
  }
  function deliveryClear() {
    const s=deliverySession
    deliverySession=null
    if(!s)return
    s.observer?.disconnect()
    for(const job of s.jobs.values())deliveryUnload(s,job)
    for(const item of deliveryQueue.splice(0))item.finish()
  }
  globalThis.addEventListener?.('pagehide',deliveryClear)
  async function deliveryLoad(s,job) {
    const current=()=>deliverySession===s&&ctx.directory===s.dir&&job.seen.size>0
    if(!current()||job.url||s.count>=48)return
    const parts=job.path.split('/'),name=parts.pop()
    let dir=s.dir
    for(const part of parts){
      dir=await dir.getDirectoryHandle(part,{create:false})
      if(!current())return
    }
    const handle=await dir.getFileHandle(name,{create:false})
    if(!current())return
    if(s.dir.resolve){
      const path=await s.dir.resolve(handle)
      if(!path||path.join('/')!==job.path||!current())return
    }
    const file=await handle.getFile()
    if(!current()||!file.size||file.size>(job.type.startsWith('audio/')?16:8)*1048576)return
    const pixels=deliveryInspect(job.type,await file.slice(0,262144).arrayBuffer())
    if(!current()||pixels<0||s.count>=48||s.bytes+file.size>50331648||s.pixels+pixels>33554432)return
    job.url=URL.createObjectURL(file.slice(0,file.size,job.type))
    job.size=file.size;job.pixels=pixels
    s.bytes+=file.size;s.pixels+=pixels;s.count++
    for(const node of job.nodes){
      node.onerror=()=>{node.hidden=true}
      node.src=job.url
      node.hidden=false
    }
  }
  function deliveryPump() {
    while(deliveryBusy<3&&deliveryQueue.length){
      const {s,job,finish}=deliveryQueue.shift()
      deliveryBusy++
      deliveryLoad(s,job).catch(()=>{}).finally(()=>{
        deliveryBusy--;job.queued=false;finish();deliveryPump()
      })
    }
  }
  function deliveryEnqueue(s,job) {
    if(job.queued||job.url||deliverySession!==s)return
    job.queued=true
    return new Promise(finish=>{deliveryQueue.push({s,job,finish});deliveryPump()})
  }
  async function deliveryMedia(root=document) {
    deliveryClear()
    if(!ctx.directory)return
    const s={dir:ctx.directory,jobs:new Map(),count:0,bytes:0,pixels:0}
    deliverySession=s
    const elements=new Map()
    for(const node of root.querySelectorAll('img[data-delivery-media],audio[data-delivery-media]')){
      const path=node.dataset.deliveryMedia,type=deliveryType(path)
      if(!type||node.tagName!==(type.startsWith('image/')?'IMG':'AUDIO'))continue
      if(node.tagName==='AUDIO'){
        node.addEventListener('click',deliveryNoEdit)
        node.addEventListener('keydown',deliveryNoEdit)
      }
      if(!s.jobs.has(path))s.jobs.set(path,{path,type,nodes:[],seen:new Set()})
      const job=s.jobs.get(path)
      job.nodes.push(node)
      elements.set(node.parentElement,job)
    }
    if(!s.jobs.size)return
    try{
      if(s.dir.queryPermission&&await s.dir.queryPermission({mode:'read'})!=='granted')return
    }catch{return}
    if(deliverySession!==s||ctx.directory!==s.dir)return
    // Observe the filename wrapper, which is visible even before a preview exists.
    if(typeof IntersectionObserver==='function'){
      s.observer=new IntersectionObserver(entries=>{
        if(deliverySession!==s)return
        for(const entry of entries){
          const job=elements.get(entry.target)
          if(entry.isIntersecting){
            job.seen.add(entry.target)
            deliveryEnqueue(s,job)
          }else{
            job.seen.delete(entry.target)
            if(!job.seen.size)deliveryUnload(s,job)
          }
        }
      },{rootMargin:'160px'})
      for(const el of elements.keys())s.observer.observe(el)
    }else{
      const ready=[]
      for(const job of s.jobs.values()){
        job.seen.add(job.nodes[0])
        ready.push(deliveryEnqueue(s,job))
      }
      await Promise.all(ready)
    }
  }
  return {deliveryTable,deliveryFields,deliveryExport,deliveryMedia,deliveryType}
}
