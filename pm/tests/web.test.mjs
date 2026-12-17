import test from 'node:test'
import assert from 'node:assert/strict'
import { Buffer, resolveObjectURL } from 'node:buffer'
import { createBoardModel } from '../ui/model.mjs'
import { createCollaboration } from '../ui/collaboration.mjs'
import { createFlows } from '../ui/flows.mjs'
import { createDeliverables } from '../ui/deliverables.mjs'

const model = createBoardModel()
const task = (id, props = {}) => ({
  id, title: '任务 ' + id, role: 'code', status: 'doing',
  start: '2024-02-29', end: '2024-03-01', ...props
})
const flow = (id, from, to, amount = '8', resource = '矿石') => ({id, from, to, amount, resource, task: ''})
const board = (tasks = [], extra = {}) => model.validate({tasks, assets: [], ...extra})

// Supply only the controller callbacks used by these views. No document, disk or network.
const esc = s => String(s).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;')
function context(data) {
  return {
    ...model, data, esc,
    inactive: t => t.details.disposition === 'cut' || (!data.backend && t.role === 'backend'),
    heading: labels => '<table><thead><tr>' + labels.map(s => '<th>' + esc(s) + '</th>').join('') + '</tr></thead><tbody>',
    status: t => model.states[t.status], owner: t => esc(t.owner),
    field: (name, title, value) => '<input name="' + name + '" value="' + esc(value) + '">' + esc(title),
    download: (name, text, mime) => ({name, text, mime})
  }
}

test('BEPROD1 round trip preserves details, disabled roles, flows, tags and archived IDs', () => {
  const data = board([task('A', {role:'backend', asset:'src/a.wang', details:{module:'背包',progress:'0'}})], {
    backend:false, assets:[{path:'src/a.wang', tags:'交付,模块'}],
    flows:[{...flow('income','@source','仓库'), task:'A'}],
    history:[{revisionName:'R1', decision:'保留旧版', taskIds:'A,deleted'}]
  })
  const text = model.encode(data)
  assert.ok(text.startsWith('BEPROD1\ntask\tA\t'))
  assert.ok(text.includes('\nsetting\tbackend\toff\n'))
  assert.deepEqual(model.decode(text.replaceAll('\n','\r\n') + '\r\n'), data)
  assert.deepEqual(model.decode(JSON.stringify(data)), data)
  for (const row of ['setting\tbackend\ton','detail\tA\tmodule\t重复','detail\tmissing\tdoc\t文档','unknown\trow']) {
    assert.throws(() => model.decode(text + '\n' + row))
  }
})

test('role counts cover all twelve departments and reject inherited object keys', () => {
  const roles = 'design code frontend backend art animation cinematic audio pv qa release publishing'.split(' ')
  const data = board(roles.map(role => task(role, {role})))
  assert.deepEqual(data.roles, Object.fromEntries(roles.map(role => [role,1])))
  for (const props of [{role:'constructor'}, {status:'toString'}, {role:'__proto__'}]) {
    assert.throws(() => board([task('x', props)]), /岗位或状态/)
  }
})

test('calendar checks leap day and inclusive owner overlap without trusting imported flags', () => {
  const data = board([
    task('a', {owner:'Dev', conflict:false}), task('b', {owner:'DEV', start:'2024-03-01'}),
    task('c', {owner:'dev', start:'2024-03-02', end:'2024-03-03', conflict:true})
  ])
  assert.deepEqual(data.tasks.map(t => t.conflict), [true,true,false])
  assert.equal(data.conflictCount, 2)
  for (const start of ['2023-02-29','2024-02-30','2024-03-02']) {
    assert.throws(() => board([task('x', {start})]), /日期/)
  }
})

test('dependencies resolve out of order and reject missing, duplicate or cyclic parents', () => {
  const data = board([task('C',{depends:'A,B'}),task('B',{depends:'A'}),task('A',{status:'done'})])
  assert.deepEqual(data.tasks.map(t => t.blocked), [true,false,false])
  assert.equal(data.blockedCount, 1)
  assert.throws(() => board([task('a',{depends:'b'})]), /不存在/)
  assert.throws(() => board([task('a',{depends:'b,b'}),task('b')]), /重复/)
  assert.throws(() => board([task('a',{depends:'b'}),task('b',{depends:'a'})]), /环路/)
})

test('paths are project-relative, reject reserved names, duplicate paths and duplicate tags', () => {
  for (const path of ['assets/海港/灯塔.png','Editor/tools.wang','src/ui/menu.wang','game.settings.json']) {
    assert.ok(model.validPath(path), path)
  }
  for (const asset of ['../x','assets/../x','assets/COM¹.wav','assets/nul .txt','assets/a.','assets/.git/foo',
    'assets//x','assets/a\\b','assets/f:ads','C:/x','https://example.invalid/a','assets/\u202eb.png']) {
    assert.throws(() => board([task('a',{asset})]), /路径|字段/, asset)
  }
  const a = {path:'assets/hero.png',tags:'Art'}
  assert.throws(() => board([], {assets:[a,{...a,path:'assets/HERO.png'}]}), /重复/)
  assert.throws(() => board([], {assets:[{...a,tags:'Art,art'}]}), /标签/)
})

test('directory discovery and preview reject invisible controls before metadata import', () => {
  const {deliveryType} = createDeliverables(context(board()))
  for (const c of ['\u0000','\t','\u007f','\u0085','\u061c','\u200d','\u202e','\u2067','\ufeff']) {
    const path = 'assets/图' + c + '片.jpg'
    assert.equal(model.validPath(path), false, JSON.stringify(path))
    assert.equal(deliveryType(path), '', JSON.stringify(path))
    assert.throws(() => board([], {assets:[{path,tags:'美术'}]}), /素材路径/)
  }
  for (const path of [undefined, null, 42, ['assets/a.png']]) {
    assert.equal(model.validPath(path), false)
    assert.equal(deliveryType(path), '')
  }
})

test('detail validation rejects invalid progress, dispositions and control characters', () => {
  for (const details of [{progress:'01'},{progress:'101'},{progress:90},{disposition:'done'},
    {notes:'=formula'},{notes:'行一\n行二'},{notes:'a\u061cb'},{unexpected:'x'}]) {
    assert.throws(() => board([task('A',{details})]), /进度|处置|交付/)
  }
})

test('metadata limit counts UTF-8 bytes including TSV overhead', () => {
  const withNotes = notes => board([task('a',{details:{notes}})])
  const room = 65536 - Buffer.byteLength(model.encode(withNotes('值')))
  const notes = '值' + '界'.repeat(Math.floor(room / 3)) + 'x'.repeat(room % 3)
  assert.equal(Buffer.byteLength(model.encode(withNotes(notes))), 65536)
  assert.throws(() => withNotes(notes + 'x'), /64 KiB/)
})

test('filtered collaboration still detects ancestor scopes owned by hidden tasks', () => {
  const scoped = (id, scope, props = {}) => task(id,{owner:id,details:{scope},...props})
  const data = board([
    scoped('shown','./SRC\\UI/menu.wang,src/ui/menu.wang'), scoped('hidden','src/ui/'),
    scoped('sibling','src/ui2'), scoped('finished','src',{status:'done'}),
    scoped('disabled','src',{role:'backend'}), scoped('removed','src',{details:{scope:'src',disposition:'cut'}}),
    scoped('later','src',{start:'2024-03-02',end:'2024-03-04'})
  ], {backend:false})
  const {collaborationTable,collaborationScope} = createCollaboration(context(data))
  const html = collaborationTable([data.tasks[0]])
  assert.match(html, /范围冲突 · hidden</)
  assert.doesNotMatch(html, /data-id="hidden"|排期重叠 ·/)
  assert.deepEqual([...collaborationScope(data.tasks[0].details.scope).paths], ['src/ui/menu.wang'])
  assert.equal(collaborationScope('src/../ui,assets/*').invalid, true)
})

test('same owner is overbooked without creating a cross-owner scope conflict', () => {
  const data = board(['Agent','AGENT'].map((owner,i) => task('t'+i,{owner,details:{scope:'src'}})))
  const html = createCollaboration(context(data)).collaborationTable([data.tasks[0]])
  assert.match(html, /排期重叠 · t1/)
  assert.doesNotMatch(html, /范围冲突 ·/)
})

test('diamond dependencies report each upstream change once until verified rework finishes', () => {
  function impact(evidence) {
    const details = {disposition:'rework', progress:'100', ...evidence}
    const data = board([task('A',{status:'done',details}),task('B',{depends:'A'}),
      task('C',{depends:'A'}),task('D',{depends:'B,C'})])
    return createCollaboration(context(data)).collaborationTable([data.tasks[3]])
  }
  assert.match(impact({}), /上游变更 · A</)
  assert.doesNotMatch(impact({evidence:'验收通过'}), /上游变更 ·|复核上游改版/)
})

test('revision applies only to the chosen tasks and preserves the previous plan', () => {
  const data = board([task('A',{details:{notes:'原说明'}}),task('B')])
  let save, next
  const ctx = {...context(data),modal:(_title,_fields,apply) => {save=apply},change:d => {next=model.validate(d)}}
  createFlows(ctx).revision()
  const draft = {revisionName:'R2',decision:'重新评估',disposition:'review',taskIds:'A'}
  assert.throws(() => save({...draft,taskIds:'missing'}), /现有任务/)
  assert.equal(next, undefined)
  save(draft)
  assert.deepEqual(next.history, [{revisionName:'R2',decision:'重新评估',taskIds:'A'}])
  assert.equal(next.tasks[0].details.notes, '原说明')
  assert.equal(next.tasks[0].details.disposition, 'review')
  assert.deepEqual(next.tasks[1], data.tasks[1])
  assert.deepEqual(data.history, [])
  assert.throws(() => model.validate({...next, history:next.history.concat(next.history)}), /版本名/)
})

test('flows reject wrong-direction terminals, invalid quantities and dangling task links', () => {
  const valid = flow('f','@source','仓库','1000000000')
  assert.equal(board([], {flows:[valid]}).flows[0].amount, '1000000000')
  for (const patch of [{from:'@sink'},{to:'@source'},{task:'missing'},
    {amount:2},{amount:'0'},{amount:'01'},{amount:'1.5'},{amount:'1000000001'}]) {
    assert.throws(() => board([], {flows:[{...valid,...patch}]}), /数据流|数量|任务/)
  }
  assert.throws(() => board([], {flows:[valid, valid]}), /重复/)
})

test('flow search filters rows while evaluating the complete resource cycle', () => {
  const flows = [flow('income','@source','仓库'),flow('spend','仓库','@sink')]
  const html = createFlows(context(board([], {flows}))).flowTable('income')
  assert.match(html, /收支平衡/)
  assert.match(html, /data-flow="income"/)
  assert.doesNotMatch(html, /data-flow="spend"|无消耗|无来源/)
})

test('net zero does not conceal a disconnected loop or an imbalance in another resource', () => {
  const flows = [flow('a','甲','乙'),flow('b','乙','甲'),
    flow('in','@source','甲','10','木材'),flow('out','甲','@sink','8','木材')]
  const html = createFlows(context(board([], {flows}))).flowTable()
  assert.match(html, /甲（无来源、无消耗）/)
  assert.match(html, /乙（无来源、无消耗）/)
  assert.match(html, /甲（净值 2）/)
  assert.doesNotMatch(html, /收支平衡/)
})

test('audio delivery labels, extra fields and case-insensitive asset tags survive role filtering', () => {
  const details = {effect:'assets/description.png',prefab:'港口',evidence:'已试听',progress:'100'}
  const data = board([task('sound',{role:'audio',asset:'assets/horn.WAV',details}),task('other')],
    {assets:[{path:'assets/horn.wav',tags:'音频,汽笛'}]})
  const view = createDeliverables(context(data))
  const html = view.deliveryTable(data.tasks,'audio')
  assert.match(html, /效果描述.*关联预制体/)
  assert.match(html, /交接证据.*100%.*已试听/)
  assert.match(html, /<audio hidden data-delivery-media="assets\/horn.WAV"/)
  assert.match(html, /音频,汽笛/)
  assert.doesNotMatch(html, /data-id="other"|<img/)
  const fields = view.deliveryFields(data.tasks[0])
  assert.match(fields, /name="d_effect"/)
  assert.match(fields, /name="d_prefab"/)
})

test('disabled backend and cut tasks remain identifiable without loading media', () => {
  const data = board([task('server',{role:'backend',asset:'assets/a.jpg'}),
    task('old',{role:'art',details:{disposition:'cut',final:'assets/b.webp'}})], {backend:false})
  const html = createDeliverables(context(data)).deliveryTable(data.tasks,'')
  assert.match(html, /后端管理表 · 已停用/)
  assert.equal(html.match(/class="inactive"/g)?.length, 2)
  assert.doesNotMatch(html, /data-delivery-media/)
})

test('static exports escape user text and omit live media and editing controls', () => {
  const data = board([task('a',{title:'<script>test</script>',asset:'assets/a.jpg',details:{notes:'[link](target)|extra'}})])
  const view = createDeliverables(context(data))
  const html = view.deliveryExport('html',data.tasks,'code')
  assert.equal(html.mime, 'text/html')
  assert.match(html.text, /&lt;script&gt;test/)
  assert.doesNotMatch(html.text, /<script|<img|data-id=/)
  const md = view.deliveryExport('md',data.tasks,'code')
  assert.equal(md.name, 'blackengine-PM-code.md')
  assert.match(md.text, /&#124;extra/)
  assert.doesNotMatch(md.text, /\[link\]|<script/)
  assert.throws(() => view.deliveryExport('doc',data.tasks,'code'), /Markdown/)
})

test('preview accepts local media extensions and excludes unsupported or unsafe paths', () => {
  const {deliveryType} = createDeliverables(context(board()))
  assert.equal(deliveryType('assets/角色.WEBP'), 'image/webp')
  assert.equal(deliveryType('assets/sound.ogg'), 'audio/ogg')
  for (const path of ['assets/vector.svg','assets/x.html','https://example.invalid/a.jpg',
    '/abs.jpg','assets/%2e%2e/a.jpg','assets/../a.wav','assets/aux.jpg','a.png?q','a.png#x']) {
    assert.equal(deliveryType(path), '', path)
  }
})

test('media needs read permission, deduplicates identical paths and revokes the URL on navigation', async () => {
  let granted = false, reads = 0
  const ctx = context(board())
  ctx.directory = {
    queryPermission: async () => granted ? 'granted' : 'denied',
    getFileHandle: async name => ({getFile: async () => {
      reads++
      return new Blob([name === 'horn.wav' ? 'RIFF0000WAVE' : 'plain text data'])
    }})
  }
  const {deliveryMedia} = createDeliverables(ctx)
  const node = name => ({
    tagName:'AUDIO',dataset:{deliveryMedia:name},hidden:true,parentElement:{},
    addEventListener(){},pause(){},load(){},removeAttribute(key){delete this[key]}
  })
  const nodes = [node('horn.wav'),node('horn.wav'),node('wrong.wav')]
  const root = {querySelectorAll:() => nodes}
  await deliveryMedia(root)
  assert.equal(reads, 0)
  granted = true
  await deliveryMedia(root)
  const url = nodes[0].src
  try {
    assert.equal(reads, 2)
    assert.deepEqual(nodes.map(n => n.hidden), [false,false,true])
    assert.equal(nodes[1].src, url)
    assert.equal(resolveObjectURL(url)?.type, 'audio/wav')
  } finally {
    ctx.directory = null
    await deliveryMedia(root)
  }
  assert.ok(nodes.every(n => n.hidden && !n.src))
  assert.equal(resolveObjectURL(url), undefined)
})
