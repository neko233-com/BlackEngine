import test from 'node:test'
import assert from 'node:assert/strict'
import {createBoardModel} from '../ui/model.mjs'
import {createPatch} from '../ui/patch.mjs'

const model = createBoardModel()
const sha = '0123456789abcdef'.repeat(4)
const board = (tasks = [], extra = {}) => ({tasks, assets:[], ...extra})
const task = (id, depends = '', extra = {}) => ({
  id, role:'code', owner:'Ada', title:id, start:'2026-06-01', end:'2026-06-02',
  status:'todo', depends, asset:'', ...extra
})
const flow = (id, owner) => ({id, from:'@source', to:'背包', resource:'金币', amount:'23', task:owner})
const history = (revisionName, taskIds) => ({revisionName, decision:'切换交付范围', taskIds})
const patch = (a, b, revision = sha) => createPatch(model, a, b, revision)

// Replay each operation through model.validate to expose temporary cycles,
// dangling references or excess metadata, even if both endpoints are valid.
function replay(input, ops) {
  let d = model.validate(input)
  for (const op of ops) {
    const {op:kind, ...fields} = op
    assert.ok(Object.keys(op).length <= 10)
    for (const v of Object.values(op)) assert.equal(typeof v, 'string')
    const t = d.tasks.find(t => t.id === op.id)
    if (kind === 'put') {
      if (t) Object.assign(t, fields)
      else d.tasks.push(fields)
    } else if (kind === 'remove') {
      assert.ok(t)
      d.tasks.splice(d.tasks.indexOf(t), 1)
    } else if (kind === 'detail') {
      assert.ok(t)
      if (op.value) t.details[op.key] = op.value
      else delete t.details[op.key]
    } else if (kind === 'tag') {
      const i = d.assets.findIndex(a => a.path.toLowerCase() === op.path.toLowerCase())
      if (i < 0) d.assets.push(fields)
      else if (!op.tags) d.assets.splice(i, 1)
      else d.assets[i].tags = op.tags
    } else if (kind === 'flow' || kind === 'unflow') {
      const i = d.flows.findIndex(f => f.id === op.id)
      if (kind === 'unflow') {
        assert.notEqual(i, -1)
        d.flows.splice(i, 1)
      } else if (i < 0) d.flows.push(fields)
      else d.flows[i] = fields
    } else if (kind === 'history') d.history.push(fields)
    else if (kind === 'backend') d.backend = op.value === 'on'
    else assert.fail('Unexpected operation '+kind)
    d = model.validate(d)
  }
  return d
}
function content(d) {
  const keyed = (rows, key) => Object.fromEntries(rows.map(r => [r[key], r]))
  return {tasks:keyed(d.tasks, 'id'), assets:keyed(d.assets, 'path'), flows:keyed(d.flows, 'id'),
    history:d.history, backend:d.backend}
}
function check(before, after) {
  const original = JSON.stringify([before, after])
  const value = patch(before, after)
  const line = JSON.stringify(value)
  assert.equal(line.includes('\n'), false)
  assert.ok(Buffer.byteLength(line) <= 65536)
  assert.equal(value.expect, sha)
  assert.deepEqual(Object.keys(value), ['expect','ops'])
  assert.deepEqual(content(replay(before, value.ops)), content(model.validate(after)))
  assert.equal(JSON.stringify([before, after]), original)
  assert.equal(JSON.stringify(patch(before, after)), line)
  return value.ops
}

test('release references before deleting a chain and rebind the surviving flow', () => {
  const before = board([task('root'), task('mid','root',{details:{notes:'obsolete'}}), task('child','mid')],
    {flows:[flow('keep','root'), flow('drop','mid')]})
  const after = board([task('child','new'), task('new')], {flows:[flow('keep','new')]})
  const ops = check(before, after)
  assert.deepEqual(ops.filter(o => o.op === 'remove').map(o => o.id), ['mid','root'])
  assert.equal(ops.filter(o => o.op === 'unflow').length, 2)
  assert.ok(ops.findIndex(o => o.op === 'put' && o.depends === '') < ops.findIndex(o => o.op === 'remove'))
  assert.equal(ops.at(-1).op, 'flow')
  assert.ok(!ops.some(o => o.op === 'detail'))
})

test('reverse dependencies in final topological order without extra puts', () => {
  const ops = check(board([task('a'),task('b','a'),task('c','b')]),
    board([task('a','b'),task('b','c'),task('c')]))
  assert.deepEqual(ops, [
    {op:'put',id:'c',depends:''}, {op:'put',id:'b',depends:'c'}, {op:'put',id:'a',depends:'b'}
  ])
})

test('new forward references, ten-field task, revision and history appended last', () => {
  const after = board([task('second','first',{asset:'assets/icon.png', details:{
    revisionName:'R2', decision:'改为正交镜头', disposition:'rework', progress:'0'
  }}), task('first')], {backend:false, flows:[flow('grant','second')], history:[history('R2','first,second')]})
  const ops = check(board(), after)
  assert.deepEqual(ops.slice(0,2).map(o => o.id), ['first','second'])
  assert.equal(Object.keys(ops[1]).length, 10)
  assert.equal(ops.filter(o => o.op === 'detail').length, 4)
  assert.deepEqual(ops.at(-1), {op:'history', ...history('R2','first,second')})
})

test('send changed fields only and preserve path spelling for case-only renames', () => {
  const before = board([task('t','',{details:{progress:'20',notes:'old',model:'A'}})], {assets:[
    {path:'assets/HUD.png',tags:'ui'}, {path:'src/main.wang',tags:'client'}, {path:'assets/old.png',tags:'old'}
  ]})
  const after = board([task('t','',{owner:'',status:'review',details:{progress:'100',model:'A'}})], {assets:[
    {path:'assets/hud.png',tags:'界面'}, {path:'src/main.wang',tags:'client,entry'}
  ]})
  const ops = check(before, after)
  assert.deepEqual(ops.filter(o => o.op === 'put'), [{op:'put',id:'t',owner:'',status:'review'}])
  assert.deepEqual(ops.filter(o => o.op === 'detail'), [
    {op:'detail',id:'t',key:'notes',value:''}, {op:'detail',id:'t',key:'progress',value:'100'}
  ])
  assert.equal(ops.filter(o => o.op === 'tag').length, 4)
})

test('retarget existing flows without remove/reinsert and retain history of deleted tasks', () => {
  const base = {flows:[flow('f','a')], history:[history('R1','a')]}
  const ops = check(board([task('a'),task('b')],base),
    board([task('b')], {...base, flows:[{...flow('f','b'),amount:'101'}]}))
  assert.deepEqual(ops, [{op:'flow', ...flow('f','b'),amount:'101'}, {op:'remove',id:'a'}])
})

test('reject historical rewrites, reordering and truncation', () => {
  const old = [history('old','a'),history('new','b')]
  const before = board([], {history:old})
  for (const h of [[old[0]], [old[1],old[0]], [old[0], {...old[1], decision:'重写'}]]) {
    assert.throws(() => patch(before, board([], {history:h})), /历史/)
  }
  assert.throws(() => patch(before, {...before,truncated:true}), /截断/)
})

test('reject stale or malformed revisions, invalid data and semantic no-ops', () => {
  const before = board([task('a')]), after = board()
  for (const rev of ['',sha.slice(1),sha+'0',sha.toUpperCase(),'x'.repeat(64),null]) {
    assert.throws(() => patch(before,after,rev), /SHA-256/)
  }
  assert.throws(() => patch({...before,revision:'f'.repeat(64)},after), /修订号/)
  assert.throws(() => patch(before,model.validate(before)), /没有/)
  assert.throws(() => patch(before,board([task('a','a')])), /环路/)
  assert.throws(() => patch(before,board([task('a','',{title:'x\ud800'})])), /Unicode/)
})

test('128 operations fit, 129 fail atomically', () => {
  const records = Array.from({length:129}, (_, i) => task('t'+i))
  assert.equal(patch(board(),board(records.slice(0,128))).ops.length, 128)
  assert.throws(() => patch(board(),board(records)), /128/)
})

test('measure the complete UTF-8 request including JSON escapes at 64 KiB', () => {
  const before = board([task('a')])
  const withNote = notes => board([task('a','',{details:{notes}})])
  const initial = '中"\\🙂'
  const remaining = 65536 - Buffer.byteLength(JSON.stringify(patch(before,withNote(initial))))
  const exact = initial + 'x'.repeat(remaining)
  assert.equal(Buffer.byteLength(JSON.stringify(patch(before,withNote(exact)))), 65536)
  assert.throws(() => patch(before,withNote(exact+'x')), /单行 JSON/)
})

test('shrink large fields before adding replacements in an almost full board', () => {
  const details = {notes:'x'.repeat(64000)}
  const ops = check(board([task('new'),task('old','',{details})]),
    board([task('new','',{details}),task('old')]))
  assert.deepEqual(ops[0], {op:'detail', id:'old', key:'notes', value:''})
})

test('defer a growing flow until deleting its old task frees space', () => {
  const before = board([task('old','',{details:{notes:'x'.repeat(64500)}}), task('keep','old')],
    {flows:[flow('f','old')]})
  const after = board([task('keep','',{title:'Changed while detaching'})],
    {flows:[{...flow('f','keep'),resource:'y'.repeat(1500)}]})
  const ops = check(before, after)
  assert.deepEqual(ops.map(op => op.op), ['unflow','put','remove','flow'])
  assert.deepEqual(ops[1], {op:'put',id:'keep',title:'Changed while detaching',depends:''})
})
