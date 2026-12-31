import test from 'node:test';
import assert from 'node:assert/strict';
import residency from '../runtime/hd-residency.js';

const {createHdResidency}=residency;
const upload=(r,t,logical,slot)=>{
  assert(r.startUpload(t,logical,slot));
  assert(r.finishUpload(t,logical,slot,true));
};

test('HD residency deterministic sorted allocation, stable draw ordering and detached plans',()=>{
  const r=createHdResidency(5,2),other=createHdResidency(5,2);
  const demand=[3,1,3];const plan=r.begin(demand);
  assert.deepEqual(plan.uploads,[{logical:1,slot:0},{logical:3,slot:1}]);
  const alternate=other.begin([1,3,1]);
  assert.deepEqual(alternate.uploads,plan.uploads);
  demand[0]=4;plan.uploads[0].logical=0;plan.uploads.push({logical:4,slot:1});
  assert.deepEqual(r.snapshot(),{slots:[-1,-1],pending:true});
  assert.equal(r.resolve([1]),null);assert.equal(r.begin([1]),null);
  assert.equal(r.startUpload(alternate.ticket,1,0),false);
  assert.equal(r.startUpload(plan.ticket,1,1),false);
  assert.equal(r.finishUpload(plan.ticket,1,0,true),false);
  assert.equal(r.commit(plan.ticket),false);
  upload(r,plan.ticket,3,1);
  assert.equal(r.commit(plan.ticket),false);
  assert.equal(r.startUpload(plan.ticket,3,1),false);
  assert(r.startUpload(plan.ticket,1,0));
  assert.equal(r.finishUpload(plan.ticket,1,0,1),false);
  assert(r.finishUpload(plan.ticket,1,0,true));
  assert.equal(r.finishUpload(plan.ticket,1,0,true),false);
  assert(r.commit(plan.ticket));
  const mapped=r.resolve([3,1,3]);assert.deepEqual(mapped,[1,0,1]);
  mapped[0]=9;const copied=r.snapshot();copied.slots[0]=9;
  assert.deepEqual(r.resolve([3,1,3]),[1,0,1]);
  assert.deepEqual(r.snapshot(),{slots:[1,3],pending:false});
  const same=r.begin([3,1,3]);assert.deepEqual(same.uploads,[]);
  assert(r.commit(same.ticket));assert.equal(r.commit(plan.ticket),false);
  assert.equal(r.resolve([0]),null);
});

test('HD residency over-cap and invalid preflight leave previous mappings untouched',()=>{
  const r=createHdResidency(6,2);const plan=r.begin([0,1]);
  upload(r,plan.ticket,0,0);upload(r,plan.ticket,1,1);assert(r.commit(plan.ticket));
  const before=r.snapshot();
  for(const invalid of [[0,1,2],[0,6],[-1],[1.5],[NaN],[true],new Array(1),Array(1025).fill(0),null,{}]){
    assert.equal(r.begin(invalid),null);assert.deepEqual(r.snapshot(),before);
  }
  assert.deepEqual(r.resolve([1,0,1]),[1,0,1]);
  assert.equal(r.resolve([0,1,2]),null);
  const next=r.begin([1,5,1]);
  assert.deepEqual(next.uploads,[{logical:5,slot:0}]); // required 1 stays pinned
  assert.deepEqual(r.snapshot(),{slots:[-1,1],pending:true});
  assert(r.abort(next.ticket));assert.deepEqual(r.resolve([1]),[1]);
  assert.equal(r.resolve([0]),null); // invalidated reservation is not restored
  const empty=r.begin([]);assert.deepEqual(empty.uploads,[]);assert(r.commit(empty.ticket));
  assert.deepEqual(r.resolve([]),[]);
  for(const args of [[0,1],[65,1],[4,0],[4,5],[4,1.25],[4,true]]) assert.throws(()=>createHdResidency(...args),/Invalid HD residency capacity/);
  const max=createHdResidency(64,64);
  const bounded=max.begin(Array(1024).fill(63));assert.equal(bounded.uploads.length,1);assert(max.abort(bounded.ticket));
});

test('HD residency failed or partly uploaded transaction drains before physical reuse',()=>{
  const r=createHdResidency(8,3);const seed=r.begin([0,1,2]);
  for(const e of seed.uploads) upload(r,seed.ticket,e.logical,e.slot);
  assert(r.commit(seed.ticket));
  const p=r.begin([2,4,5]);assert.deepEqual(p.uploads,[{logical:4,slot:0},{logical:5,slot:1}]);
  assert.deepEqual(r.snapshot(),{slots:[-1,-1,2],pending:true});
  assert(r.startUpload(p.ticket,4,0));assert(r.startUpload(p.ticket,5,1));
  assert(r.finishUpload(p.ticket,4,0,false));assert.equal(r.commit(p.ticket),false);
  assert.equal(r.abort(p.ticket),false);assert.equal(r.begin([2,6]),null);assert.equal(r.resolve([2]),null);
  assert(r.finishUpload(p.ticket,5,1,true));assert.equal(r.commit(p.ticket),false);
  assert(r.abort(p.ticket));assert.deepEqual(r.snapshot(),{slots:[-1,-1,2],pending:false});
  assert.deepEqual(r.resolve([2]),[2]);assert.equal(r.resolve([4]),null);assert.equal(r.resolve([5]),null);
  const n=r.begin([2,6]);assert.deepEqual(n.uploads,[{logical:6,slot:0}]);
  assert.equal(r.finishUpload(p.ticket,5,1,true),false);assert.equal(r.startUpload(p.ticket,4,0),false);
  assert.equal(r.abort(p.ticket),false);assert.equal(r.commit(p.ticket),false);
  upload(r,n.ticket,6,0);assert(r.commit(n.ticket));
  assert.deepEqual(r.resolve([6,2]),[0,2]);assert.equal(r.resolve([5]),null);
  const d=r.begin([3,7,2]);assert.deepEqual(d.uploads,[{logical:3,slot:1},{logical:7,slot:0}]);
  assert(r.startUpload(d.ticket,3,1));assert(r.finishUpload(d.ticket,3,1,false));
  assert.equal(r.startUpload(d.ticket,7,0),false);assert(r.abort(d.ticket));
  assert.deepEqual(r.snapshot(),{slots:[-1,-1,2],pending:false});
});
