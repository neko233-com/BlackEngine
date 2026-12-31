'use strict';

// Pure bounded logical-HD → physical texture-array slot lifecycle.
// Integrators must issue only accepted uploads and report terminal completion;
// an in-flight write must never outlive its reservation or be reused early.
function createHdResidency(logicalCount,capacity) {
  if (!Number.isInteger(logicalCount) || logicalCount<1 || logicalCount>64 ||
      !Number.isInteger(capacity) || capacity<1 || capacity>logicalCount)
    throw Error('Invalid HD residency capacity');
  const slots=new Int32Array(capacity);slots.fill(-1);
  let pending=null;
  function collect(required) {
    if (!Array.isArray(required)) return null;
    const count=required.length;
    if (!Number.isInteger(count) || count<0 || count>1024) return null;
    const unique=new Set(),ordered=[];
    for (let i=0;i<count;i++) {
      const id=required[i];
      if (!Number.isInteger(id) || id<0 || id>=logicalCount) return null;
      ordered.push(id);unique.add(id);
      if (unique.size>capacity) return null;
    }
    return {ordered,ids:[...unique].sort((a,b)=>a-b)};
  }
  function find(id) {
    for (let slot=0;slot<capacity;slot++) if (slots[slot]===id) return slot;
    return -1;
  }
  function begin(required) {
    if (pending) return null;
    const demand=collect(required);
    if (demand===null || pending) return null;
    const ids=demand.ids,keep=new Set(ids),free=[],evict=[];
    for (let slot=0;slot<capacity;slot++) {
      if (slots[slot]===-1) free.push(slot);
      else if (!keep.has(slots[slot])) evict.push(slot);
    }
    const available=free.concat(evict);
    const missing=ids.filter(id=>find(id)<0);
    // Already-required resident slices never appear in available.
    if (missing.length>available.length) return null;
    const entries=missing.map((id,i)=>({logical:id,slot:available[i],state:'planned'}));
    // Victims may subsequently be overwritten: invalidate now, not falsely
    // restore their old logical mapping after a failed physical upload.
    for (const e of entries) slots[e.slot]=-1;
    const ticket=Object.freeze({});
    pending={ticket,entries,failed:false};
    return {ticket,uploads:entries.map(e=>({logical:e.logical,slot:e.slot}))};
  }
  function entry(ticket,logical,slot) {
    return pending && pending.ticket===ticket
      ? pending.entries.find(e=>e.logical===logical && e.slot===slot) : undefined;
  }
  function startUpload(ticket,logical,slot) {
    const e=entry(ticket,logical,slot);
    if (!e || e.state!=='planned' || pending.failed) return false;
    e.state='inflight';return true;
  }
  function finishUpload(ticket,logical,slot,ok) {
    const e=entry(ticket,logical,slot);
    if (!e || e.state!=='inflight' || typeof ok!=='boolean') return false;
    e.state=ok?'success':'failed';
    if (!ok) pending.failed=true;
    return true;
  }
  function commit(ticket) {
    if (!pending || pending.ticket!==ticket || pending.failed ||
        pending.entries.some(e=>e.state!=='success')) return false;
    for (const e of pending.entries) slots[e.slot]=e.logical;
    pending=null;return true;
  }
  function abort(ticket) {
    if (!pending || pending.ticket!==ticket ||
        pending.entries.some(e=>e.state==='inflight')) return false;
    // Never publish a partial plan. All reserved slots remain invalid;
    // untouched slots retain their original resident data.
    pending=null;return true;
  }
  function resolve(required) {
    if (pending) return null;
    const demand=collect(required);
    if (demand===null || pending) return null;
    const result=[];
    for (const id of demand.ordered) {
      const slot=find(id);
      if (slot<0) return null;
      result.push(slot);
    }
    return result;
  }
  function snapshot() { return {slots:Array.from(slots),pending:pending!==null}; }
  return Object.freeze({begin,startUpload,finishUpload,commit,abort,resolve,snapshot});
}

module.exports={createHdResidency};
