import test from "node:test";
import assert from "node:assert/strict";
import { controls } from "./game.mjs";

class Target {
  listeners = new Map();
  addEventListener(type, listener) {
    const rows=this.listeners.get(type) ?? [];
    rows.push(listener);
    this.listeners.set(type,rows);
  }
  fire(type,event={}) {
    for (const listener of this.listeners.get(type) ?? []) listener({
      preventDefault(){}, ...event,
    });
  }
}

class Element extends Target {
  attributes = new Set();
  children = new Map();
  hidden = false;
  textContent = "";
  setAttribute(name) { this.attributes.add(name); }
  hasAttribute(name) { return this.attributes.has(name); }
  append() {}
  setPointerCapture() {}
  querySelector(selector) { return this.children.get(selector) ?? new Element(); }
}

test("opt-in position HUD pauses on Escape, resumes, and masks normal bit 128", () => {
  const prior={document:globalThis.document,window:globalThis.window,navigator:globalThis.navigator};
  const page=new Target();
  let madeHud;
  page.hidden=false;
  page.hasFocus=()=>true;
  page.body={append(){}};
  page.createElement=()=>{
    const hud=new Element();
    const pause=new Element();
    const resume=new Element();
    const overlay=new Element();
    overlay.hidden=true;
    overlay.querySelector=(selector)=>selector==="strong" ? new Element() : resume;
    hud.children.set(".position",new Element());
    hud.children.set(".pause",pause);
    hud.children.set(".resume",resume);
    hud.children.set(".pause-overlay",overlay);
    madeHud=hud;
    return hud;
  };
  const browser=new Target();
  Object.defineProperty(globalThis,"document",{configurable:true,value:page});
  Object.defineProperty(globalThis,"window",{configurable:true,value:browser});
  Object.defineProperty(globalThis,"navigator",{configurable:true,value:{language:"en-US",getGamepads:()=>[]}});
  try {
    const canvas=new Element();
    canvas.setAttribute("data-player-position-hud","");
    const calls=[];
    const output=new Float32Array(68);
    output[1]=1.25; output[2]=2.5; output[3]=-3.75;
    const game={
      frame(ticks,buttons,poses) { calls.push({ticks,buttons}); poses[1]=1.25; poses[2]=2.5; poses[3]=-3.75; },
      batch(){}, speed(){}, close(){},
    };
    const audio={play(){}};
    const hud=controls(game,canvas,audio,output,false);
    hud.advance(17);
    assert.match(madeHud.querySelector(".position").textContent,/X 1\.25\s+Y 2\.50\s+Z -3\.75/);
    assert.equal(hud.positionHud,undefined); // Public controller shape remains unchanged.
    assert.equal(calls.at(-1).ticks,1);

    page.fire("keydown",{isTrusted:true,code:"Escape",altKey:false,ctrlKey:false,metaKey:false});
    assert.deepEqual(calls.slice(-2),[{ticks:0,buttons:128},{ticks:0,buttons:0}]);
    const pausedCount=calls.length;
    assert.equal(hud.advance(1000),0);
    assert.equal(calls.length,pausedCount+1);
    assert.deepEqual(calls.at(-1),{ticks:0,buttons:0});
    assert.equal(madeHud.querySelector(".pause-overlay").hidden,false);

    madeHud.querySelector(".resume").fire("pointerdown",{isTrusted:true,button:0,pointerId:1});
    assert.deepEqual(calls.slice(-2),[{ticks:0,buttons:128},{ticks:0,buttons:0}]);
    assert.equal(madeHud.querySelector(".pause-overlay").hidden,true);
    assert.equal(typeof window.blackEnginePauseFromAndroid,"function");
    window.blackEnginePauseFromAndroid();
    assert.deepEqual(calls.slice(-2),[{ticks:0,buttons:128},{ticks:0,buttons:0}]);
    window.blackEnginePauseFromAndroid();
    assert.deepEqual(calls.slice(-2),[{ticks:0,buttons:128},{ticks:0,buttons:0}]);
    page.fire("keydown",{isTrusted:true,code:"KeyR",altKey:false,ctrlKey:false,metaKey:false});
    hud.advance(17);
    assert.equal(calls.at(-1).buttons & 128,0);
  } finally {
    Object.defineProperty(globalThis,"document",{configurable:true,value:prior.document});
    Object.defineProperty(globalThis,"window",{configurable:true,value:prior.window});
    Object.defineProperty(globalThis,"navigator",{configurable:true,value:prior.navigator});
  }
});
