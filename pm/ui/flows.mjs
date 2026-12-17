export function createFlows(ctx){
  const {heading,field,esc,list,assert,modal,change,flowKeys}=ctx
  function flowSummary(flows){
    const resources=new Map()
    for(const f of flows){
      if(!resources.has(f.resource))resources.set(f.resource,{nodes:new Map(),supply:0,cost:0})
      const r=resources.get(f.resource),qty=Number(f.amount)
      for(const key of [f.from,f.to])if(!r.nodes.has(key))r.nodes.set(key,{delta:0,prev:[],next:[]})
      if(f.from==='@source')r.supply+=qty
      if(f.to==='@sink')r.cost+=qty
      const a=r.nodes.get(f.from),b=r.nodes.get(f.to)
      a.next.push(f.to);b.prev.push(f.from);a.delta-=qty;b.delta+=qty
    }
    function reach(nodes,start,key){
      const seen=new Set([start])
      for(const n of seen)for(const adj of nodes.get(n)?.[key]||[])seen.add(adj)
      return seen
    }
    let html=heading(['资源 / 周期','产出','消耗','净变化','环节检查'])
    for(const [name,r] of resources){
      const input=reach(r.nodes,'@source','next'),output=reach(r.nodes,'@sink','prev')
      const issues=[]
      for(const [n,v] of r.nodes){
        if(n==='@source'||n==='@sink')continue
        const flags=[!input.has(n)&&'无来源',!output.has(n)&&'无消耗',v.delta&&'净值 '+v.delta].filter(Boolean)
        if(flags.length)issues.push(n+'（'+flags.join('、')+'）')
      }
      html+='<tr><td>'+esc(name)+'</td><td>'+r.supply+'</td><td>'+r.cost+'</td><td class="'+(r.supply!==r.cost?'flag':'')+'">'+(r.supply-r.cost)+'</td><td class="'+(issues.length?'flag':'')+'">'+esc(issues.join(' · ')||'收支平衡')+'</td></tr>'
    }
    return html+'</tbody></table>'
  }
  function flowTable(q=''){
    const endpoint=s=>s==='@source'?'系统产出':s==='@sink'?'系统消耗':esc(s)
    return '<p class="hint">按同一周期、同一资源核对全表。跨资源转换请分列原料消耗与成品产出，关联同一任务。</p>'+flowSummary(ctx.data.flows)+
      heading(['流 ID','来源','流向','资源','数量','设计任务'])+ctx.data.flows.filter(f=>Object.values(f).join(' ').toLowerCase().includes(q)).map(f=>
        '<tr tabindex="0" data-flow="'+f.id+'"><td>'+f.id+'</td><td>'+endpoint(f.from)+'</td><td>→ '+endpoint(f.to)+'</td><td>'+esc(f.resource)+'</td><td>'+f.amount+'</td><td>'+esc(f.task||'—')+'</td></tr>').join('')+'</tbody></table>'
  }
  function editFlow(id){
    const found=ctx.data.flows.find(f=>f.id===id)
    let i=1;while(ctx.data.flows.some(f=>f.id==='f'+i))i++
    const f=found||{id:'f'+i,from:'@source',to:'',resource:'',amount:'1',task:''}
    const titles=['流 ID','来源（产出填 @source）','流向（消耗填 @sink）','资源','每周期数量','设计任务 ID（可空）']
    modal(found?'调整数据流':'新增数据流',flowKeys.map((k,i)=>field(k,titles[i],f[k],'text',false,!!found&&!i)).join(''),
      next=>change({...ctx.data,flows:found?ctx.data.flows.map(x=>x===found?next:x):[...ctx.data.flows,next]}),
      found?()=>change({...ctx.data,flows:ctx.data.flows.filter(x=>x!==found)}):null)
  }
  function historyTable(){
    return heading(['改版记录','决策依据','受影响任务 ID'])+ctx.data.history.slice().reverse().map(h=>'<tr><td>'+esc(h.revisionName)+'</td><td>'+esc(h.decision)+'</td><td>'+esc(h.taskIds)+'</td></tr>').join('')+'</tbody></table>'
  }
  function revision(){
    modal('记录改版并标记受影响任务',field('revisionName','版本名','')+field('disposition','处置','review',{review:'复核',rework:'返工',cut:'砍掉',keep:'保留'})+
      field('decision','变更内容与原因','','text',true)+field('taskIds','任务 ID（英文逗号分隔）','','text',true),
      ({revisionName,decision,taskIds,disposition})=>{
        const ids=list(taskIds)
        assert(ids.every(id=>ctx.data.tasks.some(t=>t.id===id)),'请填写现有任务 ID')
        const tasks=ctx.data.tasks.map(t=>ids.includes(t.id)?{...t,details:{...t.details,revisionName,decision,disposition}}:t)
        change({...ctx.data,tasks,history:[...ctx.data.history,{revisionName,decision,taskIds}]})
      },null,'记录改版')
  }
  return {flowTable,editFlow,historyTable,revision}
}
