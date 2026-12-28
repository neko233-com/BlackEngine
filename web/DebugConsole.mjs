import {Logger} from "./logger.mjs";

const language = navigator.language.toLowerCase();
const [title, clear, filter, empty, toggle] = language.startsWith("zh")
  ? /hant|tw|hk|mo/.test(language)
    ? ["偵錯主控台", "清除", "搜尋記錄", "沒有相符的記錄", "切換輸出"]
    : ["调试控制台", "清空", "搜索日志", "没有匹配的日志", "切换输出"]
  : ["Debug console", "Clear", "Search logs", "No matching entries", "Toggle output"];
const host = document.createElement("div");
host.style.cssText = "position:fixed;z-index:2147483647;right:max(12px,env(safe-area-inset-right));bottom:max(12px,env(safe-area-inset-bottom))";
const root = host.attachShadow({mode:"open"});
root.innerHTML = `
<style>
*{box-sizing:border-box}section,button,input{font:14px system-ui;color:#eef4ff}
section{width:min(660px,94vw);background:#111923fa;border:1px solid #465364;border-radius:14px;
 box-shadow:0 14px 56px #0007;overflow:hidden}
header,nav{display:flex;align-items:center;gap:6px;padding:10px 12px;flex-wrap:wrap}
header{background:#202e3c}strong{font-size:16px;margin-right:auto}
button,input{border:1px solid #506074;background:#172331;border-radius:7px;padding:8px 11px;min-height:36px}
button{cursor:pointer;font-weight:600;touch-action:manipulation}
input{flex:1;min-width:120px;width:100%}input::placeholder{color:#afbdca}
button[aria-pressed=false]{text-decoration:line-through;opacity:.55}
.debug{color:#c0afff}.info{color:#7ad4f9}.warn{color:#ffcc71}.error{color:#ff9292}
article{padding:0 12px;height:min(45vh,370px);overflow:auto;overscroll-behavior:contain;font:13px/1.6 ui-monospace,monospace}
p{padding:7px 0;margin:0;display:flex;gap:9px;border-top:1px solid #283648;overflow-wrap:anywhere;white-space:pre-wrap}
b{flex:0 0 42px}small{color:#aabed0;font:inherit}
</style>
<button id="open">›_ ${title}</button>
<section hidden aria-label="${title}"><header><strong>${title}</strong><small></small>
<button id="clear">${clear}</button><button id="close" aria-label="×">✕</button></header>
<nav><input type="search" placeholder="${filter}" aria-label="${filter}"></nav>
<article tabindex="0"></article></section>`;
const find = s => root.querySelector(s);
const panel = find("section"), list = find("article"), search = find("input"), open = find("#open");
const entries = [];
let dirty = false;
function render() {
  dirty = false;
  if (panel.hidden) return;
  const follow = list.scrollHeight - list.clientHeight - list.scrollTop < 16;
  const query = search.value.toLowerCase();
  const rows = document.createDocumentFragment();
  for (const {level, message, time} of entries) {
    if (!Logger.enabled(level) || !(level+" "+message).toLowerCase().includes(query)) continue;
    const row = document.createElement("p"), stamp = document.createElement("small"), tag = document.createElement("b");
    stamp.textContent = time;
    tag.textContent = level;
    tag.className = level;
    row.append(stamp, tag, document.createTextNode(message));
    rows.append(row);
  }
  find("small").textContent = rows.childElementCount + " / " + entries.length;
  list.replaceChildren(rows.childElementCount ? rows : empty);
  if (follow) list.scrollTop = list.scrollHeight;
}
for (const level of Logger.levels) {
  const button = document.createElement("button");
  button.textContent = level;
  button.className = level;
  button.title = toggle + " " + level;
  button.setAttribute("aria-pressed", Logger.enabled(level));
  button.onclick = () => {
    Logger.setEnabled(level, !Logger.enabled(level));
    button.setAttribute("aria-pressed", Logger.enabled(level));
    render();
  };
  find("nav").insertBefore(button, search);
}
Logger.observe((level, message) => {
  if (entries.length >= 256) entries.shift();
  entries.push({level, message, time: new Date().toTimeString().slice(0,8)});
  if (!panel.hidden && !dirty) { dirty = true; requestAnimationFrame(render); }
});
open.onclick = () => { panel.hidden = false; open.hidden = true; render(); list.scrollTop = list.scrollHeight; };
find("#close").onclick = () => { panel.hidden = true; open.hidden = false; };
find("#clear").onclick = () => { entries.length = 0; render(); };
search.oninput = render;
for (const event of ["keydown","keyup","pointerdown","pointerup","touchstart","touchend","wheel"]) {
  host.addEventListener(event, e => e.stopPropagation());
}
document.body.append(host);
