export function createCollaboration(ctx){
  const {heading,field,esc,list,roles,status,owner,inactive}=ctx
  // Inlined into pm.js. Keep derived diagnostics out of the stored task records.
  function collaborationChoices(){
    return {'':'未指定',keep:'保留',rework:'返工',cut:'取消',review:'待评估'}
  }

  function collaborationFields(t){
    const d=t.details||{}
    const choices=Object.entries(collaborationChoices()).map(([code,label])=>
      '<option value="'+code+'"'+((d.disposition||'')===code?' selected':'')+'>'+label+'</option>').join('')
    return '<strong class="full">Agent 协作</strong>'+
      '<small class="full small">负责人填写 Agent 名称。一个任务只指定一名写入者，分工时拆分任务并关联前置 ID。</small>'+
      field('d_model','模型 / 版本',d.model||'')+
      '<label>进度（0 – 100%）<input name="d_progress" type="text" inputmode="numeric" pattern="100|[1-9]?[0-9]" maxlength="3" placeholder="未报告" value="'+esc(d.progress??'')+'"></label>'+
      field('d_scope','互斥范围（项目路径或模块名，英文逗号分隔）',d.scope||'','text',true)+
      field('d_evidence','交接证据（测试结果、提交或产物位置）',d.evidence||'','text',true)+
      '<strong class="full">改版影响</strong>'+
      field('d_revisionName','改版名',d.revisionName||'')+
      '<label>处理方式<select name="d_disposition">'+choices+'</select></label>'+
      field('d_decision','改向依据与验收变化',d.decision||'','text',true)+
      '<small class="full small">改名、改向或换人前先记录历史，保留原决定与验证结果。取消任务后检查下游依赖。</small>'
  }

  // Exact path components avoid treating src/ui and src/ui2 as overlapping.
  // Invalid entries remain visible so an incomplete declaration cannot look safe.
  function collaborationScope(value){
    const paths=new Set()
    let invalid=false
    if(value)for(const token of value.split(',')){
      const path=token.trim().replaceAll('\\','/').replace(/^(?:\.\/)+/,'').replace(/\/+$/,'').toLowerCase()
      if(!path||/[:?*，]/.test(path)||path.split('/').some(p=>!p||p==='.'||p==='..'||p.trim()!==p)){
        invalid=true
      }else paths.add(path)
    }
    return {paths,invalid}
  }

  function collaborationTable(rows){
    const choices=collaborationChoices()
    const key=s=>(s||'').trim().toLowerCase()
    const records=new Map(ctx.data.tasks.map(t=>{
      const d=t.details||{}
      const change=!!(d.revisionName||d.disposition||d.decision)
      const live=t.status!=='done'&&!inactive(t)
      return [t.id,{t,d,live,change,agent:key(t.owner),scope:collaborationScope(d.scope),
        conflicts:new Set(),overbooked:new Set(),children:[],upstream:new Set(),affected:new Set()}]
    }))
    const scopes=new Map(),agents=new Map()
    function register(index,name,record){
      if(!index.has(name))index.set(name,[])
      index.get(name).push(record)
    }
    for(const r of records.values()){
      for(const id of list(r.t.depends))records.get(id)?.children.push(r)
      if(!r.live)continue
      if(r.agent)register(agents,r.agent,r)
      for(const path of r.scope.paths)register(scopes,path,r)
    }
    function overlap(a,b,kind){
      if(kind==='conflicts'&&(!a.agent||!b.agent||a.agent===b.agent))return
      if(a===b||a.t.start>b.t.end||b.t.start>a.t.end)return
      a[kind].add(b.t.id)
      b[kind].add(a.t.id)
    }
    for(const group of agents.values()){
      for(let i=0;i<group.length;i++)for(let j=0;j<i;j++)overlap(group[i],group[j],'overbooked')
    }
    // Match exact owners of each ancestor, even when that task is filtered out.
    for(const [path,group] of scopes){
      for(let i=0;i<group.length;i++)for(let j=0;j<i;j++)overlap(group[i],group[j],'conflicts')
      for(let at=path.indexOf('/');at!==-1;at=path.indexOf('/',at+1)){
        const parent=scopes.get(path.slice(0,at))
        if(parent)for(const a of group)for(const b of parent)overlap(a,b,'conflicts')
      }
    }
    // Walk only changed roots. Deduplicate diamond dependencies and guard cycles.
    for(const r of records.values()){
      if(!['cut','review','rework'].includes(r.d.disposition))continue
      const pending=r.children.slice()
      while(pending.length){
        const next=pending.pop()
        if(next===r||r.affected.has(next.t.id))continue
        r.affected.add(next.t.id)
        if(r.d.disposition!=='keep'&&!(r.d.disposition==='rework'&&r.t.status==='done'&&r.d.progress==='100'&&r.d.evidence)){
          next.upstream.add(r.t.id)
        }
        pending.push(...next.children)
      }
    }

    const muted=s=>'<div class="small" style="font-size:13px;margin-top:4px">'+esc(s)+'</div>'
    const flag=s=>'<div class="flag" style="font-size:13px;margin-top:4px">'+esc(s)+'</div>'
    function ids(set){
      const few=[...set].slice(0,3)
      return few.join('、')+(set.size>3?' 等 '+set.size+' 项':'')
    }
    function check(r){
      const {t,d}=r,issues=[]
      if(!ctx.data.backend&&t.role==='backend')return issues
      if(r.change){
        if(!d.revisionName)issues.push('缺改版名')
        if(!d.disposition)issues.push('待定处理方式')
        if(!d.decision)issues.push('缺改向依据')
      }
      if(d.disposition==='cut'){
        if(r.children.some(x=>x.d.disposition!=='cut'))issues.push('需调整下游依赖')
        return issues
      }
        if(!r.agent)issues.push('未分配负责人')
      if(!d.model)issues.push('未填模型')
      if(r.scope.invalid)issues.push('检查范围格式')
      else if(!r.scope.paths.size)issues.push('未声明范围')
      if(r.conflicts.size)issues.push('需划分范围')
      if(r.overbooked.size)issues.push('需错开排期')
      if(t.blocked)issues.push('前置未完成')
      if(r.upstream.size)issues.push('复核上游改版')
      if(d.disposition==='review')issues.push('待确认改向')
      if(d.progress!=='100')issues.push(t.status==='done'?'完成进度待核':'进度未满')
      if(!d.evidence)issues.push('缺交接证据')
      if(t.status!=='done'&&t.status!=='review')issues.push('待提交审核')
      return issues
    }
    const visible=rows.map(t=>records.get(t.id))
    const distinct=prop=>new Set(visible.map(prop).filter(Boolean)).size
    const stats=[
      ['Agent',distinct(r=>r.agent),'#68d6c8'],
      ['模型',distinct(r=>key(r.d.model)),'#ba92ff'],
      ['范围冲突',visible.filter(r=>r.conflicts.size).length,'#ff9f94'],
      ['排期重叠',visible.filter(r=>r.overbooked.size).length,'#ffbe73'],
      ['受上游改版影响',visible.filter(r=>r.upstream.size).length,'#66baff']
    ]
    const summary='<div style="display:flex;flex-wrap:wrap;gap:10px;padding:14px">'+stats.map(([label,n,color])=>
      '<div style="flex:1 1 126px;border:1px solid var(--line);border-radius:14px;background:var(--surface);padding:12px 15px">'+
      '<span class="small">'+label+'</span><strong style="display:block;font-size:24px;color:'+color+'">'+n+'</strong></div>').join('')+'</div>'+
      '<p class="small" style="padding:0 15px 14px;font-size:13px">统计当前筛选结果，冲突与依赖按全项目检查。改版或换人前先记录历史，交接时核对证据与下游任务。</p>'
    return summary+heading(['任务 / 排期','Agent / 模型','状态 / 进度','互斥范围','改版影响','交接检查','交接证据'])+visible.map(r=>{
      const {t,d}=r
      const progress=/^(?:100|[1-9]?[0-9])$/.test(d.progress??'')?Number(d.progress):null
      const meter=progress===null?muted('未报告'):
        '<div style="display:flex;align-items:center;gap:8px;margin-top:6px;font-size:13px"><progress aria-label="任务进度" max="100" value="'+progress+
        '" style="accent-color:var(--brand);width:76px;height:10px"></progress>'+progress+'%</div>'
      const issues=check(r)
      const ready=d.disposition==='cut'?'已取消':t.status==='review'?'可交接审核':'记录齐全'
      const agentHtml=t.owner?owner(t):'<span class="flag">待分配</span>'
      const change=Object.hasOwn(choices,d.disposition)?choices[d.disposition]:choices['']
      return '<tr data-id="'+esc(t.id)+'" tabindex="0">'+
        '<td style="min-width:194px"><strong>'+esc(t.title)+'</strong>'+muted(t.id+' · '+roles[t.role])+muted(t.start+' 至 '+t.end)+'</td>'+
        '<td style="min-width:136px"><div class="dept">'+agentHtml+'</div>'+muted(d.model||'未填模型')+(r.overbooked.size?flag('排期重叠 · '+ids(r.overbooked)):'')+'</td>'+
        '<td style="min-width:151px">'+status(t)+meter+'</td>'+
        '<td style="min-width:162px">'+esc(d.scope||'—')+(r.conflicts.size?flag('范围冲突 · '+ids(r.conflicts)):'')+'</td>'+
        '<td style="min-width:186px">'+(r.change?'<strong>'+esc(d.revisionName||'未命名改版')+'</strong> · '+change+muted(d.decision||'待补依据'):'—')+
        (r.affected.size?muted('下游 · '+ids(r.affected)):'')+(r.upstream.size?flag('上游变更 · '+ids(r.upstream)):'')+'</td>'+
        '<td style="min-width:175px">'+(issues.length?flag(issues.join(' · ')):'<span style="color:#81de77">'+ready+'</span>')+'</td>'+
        '<td style="min-width:150px">'+esc(d.evidence||'—')+'</td></tr>'
    }).join('')+'</tbody></table>'
  }
  return {collaborationFields,collaborationTable,collaborationScope}
}
