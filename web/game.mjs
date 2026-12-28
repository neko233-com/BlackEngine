import {Logger} from "./logger.mjs";
// Host ABI only. All simulation, button semantics, camera and actor poses
// come from the selected project's compiled Wang gameplay module.
const common = [
  ["KeyA",1],["ArrowLeft",1],["KeyD",2],["ArrowRight",2],
  ["KeyW",4],["ArrowUp",4],["KeyS",8],["ArrowDown",8],
  ["KeyR",128],
];
const standard3D = new Map([...common,["KeyQ",16],["KeyE",32],["Space",64]]);
const standard2D = new Map([...common,["Digit1",16],["Digit2",32],["Digit3",64],
  ["Numpad1",16],["Numpad2",32],["Numpad3",64]]);
// be.keyboard/1: this assignment alone is rewritten in the staged host.
const keyboardMap = null;
const codes = [
  ...Array.from("ABCDEFGHIJKLMNOPQSTUVWXYZ",letter=>"Key"+letter),
  ...Array.from({length:10},(_,i)=>"Digit"+i),
  ...Array.from({length:10},(_,i)=>"Numpad"+i),
  "ArrowLeft","ArrowRight","ArrowUp","ArrowDown","Space",
];

function describeKeys(keys,sprites) {
  const names = sprites ? ["左移","右移","上移","下移","选项1","选项2","选项3"] :
    ["左移","右移","前进","后退","左转","右转","拾取"];
  const groups = new Map();
  for (const [code,mask] of keys) {
    if (!mask || mask===128) continue;
    if (!groups.has(mask)) groups.set(mask,[]);
    const label=code.replace(/^(Key|Digit)/,"").replace("Numpad","Num").replace("Space","空格")
      .replace("ArrowLeft","←").replace("ArrowRight","→").replace("ArrowUp","↑").replace("ArrowDown","↓");
    groups.get(mask).push(label);
  }
  const hints=[];
  for (const [mask,labels] of groups) {
    const actions=names.filter((_,i)=>mask & (1<<i));
    hints.push(labels.join("/")+" "+actions.join("+"));
  }
  return [...hints,"R 重置"].join("　");
}

export function keyboardInput(sprites,audio,bindings=keyboardMap) {
  const standard=sprites ? standard2D : standard3D;
  const custom=bindings?.some((mask,i)=>mask!==(standard.get(codes[i])??0));
  const keys=custom ? new Map(codes.map((code,i)=>[code,bindings[i]])) : standard;
  const physical=new Map();
  let down=0;
  const state={held:0,pending:0,guide:custom ? describeKeys(keys,sprites) : "",press,release,clear};
  function press(code,repeat) {
    const mask=code==="KeyR" ? 128 : keys.get(code);
    if (!mask) return false;
    if (repeat || physical.has(code)) return true;
    physical.set(code,mask);
    const edge=mask & ~down;
    down|=mask;
    state.pending|=edge;
    state.held=down & (sprites ? 15 : 127);
    if (edge & 128) audio.play(2);
    else if (edge & (sprites ? 112 : 64)) audio.play(1);
    return true;
  }
  function release(code) {
    if (!physical.delete(code)) return;
    // A second key may still own any subset of the released mask.
    down=0;
    for (const mask of physical.values()) down|=mask;
    state.held=down & (sprites ? 15 : 127);
  }
  function clear() {
    physical.clear();
    down=state.held=state.pending=0;
  }
  return state;
}

export async function createGame(wasmBinary, sprites=false) {
  const {default:load} = await import("./gameplay.mjs");
  const module = await load({wasmBinary});
  module._BEGameInit();
  return withParticles(module,bindSession(module,module._BEGameCreate(),sprites),sprites);
}

// Optional module: unconfigured builds have neither emitter exports nor a
// particle shader. Feed the same individual calls to both clocks, including
// zero-step queries and the first step of a split, latched tap.
export async function withParticles(module,game,sprites) {
  if (module._BEParticlesMode===undefined) return game;
  try {
    const {createParticles}=await import("./particles.mjs");
    const particles=createParticles(module,sprites);
    let rate=0;
    return {
      particles, batch:game.batch, hud:game.hud,
      frame(ticks,buttons,out) {
        game.frame(ticks,buttons,out);
        particles.advance(ticks,buttons,rate,out[0]);
      },
      speed(value) {
        game.speed(value);
        rate=value;
      },
      close() {
        try { particles.close(); } finally { game.close(); }
      },
    };
  } catch (error) {
    game.close();
    throw error;
  }
}

export function bindSession(module,instance,sprites) {
  if (!instance) throw Error("Wang game creation failed");
  // Frame and batch copy out synchronously and reuse one scratch allocation.
  const ptr = module._malloc((sprites ? 8192 : 68) * 4);
  if (!ptr) {
    module._BEGameDestroy(instance);
    throw Error("Wang pose allocation failed");
  }
  function frame(ticks, buttons, output) {
    if (!instance || module._BEGameFrame(instance,ticks,buttons,ptr) !== 1)
      throw Error("Wang game frame failed");
    // HEAPF32 can change when WebAssembly memory grows.
    output.set(module.HEAPF32.subarray(ptr/4,ptr/4+68));
  }
  function batch(width,height,output) {
    if (!instance || !sprites) throw Error("Wang sprite session not active");
    const count = module._BEGameSprites(instance,width,height,ptr);
    if (!Number.isInteger(count) || count<1 || count>1024) throw Error("invalid Wang sprite batch");
    output.set(module.HEAPF32.subarray(ptr/4,ptr/4+count*8));
    return count;
  }
  function close() {
    if (!instance) return;
    module._BEGameDestroy(instance);
    module._free(ptr);
    instance = 0;
  }
  function speed(value) {
    // 0 restores the compiled project setting. Never scale JS frame time.
    if (!instance || !Number.isInteger(value) || value<0 || value>4 || module._BEGameSpeed(instance,value)!==1)
      throw Error("Wang game speed activation failed");
  }
  return {frame,batch,speed,close,hud:module.hud};
}

// be.gamepad/1 slots: directions, S/E/W/N, LB/RB, LT/RT, LS/RS, aim directions.
// pack-web.ps1 replaces the assignment in the build, never in this source.
const standardPad = [1,2,4,8,64,0,16,32,16,32,0,0,0,0,0,0,0,0];
const gamepadMap = standardPad;
const customPad = gamepadMap.some((bit,i)=>bit!==standardPad[i]);
const customGuide = "手柄使用项目自定义按键　 Start + Back 重置";

function collectHud(canvas,sprites,hint) {
  const positionHud=canvas.hasAttribute("data-player-position-hud");
  if (positionHud && !sprites) {
    const lang=(navigator.language||"en").toLowerCase();
    const traditional=/^zh-(tw|hk|mo)/.test(lang) || lang.includes("hant");
    const chinese=lang.startsWith("zh");
    const pauseText=traditional ? "暫停" : chinese ? "暂停" : "Pause";
    canvas.setAttribute("aria-label",traditional ? "WASD 移動，Q/E 環繞，空白鍵拾取，Esc 暫停。" :
      chinese ? "WASD 移动，Q/E 环绕，空格拾取，Esc 暂停。" : "WASD move, Q/E orbit, Space pick up, Esc pause.");
    const hud=document.createElement("aside");
    hud.id="game";
    hud.className="position-hud";
    hud.innerHTML=`<span class="position" role="status"></span><small>${pauseText}: Esc</small>
      <button class="pause" type="button">${pauseText}</button>
      <div class="pause-overlay" hidden><section><strong></strong><button class="resume" type="button"></button></section></div>`;
    const overlay=hud.querySelector(".pause-overlay");
    overlay.querySelector("strong").textContent=traditional ? "已暫停" : chinese ? "已暂停" : "Paused";
    overlay.querySelector("button").textContent=traditional ? "繼續" : chinese ? "继续" : "Resume";
    document.body.append(hud);
    return hud;
  }
  if (sprites) {
    canvas.setAttribute("aria-label",(hint ? hint+"。拖动移动，升级时点选，右上角重置。" :
      "WASD、方向键或拖动移动，升级时按 1/2/3 或点选，R 或右上角重置。")+
      (customPad ? customGuide : "手柄左摇杆或十字键移动，X/Y/A 分别选择第 1/2/3 项，Start+Back 重置"));
    if (!hint) return null;
  } else canvas.setAttribute("aria-label",(hint ? hint+"。" : "WASD 或方向键移动，Q/E 环绕，空格拾取，R 重置。")+
    (customPad ? customGuide : "手柄左摇杆或十字键移动，X/Y 或 LB/RB 环绕，A 拾取，Start+Back 重置"));
  const hud = document.createElement("aside");
  hud.id = "game";
  hud.innerHTML = sprites ? "<small></small>" : `<span role="status" aria-label="收集进度"></span>
    <small>WASD 移动　 Q / E 环绕　 空格拾取　 R 重置</small>
    <div class="pad">
      <button data-key="KeyQ" aria-label="左转">↶</button><button data-key="KeyW" aria-label="前进">↑</button><button data-key="KeyE" aria-label="右转">↷</button>
      <button data-key="KeyA" aria-label="左移">←</button><button data-key="KeyS" aria-label="后退">↓</button><button data-key="KeyD" aria-label="右移">→</button>
    </div>
    <button class="collect" data-key="Space">拾取</button>
    <button class="reset" data-key="KeyR">重置</button>`;
  if (hint) {
    const guide=hud.querySelector("small");
    guide.className="bindings";
    guide.textContent=hint;
  }
  document.body.append(hud);
  return hud;
}

// Keep independent physical latches. Neither the D-pad nor another control
// sharing a binding may arm a stick or trigger in its dead band.
export function gamepadInput(sprites, audio, bindings=gamepadMap) {
  let index, id, analog, down;
  const state = {held:0, pending:0, connected:false, clear, poll};
  function clear(device) {
    if (device && device.index!==index) return;
    index=id=undefined;
    state.connected=false;
    analog=down=state.held=state.pending=0;
  }
  function latch(value,slot) {
    const bit=1<<slot;
    return Number.isFinite(value) && value<=1 && (analog&bit ? value>0.25 : value>=0.35) ? bit : 0;
  }
  function axis(value,slot) {
    return latch(Math.abs(value),value<0 ? slot : slot+1);
  }
  function trigger(button,slot) {
    return latch(button?.value ?? (button?.pressed ? 1 : 0),slot);
  }
  function poll() {
    let pad;
    // Permissions Policy may block gamepad access in an embedded page.
    try {
      const pads=navigator.getGamepads?.();
      if (pads) for (const candidate of pads) {
        if (candidate?.connected && candidate.mapping==="standard") { pad=candidate; break; }
      }
    } catch { clear(); return; }
    if (!pad) { clear(); return; }
    if (index!==pad.index || id!==pad.id) {
      clear();
      index=pad.index;
      id=pad.id;
      state.connected=true;
    }
    const b=pad.buttons;
    analog=axis(pad.axes[0],0) | axis(pad.axes[1],2)
      | axis(pad.axes[2],14) | axis(pad.axes[3],16)
      | trigger(b[6],10) | trigger(b[7],11);
    let mask=b[8]?.pressed && b[9]?.pressed ? 128 : 0;
    for (let i=0;i<bindings.length;i++) if (analog & (1<<i)) mask|=bindings[i];
    if (b[14]?.pressed) mask|=bindings[0];
    if (b[15]?.pressed) mask|=bindings[1];
    if (b[12]?.pressed) mask|=bindings[2];
    if (b[13]?.pressed) mask|=bindings[3];
    for (let i=0;i<6;i++) if (b[i]?.pressed) mask|=bindings[4+i];
    if (b[10]?.pressed) mask|=bindings[12];
    if (b[11]?.pressed) mask|=bindings[13];
    const pressed=mask & ~down;
    down=mask;
    state.pending |= pressed;
    // Reset and sprite upgrade choices are discrete, not auto-repeat.
    state.held=mask & (sprites ? 15 : 127);
    if (pressed & 128) audio.play(2);
    else if (pressed & (sprites ? 112 : 64)) audio.play(1);
  }
  return state;
}

function playerHud(canvas, hud, signal) {
  if (!hud) return null;
  const layer=document.createElement("canvas");
  layer.width=hud.width;layer.height=hud.height;
  layer.setAttribute("aria-hidden","true");
  Object.assign(layer.style,{position:"fixed",pointerEvents:"none"});
  canvas.after(layer);
  const ctx=layer.getContext("2d");
  ctx.font="16px system-ui,sans-serif";
  ctx.textBaseline="middle";
  ctx.lineWidth=2;
  let previous=null;
  const hits=[];
  function fit(){
    const r=canvas.getBoundingClientRect();
    Object.assign(layer.style,{left:r.left+"px",top:r.top+"px",width:r.width+"px",height:r.height+"px"});
  }
  fit();
  const observer=new ResizeObserver(fit);
  observer.observe(canvas);
  window.addEventListener("resize",fit,{signal});
  signal.addEventListener("abort",()=>{observer.disconnect();layer.remove();},{once:true});
  canvas.addEventListener("pointerdown",event=>{
    if(event.button!==0)return;
    const r=canvas.getBoundingClientRect();
    const x=Math.floor((event.clientX-r.left)*hud.width/r.width);
    const y=Math.floor((event.clientY-r.top)*hud.height/r.height);
    if(hits.some(([l,t,w,h])=>x>=l && x<l+w && y>=t && y<t+h)){
      event.preventDefault();
      event.stopImmediatePropagation();
      hud.tap=(x+1)*16384+y+1;
    }
  },{capture:true,signal});
  return ()=>{
    if(hud.commands===previous)return;
    previous=hud.commands;
    ctx.clearRect(0,0,hud.width,hud.height);
    hits.length=0;
    for(const line of hud.commands.split("\n")){
      const row=line.split("\t");
      if(row.length!==7)continue;
      const [x,y,a,b,color]=row.slice(1,6).map(Number);
      if(row[0]==="H"){hits.push([x,y,a,b]);continue;}
      ctx.fillStyle=ctx.strokeStyle="#"+color.toString(16).padStart(6,"0");
      if(row[0]==="Q")ctx.fillRect(x,y,a,b);
      if(row[0]==="T")ctx.fillText(row[6],x,y+11,a);
      if(row[0]==="L"){ctx.beginPath();ctx.moveTo(x,y);ctx.lineTo(a,b);ctx.stroke();}
    }
  };
}

export function controls(game, canvas, audio, output, sprites=false) {
  const keyboard=keyboardInput(sprites,audio);
  const hud = collectHud(canvas,sprites,keyboard.guide);
  const positionHud=canvas.hasAttribute("data-player-position-hud") && !sprites;
  const score = hud?.querySelector(positionHud ? ".position" : "span");
  const pauseButton=hud?.querySelector(".pause");
  const pauseOverlay=hud?.querySelector(".pause-overlay");
  let gameplayPaused=false, lastPosition="";
  const guide=hud?.querySelector("small"), keyboardGuide=guide?.textContent;
  let showingPad=false;
  let focused=document.hasFocus();
  let pending=0, carry=0, lastScore, lastTotal;
  let storySignals=0, previousStoryButtons=0;
  const held = new Map();
  const controller = new AbortController();
  const drawHud=playerHud(canvas,game.hud,controller.signal);
  const listen = (target,type,listener) => target.addEventListener(type,listener,{signal:controller.signal});
  function togglePause() {
    if (!positionHud) return;
    gameplayPaused=!gameplayPaused;
    keyboard.clear();
    pad.clear();
    held.clear();
    pending=carry=0;
    game.frame(0,128,output);
    game.frame(0,0,output); // Re-arm App.IsPaused's edge detector.
    pauseOverlay.hidden=!gameplayPaused;
    pauseButton.textContent=gameplayPaused
      ? (/^zh-(tw|hk|mo)/i.test(navigator.language||"") ? "繼續" : (navigator.language||"").toLowerCase().startsWith("zh") ? "继续" : "Resume")
      : (/^zh-(tw|hk|mo)/i.test(navigator.language||"") ? "暫停" : (navigator.language||"").toLowerCase().startsWith("zh") ? "暂停" : "Pause");
    Logger.info("BlackEngine pause state: "+(gameplayPaused ? "paused" : "running"));
    return gameplayPaused;
  }
  if (positionHud) window.blackEnginePauseFromAndroid=togglePause;
  function press(id, bit) {
    if (!sprites || bit < 16) held.set(id,bit);
    pending |= bit;
    if (bit===64 || bit===128 || (sprites && bit>=16)) audio.play(bit===128 ? 2 : 1);
  }
  listen(document,"keydown",event=>{
    if (!focused || document.hidden || !event.isTrusted || event.altKey || event.ctrlKey || event.metaKey) return;
    if (positionHud && event.code==="Escape") { event.preventDefault(); togglePause(); return; }
    if (keyboard.press(event.code,event.repeat)) event.preventDefault();
  });
  listen(document,"keyup",event=>{ if (event.isTrusted) keyboard.release(event.code); });
  for (const button of positionHud ? [pauseButton,hud.querySelector(".resume")] : hud?.querySelectorAll("button") ?? []) {
    listen(button,"pointerdown",event=>{
      if (!event.isTrusted || event.button!==0 || document.hidden) return;
      event.preventDefault();
      button.setPointerCapture(event.pointerId);
      if (positionHud) { togglePause(); return; }
      // data-key is a stable button identifier, not the user's keyboard layout.
      press(event.pointerId,standard3D.get(button.dataset.key));
    });
    for (const type of ["pointerup","pointercancel","lostpointercapture"])
      listen(button,type,event=>held.delete(event.pointerId));
    listen(button,"contextmenu",event=>event.preventDefault());
  }
  let drag;
  if (sprites) {
    listen(canvas,"contextmenu",e=>e.preventDefault());
    listen(canvas,"pointerdown",e=>{
      if (!e.isTrusted || e.button!==0 || document.hidden) return;
      e.preventDefault();
      const rect = canvas.getBoundingClientRect();
      const x = (e.clientX-rect.left)/rect.width;
      const y = (e.clientY-rect.top)/rect.height;
      if (x>=0.86 && y<=0.14) press(e.pointerId,128);
      else if (output[2]===1) press(e.pointerId,x<1/3 ? 16 : x<2/3 ? 32 : 64);
      else if (!drag) {
        canvas.setPointerCapture(e.pointerId);
        drag={id:e.pointerId,x:e.clientX,y:e.clientY};
      }
    });
    listen(canvas,"pointermove",e=>{
      if (!e.isTrusted || e.pointerId!==drag?.id) return;
      const dx=e.clientX-drag.x, dy=e.clientY-drag.y;
      press(drag.id,(dx<-8 ? 1 : dx>8 ? 2 : 0) | (dy<-8 ? 4 : dy>8 ? 8 : 0));
    });
    for (const type of ["pointerup","pointercancel","lostpointercapture"])
      listen(canvas,type,e=>{
        held.delete(e.pointerId);
        if (drag?.id===e.pointerId) drag=undefined;
      });
  }
  const pad=gamepadInput(sprites,audio);
  function resetInput() {
    keyboard.clear(); pad.clear(); held.clear(); pending=0; carry=0; drag=undefined;
    storySignals=previousStoryButtons=0;
  }
  listen(window,"blur",()=>{ focused=false; resetInput(); });
  listen(window,"focus",()=>{ focused=true; });
  listen(window,"gamepaddisconnected",event=>pad.clear(event.gamepad));
  listen(document,"visibilitychange",()=>{ focused=document.hasFocus(); resetInput(); });
  listen(window,"pagehide",event=>{
    resetInput();
    if (!event.persisted) {
      if (positionHud && window.blackEnginePauseFromAndroid===togglePause) delete window.blackEnginePauseFromAndroid;
      controller.abort();
      game.close();
    }
  });
  function advance(ms) {
    if (positionHud && gameplayPaused) {
      return 0;
    }
    carry += Math.min(8000/60,ms)*60;
    const ticks = Math.floor(carry/1000);
    carry -= ticks*1000;
    if (focused && !document.hidden) pad.poll();
    let live=keyboard.held | pad.held;
    for (const bit of held.values()) live |= bit;
    const buttons=(live | pending | keyboard.pending | pad.pending) & (positionHud ? 127 : 255);
    if (canvas.dataset?.presentation !== undefined) {
      const storyButtons=(buttons>>>6)&3;
      storySignals |= storyButtons & ~previousStoryButtons;
      previousStoryButtons=storyButtons;
    }
    // A sampled and released tap belongs to exactly one simulation tick,
    // even when a slow render frame needs to catch up several ticks.
    const split=ticks>1 && buttons!==live;
    game.frame(split ? 1 : ticks,buttons,output);
    if (split) game.frame(ticks-1,live,output);
    drawHud?.();
    if (ticks) pending=keyboard.pending=pad.pending=0;
    if (sprites) return ticks;
    if (positionHud) {
      const position=`X ${output[1].toFixed(2)}   Y ${output[2].toFixed(2)}   Z ${output[3].toFixed(2)}`;
      if (position!==lastPosition) score.textContent=lastPosition=position;
      return ticks;
    }
    if (showingPad!==pad.connected) {
      showingPad=pad.connected;
      guide.textContent=!showingPad ? keyboardGuide :
        customPad ? customGuide : "左摇杆移动　 LB / RB 环绕　 A 拾取　 Start + Back 重置";
    }
    if (output[1]!==lastScore || output[3]!==lastTotal) {
      lastScore=output[1];
      lastTotal=output[3];
      score.textContent=lastScore+" / "+lastTotal;
    }
    score.classList.toggle("flash",output[2]>0);
    return ticks;
  }
  return {advance,batch:game.batch,speed:game.speed,particles:game.particles,
    presentationSignals() { const signals=storySignals; storySignals=0; return signals; }};
}
