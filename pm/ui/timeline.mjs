export function createTimeline({day,iso,today,content,esc,hue,owner,status,inactive,roles,list}){
  function timeline(rows){
    const lo=Math.min(...rows.map(t=>day(t.start)))
    const count=Math.max(...rows.map(t=>day(t.end)))-lo+1
    const step=Math.max(1,Math.ceil(count/120))
    const n=Math.max(18,Math.ceil(count/step)),days=n*step
    const fixed=parseInt(getComputedStyle(content).getPropertyValue('--cols'))
    const w=Math.max(50*n,content.clientWidth-fixed-1)
    const col=w/days,now=day(today())-lo
    let head='',shade='',svg='',bars=''
    const rowH=parseInt(getComputedStyle(content).getPropertyValue('--row'))
    for(let i=0;i<n;i++){
      const date=iso(lo+i*step), dow=new Date((lo+i*step)*86400000).getUTCDay()
      const cls=step===1&&[0,6].includes(dow)?'weekend':''
      head+='<span class="'+(now>=i*step&&now<(i+1)*step?'today':cls)+'">'+date.slice(5).replace('-','/')+'<small>'+(step===1?'（'+'日一二三四五六'[dow]+'）':step+' 天')+'</small></span>'
      shade+='<i class="'+cls+'"></i>'
    }
    const positions=new Map(rows.map((t,i)=>[t.id,{x:(day(t.start)-lo)*col,r:(day(t.end)-lo+1)*col,y:i*rowH+29}]))
    for(const t of rows){
      const {x,r,y}=positions.get(t.id),width=r-x
      const dates=t.start.slice(5).replace('-','/')+' – '+t.end.slice(5).replace('-','/')
      bars+='<div class="g-row'+(inactive(t)?' inactive':'')+'" tabindex="0" data-id="'+t.id+'"><div class="labels"><span class="name" title="'+esc(t.title)+'">'+esc(t.title)+'</span><span class="badge">'+status(t)+'</span><span class="who'+(t.conflict?' flag':'')+'" title="'+(t.conflict?'排期重叠 · ':'')+esc(t.owner)+'">'+owner(t)+'</span><span class="dept"><i style="background:'+hue(t.role)+'">'+roles[t.role][0]+'</i>'+roles[t.role]+'</span></div>'
      bars+='<div class="track"><div class="bar" data-scale="'+col+'" title="'+dates+' · 拖动调整日期" style="left:'+(x+1)+'px;width:'+Math.max(4,width-3)+'px;background:'+hue(t.role)+'">'+(width>110?dates:'')+'<em title="调整结束日期"></em></div></div></div>'
      for(const id of list(t.depends)){
        const prev=positions.get(id)
        if(!prev)continue
        const sign=prev.y<y?1:-1,tx=x+Math.min(16,width/2),ty=y-sign*17,mid=y-sign*29
        const d='M'+(prev.r-2)+' '+prev.y+' h8 V'+mid+' H'+tx+' V'+ty
        svg+='<path d="'+d+'" fill="none" stroke="#b2b9cc" stroke-width="1.3" marker-end="url(#tip)"/>'
      }
    }
    const first=iso(lo),last=iso(lo+days-1)
    const month=s=>s.slice(0,4)+' 年 '+Number(s.slice(5,7))+' 月'
    return '<div class="gantt" style="width:'+(fixed+w)+'px"><div class="g-head"><div class="labels"><span>任务名称</span><span>状态</span><span>负责人</span><span>所属岗位</span></div><div class="calendar"><strong>'+month(first)+(month(first)===month(last)?'':' 至 '+month(last))+'</strong><div class="days">'+head+'</div></div></div><div class="shade">'+shade+'</div>'+bars+
      '<svg aria-hidden="true" width="'+w+'" height="'+rows.length*rowH+'"><defs><marker id="tip" markerWidth="6" markerHeight="6" refX="5" refY="3" orient="auto"><path d="M0,0 L6,3 L0,6Z" fill="#b2b9cc"/></marker></defs>'+svg+'</svg>'+
      (now>=0&&now<days?'<div class="today-line" style="left:'+(fixed+(now+.5)*col)+'px"></div>':'')+'</div>'
  }
  return {timeline}
}
