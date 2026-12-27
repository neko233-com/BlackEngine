export function createBoardModel(){
  const roles = {design:'策划',code:'程序',frontend:'前端',backend:'后端',art:'美术',animation:'动画',cinematic:'电影镜头',audio:'音频',pv:'PV 宣发',qa:'测试',release:'版本发布',publishing:'上架发行'}
  const states = {todo:'待办',doing:'进行中',review:'待审核',done:'已完成'}
  const fields = ['id','role','owner','title','start','end','status','depends','asset']
  const forbidden = /[\u0000-\u001f\u007f-\u009f\u061c\u200b-\u200f\u2028-\u202e\u2066-\u2069\ufeff]/u
  const day = s => Date.parse(s+'T00:00:00Z')/86400000
  const iso = n => new Date(n*86400000).toISOString().slice(0,10)
  const list = id => id ? id.split(',') : []
  const assert = (ok,msg) => {if(!ok)throw Error(msg)}
  function validPath(path){
    if(typeof path!=='string'||forbidden.test(path))return false
    if(['blackengine.project.json','game.settings.json','gamepad.settings.json','keyboard.settings.json','player.settings.json','wang.toml'].includes(path))return true
    if(!/^(assets|Editor|PM|src)\//.test(path)||path.includes('..')||/[\\:*?"|<>]/.test(path)||[...path].length>240)return false
    return path.split('/').slice(1).every(p=>p&&p===p.trim()&&!p.startsWith('.')&&!p.endsWith('.')&&!/^(aux|prn|con|nul|conin\$|conout\$|(?:com|lpt)[1-9¹²³])$/i.test(p.split('.')[0].trim()))
  }
  // All quantities refer to a single design cycle. No currency conversion is implicit.
  const flowKeys=['id','from','to','resource','amount','task']
  const historyKeys=['revisionName','decision','taskIds']
  const detailKeys='sketch final effect scene prefab filename module doc notes deliverable model progress evidence scope revisionName decision disposition'.split(' ')
  const validId=s=>typeof s==='string'&&/^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/.test(s)
  function validatePlan(input,output,tasks,label){
    const valid=s=>label(s,65536)
    assert(input.backend===undefined||typeof input.backend==='boolean','后端开关无效')
    output.backend=input.backend!==false
    for(const key of ['flows','history']){
      assert(input[key]===undefined||Array.isArray(input[key]),'项目结构无效')
      output[key]=[]
    }
    const ids=new Set(),names=new Set()
    for(const f of input.flows||[]){
      assert(validId(f.id)&&!ids.has(f.id)&&(f.from==='@source'||valid(f.from))&&(f.to==='@sink'||valid(f.to))&&valid(f.resource),'数据流 ID 重复或资源、环节无效')
      assert(typeof f.amount==='string'&&/^[1-9]\d{0,9}$/.test(f.amount)&&Number(f.amount)<=1e9,'每周期数量需为 1 到 10 亿的整数')
      assert(f.task===''||tasks.has(f.task),'数据循环仍引用任务 '+f.task)
      ids.add(f.id);output.flows.push(Object.fromEntries(flowKeys.map(k=>[k,f[k]])))
    }
    for(const h of input.history||[]){
      const refs=list(h.taskIds)
      assert(valid(h.revisionName)&&valid(h.decision)&&!names.has(h.revisionName)&&refs.length&&refs.every(validId)&&new Set(refs).size===refs.length,'版本名重复，或缺少决策与任务 ID')
      names.add(h.revisionName);output.history.push(Object.fromEntries(historyKeys.map(k=>[k,h[k]])))
    }
  }
  function encode(d){
    return ['BEPROD1',...d.tasks.map(t=>['task',...fields.map(k=>t[k])].join('\t')),...d.tasks.flatMap(t=>Object.entries(t.details).map(([k,v])=>['detail',t.id,k,v].join('\t'))),
      ...(d.backend?[]:['setting\tbackend\toff']),
      ...d.history.map(h=>['history',...historyKeys.map(k=>h[k])].join('\t')),
      ...d.flows.map(f=>['flow',...flowKeys.map(k=>f[k])].join('\t')),
      ...d.assets.map(a=>['asset',a.path,a.tags].join('\t'))].join('\n')
  }
  function validate(input){
    assert(Array.isArray(input.tasks)&&Array.isArray(input.assets)&&input.tasks.length<=512,'项目格式无效或任务超过 512 个')
    const data = {schema:'blackengine.production/1',project:String(input.project||'项目'),revision:String(input.revision||''),tasks:[],assets:[],roles:{}}
    const tasks = new Map(), paths = new Set()
    const safe = s => typeof s==='string'&&!forbidden.test(s)
    const label = (s,max)=>safe(s)&&s.trim()===s&&s.length>0&&[...s].length<=max&&!/^[=+@-]/.test(s)
    const date = s=>/^\d{4}-\d\d-\d\d$/.test(s)&&!s.startsWith('0000')&&Number.isFinite(day(s))&&iso(day(s))===s
    for(const raw of input.tasks){
      const t=Object.fromEntries(fields.map(k=>[k,raw[k]??'']))
      assert(fields.every(k=>safe(t[k]))&&/^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/.test(t.id)&&!tasks.has(t.id),'任务 ID 重复或字段无效')
      assert(label(t.title,256)&&(!t.owner||label(t.owner,64)),'检查标题、负责人及首尾空格')
      assert(Object.hasOwn(roles,t.role)&&Object.hasOwn(states,t.status),'未知岗位或状态')
      assert(date(t.start)&&date(t.end)&&t.start<=t.end,'日期范围无效')
      assert(!t.asset||validPath(t.asset),'关联文件路径无效')
      t.details={}
      for(const [k,v] of Object.entries(raw.details??{})){
        assert(detailKeys.includes(k)&&label(v,65536),'交付字段无效 '+k)
        if(k==='progress')assert(/^(0|[1-9]\d?|100)$/.test(v),'进度需为 0 到 100 的整数')
        if(k==='disposition')assert(['cut','rework','keep','review'].includes(v),'处置状态无效')
        t.details[k]=v
      }
      tasks.set(t.id,t);data.tasks.push(t)
    }
    for(const {path,tags} of input.assets){
      assert(safe(path)&&validPath(path)&&!paths.has(path.toLowerCase()),'素材路径无效或重复')
      const names=list(tags)
      assert(names.length&&names.every(w=>label(w,64))&&new Set(names.map(n=>n.toLowerCase())).size===names.length,'标签需用英文逗号分隔，不可重复或留空')
      paths.add(path.toLowerCase());data.assets.push({path,tags})
    }
    validatePlan(input,data,tasks,label)
    assert(new TextEncoder().encode(encode(data)).length<=65536,'项目元数据超过 64 KiB')
    const visiting=new Set(), visited=new Set()
    function visit(t){
      if(visited.has(t.id))return
      assert(!visiting.has(t.id),'任务依赖形成环路')
      visiting.add(t.id)
      const parents=list(t.depends)
      assert(new Set(parents).size===parents.length,'重复的前置任务')
      for(const p of parents){assert(tasks.has(p),'前置任务不存在 '+p);visit(tasks.get(p))}
      t.blocked=parents.some(p=>tasks.get(p).status!=='done')
      t.conflict=!!t.owner&&data.tasks.some(o=>o!==t&&t.owner.toLowerCase()===o.owner.toLowerCase()&&t.start<=o.end&&o.start<=t.end)
      visiting.delete(t.id);visited.add(t.id)
    }
    data.tasks.forEach(visit)
    for(const k of Object.keys(roles))data.roles[k]=data.tasks.filter(t=>t.role===k).length
    return Object.assign(data,{taskCount:tasks.size,assetCount:paths.size,blockedCount:data.tasks.filter(t=>t.blocked).length,conflictCount:data.tasks.filter(t=>t.conflict).length,ok:true,error:''})
  }
  function decode(text){
    if(text.trimStart().startsWith('{'))return validate(JSON.parse(text))
    const lines=text.replace(/\r\n/g,'\n').replace(/\n$/,'').split('\n')
    assert(lines.shift()==='BEPROD1','需要 production.tsv 或项目 JSON')
    const obj={tasks:[],assets:[],flows:[],history:[]},details=[]
    for(const line of lines){
      const [type,...cols]=line.split('\t')
      if(type==='task'&&cols.length===9)obj.tasks.push(Object.fromEntries(fields.map((k,i)=>[k,cols[i]])))
      else if(type==='asset'&&cols.length===2)obj.assets.push({path:cols[0],tags:cols[1]})
      else if(type==='detail'&&cols.length===3)details.push(cols)
      else if(type==='setting'&&cols.length===2&&cols[0]==='backend'&&['on','off'].includes(cols[1])&&obj.backend===undefined)obj.backend=cols[1]==='on'
      else if(type==='flow'&&cols.length===6)obj.flows.push(Object.fromEntries(flowKeys.map((k,i)=>[k,cols[i]])))
      else if(type==='history'&&cols.length===3)obj.history.push(Object.fromEntries(historyKeys.map((k,i)=>[k,cols[i]])))
      else throw Error('无法解析项目行')
    }
    for(const [id,k,v] of details){
      const t=obj.tasks.find(x=>x.id===id)
      assert(t&&detailKeys.includes(k)&&!Object.hasOwn(t.details||{},k),'交付任务不存在或字段重复')
      t.details={...t.details,[k]:v}
    }
    return validate(obj)
  }
  return {roles,states,list,day,iso,assert,validPath,encode,decode,validate,detailKeys,flowKeys}
}
