// Standalone PM only. Use a local Playwright installation and no network.
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'
import { readFile, writeFile } from 'node:fs/promises'
import { pathToFileURL } from 'node:url'
import { resolve } from 'node:path'
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_CORE||'playwright-core')
const folder=resolve(process.argv[2])
const browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_BIN||undefined})
try{
  const context=await browser.newContext({offline:true,viewport:{width:1520,height:950}})
  const page=await context.newPage()
  const errors=[]
  page.on('pageerror',e=>{errors.push(e.message);console.error(e.message)})
  page.on('console',m=>{if(m.type()==='error')errors.push(m.text())})
  page.setDefaultTimeout(4500)
  const click=q=>page.locator(q).first().click()
  const tab=name=>click('[data-tab="'+name+'"]')
  const text=()=>page.locator('#content').innerText()
  async function readDownload(action){
    const [file]=await Promise.all([page.waitForEvent('download'),action()])
    return file.path()
  }
  await page.goto(pathToFileURL(resolve(folder,'harbor.html')).href)
  assert.equal(await page.locator('.g-row').count(),12)
  await page.screenshot({path:resolve(folder,'timeline.png')})
  const first=page.locator('[data-id=t1] .bar')
  const pos=await first.boundingBox()
  const original=await first.getAttribute('style')
  await page.mouse.move(pos.x+15,pos.y+10)
  await page.mouse.down()
  await page.mouse.move(pos.x+98,pos.y+10,{steps:6})
  await page.keyboard.press('Escape')
  await page.mouse.up()
  assert.equal(await first.getAttribute('style'),original)
  await tab('roles')
  await page.selectOption('#role','audio')
  assert.match(await text(),/潮声持续/)
  assert.match(await text(),/harbor.prefab/)
  const md=await readDownload(()=>click('#md'))
  assert.match(await readFile(md,'utf8'),/horn.wav/)
  const html=await readDownload(()=>click('#deptHtml'))
  assert.doesNotMatch(await readFile(html,'utf8'),/<script/i)
  await page.selectOption('#role','art')
  assert.match(await text(),/beacon-draft.png/)
  await click('[data-id=t2]')
  await page.fill('input[name=d_final]','assets/art/review.png')
  await click('#apply')
  assert.match(await text(),/review.png/)
  await tab('team')
  assert.match(await text(),/需划分范围/)
  assert.match(await text(),/model-A/)
  assert.match(await text(),/model-B/)
  assert.match(await text(),/R3/)
  await click('#create')
  for(const [name,value] of Object.entries({revisionName:'R4',decision:'回到二维构图',taskIds:'t2,t4'}))await page.fill('input[name='+name+']',value)
  await click('#apply')
  assert.match(await text(),/回到二维构图/)
  await tab('flows')
  assert.match(await text(),/收支平衡/)
  await click('[data-flow=expedition]')
  await page.fill('[name=amount]','8')
  await click('#apply')
  assert.match(await text(),/净值 2/)
  await tab('tasks')
  await click('#create')
  await page.fill('input[name=title]','每周复盘')
  await page.selectOption('[name=role]','design')
  await page.fill('[name=d_doc]','design/weekly.md')
  await click('#apply')
  assert.match(await text(),/每周复盘/)
  async function exportReport(format){
    await click('#export')
    await page.selectOption('[name=format]',format)
    return readDownload(()=>click('#apply'))
  }
  const json=JSON.parse(await readFile(await exportReport('json'),'utf8'))
  assert.equal(json.tasks.length,13)
  assert.equal(json.history.length,3)
  assert.equal(json.tasks[1].details.final,'assets/art/review.png')
  assert.equal(json.flows[1].amount,'8')
  const patch=await readFile(await exportReport('patch'),'utf8')
  const request=JSON.parse(patch)
  assert.ok(request.ops.some(op=>op.op==='history'&&op.revisionName==='R4'))
  assert.ok(request.ops.some(op=>op.op==='flow'&&op.amount==='8'))
  assert.ok(request.ops.length<15)
  if(process.argv[3])await writeFile(process.argv[3],patch,{flag:'wx'})
  const tsv=await exportReport('tsv')
  const restored=await context.newPage()
  restored.on('pageerror',e=>errors.push(e.message))
  const report=await readFile(await exportReport('html'),'utf8')
  await restored.setContent(report)
  assert.equal(await restored.locator('.g-row').count(),13)
  await restored.setInputFiles('#upload',{name:'production.tsv',mimeType:'text/tab-separated-values',buffer:await readFile(tsv)})
  await restored.waitForFunction(()=>document.querySelector('#notice').textContent.includes('已导入'))
  await restored.setViewportSize({width:390,height:844})
  await restored.locator('[data-tab=team]').click()
  assert.match(await restored.locator('#content').innerText(),/回到二维构图/)
  assert.equal(await restored.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true)
  // Simulate the directory API, without granting access to the developer's disk.
  const project=await context.newPage()
  project.setDefaultTimeout(4000)
  project.on('pageerror',e=>errors.push(e.message))
  await project.goto(pathToFileURL(resolve(folder,'harbor.html')).href)
  await project.evaluate(({raw,png})=>{
    window.ledger=raw
    window.released=[]
    const revoke=URL.revokeObjectURL.bind(URL)
    URL.revokeObjectURL=url=>{window.released.push(url);revoke(url)}
    const wave=new Uint8Array(64)
    for(const [at,id] of [[0,'RIFF'],[8,'WAVE']])wave.set(new TextEncoder().encode(id),at)
    const image=Uint8Array.from(atob(png),c=>c.charCodeAt(0))
    const fs={
      name:'本地媒体',
      async requestPermission(){return 'granted'},
      async *entries(){},
      async getDirectoryHandle(){return fs},
      async getFileHandle(name){return {
        async getFile(){return new File([name==='production.tsv'?window.ledger:name.endsWith('.wav')?wave:image],name)},
        async createWritable(){
          let pending=''
          return {async write(value){pending=value},async close(){window.ledger=pending},async abort(){}}
        }
      }}
    }
    window.showDirectoryPicker=async()=>fs
  },{raw:await readFile(tsv,'utf8'),png:(await readFile(resolve(folder,'timeline.png'))).toString('base64')})
  await project.click('#project')
  await project.waitForFunction(()=>document.querySelector('#project').textContent.includes('本地媒体'))
  await project.click('[data-tab=roles]')
  await project.selectOption('#role','art')
  await project.waitForFunction(()=>[...document.querySelectorAll('img')].filter(i=>i.naturalWidth&&i.src.startsWith('blob:')).length>=2)
  await project.selectOption('#role','audio')
  await project.waitForFunction(()=>document.querySelector('audio')?.src.startsWith('blob:'))
  assert.ok(await project.evaluate(()=>window.released.length>=2))
  await project.click('#backend')
  await project.click('#save')
  await project.waitForFunction(()=>document.querySelector('#notice').textContent.includes('已保存'))
  await project.click('#backend')
  await project.evaluate(()=>{window.ledger+='\\nhistory\\tR5\\t另一个写入者\\tt1'})
  await project.click('#save')
  await project.waitForFunction(()=>document.querySelector('#notice').textContent.includes('磁盘文件已变化'))
  assert.match(await project.evaluate(()=>window.ledger),/另一个写入者/)
  assert.deepEqual(errors,[])
  console.log('PASS offline PM timeline, drag cancel, role sheets, Markdown, HTML, JSON, TSV, revision, flow, responsive')
}finally{await browser.close()}
