// Private preview only. build-reload.ps1 prepends the pinned local profile.
// No remote candidate paths, JS modules, eval or area shared with the asset feed.
import {bindSession,withParticles} from "./game-host.mjs";
import load from "./gameplay.mjs";
export {controls} from "./game-host.mjs";

const HASH=/^[0-9a-f]{64}$/;
const MODULE_MAX=32*1024*1024,SNAPSHOT_MAX=4*1024*1024;
async function candidate(file,generation) {
  if (!file.name.endsWith(".bewang") || file.size<40 || file.size>MODULE_MAX+544)
    throw Error("文件类型或大小不符");
  const bytes=new Uint8Array(await file.arrayBuffer());
  const header=bytes.subarray(32,544);
  const lf=header.indexOf(10);
  if (lf<0 || header.subarray(0,lf).some(b=>b<33||b>126)) throw Error("格式无效");
  const digest=new Uint8Array(await crypto.subtle.digest("SHA-256",bytes.subarray(32)));
  if (!digest.every((b,i)=>bytes[i]===b)) throw Error("SHA-256 校验失败");
  const fields=String.fromCharCode(...header.subarray(0,lf)).split(":");
  const [magic,version,id,schema,source,glue,kind,speed,profile]=fields;
  if (magic!=="BEW1" || fields.length!==9 || !HASH.test(source) ||
      expected.applicationId!==id || expected.schema!==schema || expected.glue!==glue ||
      String(+expected.sprites)!==kind || String(expected.speed)!==speed || expected.profile!==profile)
    throw Error("工程、布局或预览会话不匹配");
  if (!/^[1-9]\d{0,9}$/.test(version) || +version>2147483647 || +version<=generation)
    throw Error("代号过旧或无效");
  const wasm=bytes.subarray(33+lf);
  if (!wasm.length || wasm.length>MODULE_MAX) throw Error("模块大小不符");
  return {version:+version,source,wasm};
}

async function initialize(wasm) {
  // Compile before pausing to snapshot. The only JS glue is pinned at build 0.
  const compiled=await WebAssembly.compile(wasm);
  const module=await load({instantiateWasm(imports,receive) {
    const instance=new WebAssembly.Instance(compiled,imports);
    receive(instance,compiled);
    return instance.exports;
  }});
  if (!module._BEGameSnapshot || !module._BEGameRestore || !module.HEAPU8)
    throw Error("缺少快照 ABI");
  module._BEGameInit();
  return module;
}
function scratch(module,n,use) {
  if (!Number.isInteger(n) || n<=0 || n>SNAPSHOT_MAX) throw Error("BES1 快照大小无效");
  const ptr=module._malloc(n);
  if (!ptr) throw Error("BES1 分配失败");
  try { return use(ptr); } finally { module._free(ptr); }
}
function save({module,instance}) {
  const size=module._BEGameSnapshot(instance,0,0);
  return scratch(module,size,ptr=>{
    if (module._BEGameSnapshot(instance,ptr,size)!==size) throw Error("BES1 快照失败");
    return module.HEAPU8.slice(ptr,ptr+size);
  });
}
function open(module,bytes) {
  const instance=bytes ? scratch(module,bytes.length,ptr=>{
    module.HEAPU8.set(bytes,ptr);
    return module._BEGameRestore(ptr,bytes.length);
  }) : module._BEGameCreate();
  if (!instance) throw Error("BES1 恢复失败");
  return {module,instance,session:bindSession(module,instance,expected.sprites)};
}
function transfer(current,module,canvas) {
  // No await between the final snapshot and the swap. The trial uses its
  // own restored instance: scratch changes made by frame(0) cannot leak.
  const bytes=save(current);
  const trial=open(module,bytes);
  try {
    const out=new Float32Array(68);
    trial.session.frame(0,0,out);
    if (!out.every(Number.isFinite)) throw Error("零步姿态无效");
    if (expected.sprites) trial.session.batch(canvas.width,canvas.height,new Float32Array(8192));
  } finally { trial.session.close(); }
  const next=open(module,bytes);
  try {
    if (module._BEGameSnapshot(next.instance,0,0)!==bytes.length) throw Error("快照结构不稳定");
    return {next,size:bytes.length};
  } catch (error) { next.session.close(); throw error; }
}

export async function createGame(wasm,sprites) {
  if (location.protocol!=="http:" || location.hostname!=="127.0.0.1" || self!==top || !isSecureContext)
    throw Error("仅限本地开发预览");
  const canvas=document.querySelector("canvas");
  if (expected.sprites!==sprites || expected.applicationId!==canvas.dataset.applicationId)
    throw Error("预览包身份不匹配");
  let current=open(await initialize(wasm)),generation=0,rate=0;
  const bar=document.createElement("div"),button=document.createElement("button");
  const label=document.createElement("span"),input=document.createElement("input");
  bar.id="wang-preview";
  bar.style.cssText="position:fixed;right:16px;z-index:10;display:flex;align-items:center;gap:10px;padding:6px 10px;background:#10142bf5;border:1px solid #6267a5;border-radius:10px;font:13px system-ui;color:white;width:max-content;max-width:min(380px,85vw)";
  // Leave the 2D XP meter and 3D keyboard HUD centered and unobstructed.
  bar.style[sprites?"bottom":"top"]="16px";
  button.style.cssText="flex:none;border:none;background:#5744cd;color:white;border-radius:6px;padding:7px 10px;cursor:pointer";
  button.textContent="加载本地模块";
  button.title="仅加载由当前可信工程生成的 .bewang 文件";
  label.style.overflowWrap="anywhere";
  input.type="file";
  input.hidden=true;
  input.accept=".bewang";
  label.setAttribute("role","status");
  bar.append(button,input,label);
  document.body.append(bar);
  function show(result,message) {
    bar.dataset.result=result;
    bar.dataset.generation=String(generation);
    label.style.color=result==="rejected" ? "#ffb59c" : "#eff1ff";
    label.textContent="开发 · G"+generation+"　"+message;
  }
  show("ready",expected.digest.slice(0,8));
  button.onclick=()=>input.click();
  input.onchange=async event=>{
    const file=input.files[0];
    input.value="";
    if (!file || !current || !event.isTrusted || input.disabled) return;
    input.disabled=button.disabled=true;
    show("loading","正在验证…");
    try {
      const {version,source,wasm}=await candidate(file,generation);
      const module=await initialize(wasm);
      if (!current) return;
      const start=performance.now();
      const {next,size}=transfer(current,module,canvas);
      // A migrated game's defaults are not its effective presentation rate.
      // Keep the running host and its particle clock on the same override.
      try { next.session.speed(rate); }
      catch (error) { next.session.close(); throw error; }
      const old=current;
      current=next;
      generation=version;
      try { old.session.close(); } catch (error) { console.error("Retired session:",error); }
      bar.dataset.bytes=String(size);
      bar.dataset.ms=(performance.now()-start).toFixed(3);
      show("accepted","已切换 "+source.slice(0,8)+" · "+size+" B");
    } catch (error) {
      show("rejected","保留当前版本 · "+error.message);
      console.warn("Wang reload rejected:",error.message);
    } finally {
      input.disabled=button.disabled=false;
      canvas.focus({preventScroll:true});
    }
  };
  // The emitter follows the running preview, not each candidate's trial.
  // Keep one presentation module and GPU pass; switching game code must not
  // fire a burst or rewind the effect. Asset changes need a new preview.
  return withParticles(current.module,{
    frame:(n,keys,out)=>current.session.frame(n,keys,out),
    batch:(w,h,out)=>current.session.batch(w,h,out),
    speed(value) { current.session.speed(value); rate=value; },
    close() { if (current) {current.session.close();current=null;bar.remove();} },
  },sprites);
}
