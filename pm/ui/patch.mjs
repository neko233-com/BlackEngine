// Return a reviewable transaction. No file access, submission or partial export.
export function createPatch(model, before, after, revision) {
  const {assert, validate, encode, list, detailKeys, flowKeys} = model
  assert(typeof revision === 'string' && /^[a-f0-9]{64}$/.test(revision), '需要原始文档的 SHA-256 修订号')
  assert(!before.revision || before.revision === revision, '原始看板与修订号不一致')
  assert(![before, after].some(b => b.ok === false || b.truncated), '不能用错误或截断的看板生成补丁')
  const base = validate(before), next = validate(after)
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
  assert(base.history.every((h, i) => same(h, next.history[i])), '改版历史只允许追加，不能删除、改写或重排')
  const original = encode(base)
  assert(!/[\ud800-\udfff]/u.test(original + '\n' + encode(next)), '看板包含不完整的 Unicode 字符')
  const utf8 = new TextEncoder()
  const bytes = s => utf8.encode(s).length
  const size = (...cells) => bytes('\n' + cells.join('\t'))
  let used = bytes(original)
  const ops = []
  function emit(op, delta) {
    assert(ops.length < 128, '补丁超过 128 步，请分批编辑')
    assert(Object.keys(op).length <= 10 && Object.values(op).every(v => typeof v === 'string'), '操作字段无效')
    // Wang revalidates the TSV after each operation, including temporary edits.
    used += delta
    assert(used <= 65536, '补丁执行中的看板超过 64 KiB，请先减少内容')
    ops.push(op)
  }
  const index = rows => new Map(rows.map(row => [row.id, row]))
  const oldTasks = index(base.tasks), tasks = index(next.tasks)
  const oldFlows = index(base.flows), flows = index(next.flows)
  const flowSize = f => f ? size('flow', ...flowKeys.map(k => f[k])) : 0
  const detailSize = (id, key, value) => value ? size('detail', id, key, value) : 0
  const tagSize = a => a ? size('asset', a.path, a.tags) : 0
  const fields = ['role', 'owner', 'title', 'start', 'end', 'status', 'depends', 'asset']
  const taskSize = t => t ? size('task', t.id, ...fields.map(k => t[k])) : 0
  const removed = id => id && !tasks.has(id)

  // Free references to deleted tasks first. Rebind in one step when the new
  // target already exists. A newly created target must wait for the task pass.
  for (const old of base.flows) {
    const f = flows.get(old.id)
    const delta = flowSize(f) - flowSize(old)
    const ready = f && (!f.task || oldTasks.has(f.task))
    if (!f || (removed(old.task) && (!ready || used + delta > 65536))) {
      emit({op:'unflow', id:old.id}, -flowSize(old))
      oldFlows.delete(old.id)
    } else if (removed(old.task) || (delta < 0 && ready)) {
      emit({op:'flow', ...f}, delta)
      oldFlows.set(f.id, f)
    }
  }
  // tag() retains the original spelling on a case-insensitive match. Delete
  // the old spelling before adding a path that differs in case alone.
  const tags = new Map(next.assets.map(a => [a.path, a]))
  const changes = []
  for (const old of base.assets) {
    const a = tags.get(old.path)
    if (!a) emit({op:'tag', path:old.path, tags:''}, -tagSize(old))
    else {
      tags.delete(old.path)
      if (a.tags !== old.tags) changes.push([{op:'tag', ...a}, tagSize(a) - tagSize(old)])
    }
  }
  for (const a of tags.values()) changes.push([{op:'tag', ...a}, tagSize(a)])
  for (const t of next.tasks) {
    const prior = oldTasks.get(t.id)?.details || {}
    for (const key of detailKeys) {
      const value = t.details[key] || '', old = prior[key] || ''
      if (old !== value) changes.push([{op:'detail', id:t.id, key, value},
        detailSize(t.id, key, value) - detailSize(t.id, key, old)])
    }
  }
  for (const [op, delta] of changes) if (delta < 0) emit(op, delta)

  // validate() has established that both dependency graphs are acyclic.
  function parentsFirst(byId) {
    const seen = new Set(), ordered = []
    function add(t) {
      if (seen.has(t.id)) return
      seen.add(t.id)
      for (const id of list(t.depends)) add(byId.get(id))
      ordered.push(t)
    }
    for (const t of byId.values()) add(t)
    return ordered
  }
  function put(t) {
    const old = oldTasks.get(t.id)
    const op = {op:'put', id:t.id}
    for (const key of fields) {
      if (t[key] !== (old?.[key] ?? '')) op[key] = t[key]
    }
    if (Object.keys(op).length === 2) return
    emit(op, taskSize(t) - taskSize(old))
    oldTasks.set(t.id, t)
  }
  const deletionOrder = parentsFirst(oldTasks).reverse()
  for (const old of base.tasks) {
    const t = tasks.get(old.id)
    if (!t) continue
    const prior = new Set(list(old.depends))
    const detach = list(old.depends).some(removed)
    const delta = taskSize(t) - taskSize(old)
    // Removing edges is always safe. If the final parents are not available
    // yet, clear just the dependency field until the parents-first pass.
    if ((delta <= 0 || (detach && used + delta <= 65536)) && list(t.depends).every(id => prior.has(id))) put(t)
    else if (detach) put({...old, depends:''})
  }
  for (const t of deletionOrder) {
    if (!removed(t.id)) continue
    let freed = taskSize(t)
    for (const [key, value] of Object.entries(t.details)) freed += detailSize(t.id, key, value)
    emit({op:'remove', id:t.id}, -freed)
  }
  // Applying final edges in this order also handles dependency reversals
  // between two retained tasks without creating a transient cycle.
  for (const t of parentsFirst(tasks)) put(t)
  for (const [op, delta] of changes) if (delta >= 0) emit(op, delta)
  for (const f of next.flows) {
    const old = oldFlows.get(f.id)
    if (!same(old, f)) emit({op:'flow', ...f}, flowSize(f) - flowSize(old))
  }
  if (base.backend !== next.backend) {
    const value = next.backend ? 'on' : 'off'
    emit({op:'backend', value}, size('setting', 'backend', value) - (base.backend ? 0 : size('setting', 'backend', 'off')))
  }
  for (const h of next.history.slice(base.history.length)) {
    emit({op:'history', ...h}, size('history', h.revisionName, h.decision, h.taskIds))
  }
  assert(ops.length, '没有可提交的数据变化')
  const patch = {expect:revision, ops}
  assert(bytes(JSON.stringify(patch)) <= 65536, '单行 JSON 请求超过 64 KiB，请分批编辑')
  return patch
}
