// Contract tests for the real host controls. No device or WebGPU required.
import {test} from "node:test";
import assert from "node:assert/strict";
import {controls,gamepadInput} from "./game.mjs";

for (const sprites of [true,false]) test(sprites?"2D pad controls":"3D pad controls",t=>{
  const hud={hasAttribute:()=>false,setAttribute(){},querySelectorAll:()=>[],querySelector:()=>({classList:{toggle(){}}})};
  const canvas=Object.assign(new EventTarget(),hud);
  const document=Object.assign(new EventTarget(),{
    body:{append(){}},createElement:()=>hud,hasFocus:()=>true
  });
  const window=new EventTarget();
  let pads=[];
  const stub={window,document,navigator:{getGamepads:()=>pads}};
  for (const [name,value] of Object.entries(stub)) {
    const old=Object.getOwnPropertyDescriptor(globalThis,name);
    Object.defineProperty(globalThis,name,{configurable:true,value});
    t.after(()=>old ? Object.defineProperty(globalThis,name,old) : delete globalThis[name]);
  }
  const samples=[];
  const host=controls({frame:(n,b)=>samples.push([n,b]),close(){}},canvas,{play(){}},new Float32Array(68),sprites);
  function sample(n,...expected) {
    host.advance(n*1000/60);
    assert.deepEqual(samples.splice(0),expected);
  }
  const pad={id:"sim",index:1,mapping:"standard",connected:true,axes:[0,0],buttons:[]};
  const press=(...buttons)=>{pad.buttons=Array.from({length:17},(_,i)=>({pressed:buttons.includes(i)}));};
  const release=()=>{press();pad.axes=[0,0];sample(1,[1,0]);};
  pads=[null,pad];
  for (const [key,bit] of [[14,1],[15,2],[12,4],[13,8],[2,16],[4,16],[3,32],[5,32],[0,64],[1,0],[8,0],[9,0]]) {
    press(key);
    sample(1,[1,bit]);
    sample(1,[1,sprites && bit>=16 ? 0 : bit]);
    release();
  }
  press(1,6,7,10,11,16);
  pad.axes=[0,0,1,-1];
  sample(1,[1,0]); // Unconfigured controls remain inert.
  release();
  press(8,9,14,2);
  sample(3,[1,145],[2,sprites ? 1 : 17]);
  sample(1,[1,sprites ? 1 : 17]);
  release();
  pad.axes=[-0.35,0.35];
  sample(1,[1,9]);
  pad.axes=[-0.26,0.26];
  sample(1,[1,9]);
  pad.axes=[-0.25,0.25];
  sample(1,[1,0]);
  pad.axes=[0.35,-0.35];
  sample(1,[1,6]);
  pad.axes=[-0.34,0.34];
  press(14,13);
  sample(1,[1,9]);
  press();
  sample(1,[1,0]); // D-pad must not have latched either axis.
  pad.axes=[NaN,Infinity];
  sample(1,[1,0]);
  release();
  press(0,15);
  sample(0,[0,66]);
  press();
  sample(0,[0,66]);
  sample(8,[1,66],[7,0]);
  sample(1,[1,0]);
  press(8,9,14);
  sample(0,[0,129]);
  pad.connected=false;
  sample(1,[1,0]);
  pad.connected=true;
  pad.mapping="";
  sample(1,[1,0]);
  pad.mapping="standard";
  sample(0,[0,129]);
  window.dispatchEvent(Object.assign(new Event("gamepaddisconnected"),{gamepad:pad}));
  release();
  press(8,9,15);
  sample(0,[0,130]);
  window.dispatchEvent(new Event("blur"));
  sample(1,[1,0]);
  window.dispatchEvent(new Event("focus"));
  release();
  press(8,9);
  sample(0,[0,128]);
  pads=[{...pad,index:0,buttons:[]},pad];
  sample(1,[1,0]);
  pads=[pad];
  sample(0,[0,128]);
  navigator.getGamepads=()=>{throw new DOMException("blocked","SecurityError");};
  sample(1,[1,0]);
  delete navigator.getGamepads;
  sample(1,[1,0]);
  window.dispatchEvent(new Event("pagehide"));
});

function padFixture(t,bindings,sprites=false) {
  const device={id:"probe",index:0,mapping:"standard",connected:true,axes:[],buttons:[]};
  const old=Object.getOwnPropertyDescriptor(globalThis,"navigator");
  Object.defineProperty(globalThis,"navigator",{configurable:true,value:{getGamepads:()=>[device]}});
  t.after(()=>old ? Object.defineProperty(globalThis,"navigator",old) : delete globalThis.navigator);
  const input=gamepadInput(sprites,{play(){}},bindings);
  function sample(axes=[],keys=[],lt=0,rt=0) {
    device.axes=axes;
    device.buttons=Array.from({length:17},(_,i)=>({pressed:keys.includes(i)}));
    device.buttons[6].value=lt;
    device.buttons[7].value=rt;
    input.poll();
    const result=[input.held,input.pending];
    input.pending=0;
    return result;
  }
  return {sample,device};
}

test("be.gamepad/1: all physical slots, combinations, unbound and fixed reset",t=>{
  const bindings=Array.from({length:18},(_,i)=>i+1);
  const {sample}=padFixture(t,bindings);
  for (const [i,button] of [14,15,12,13,0,1,2,3,4,5,6,7,10,11].entries()) {
    assert.deepEqual(sample([],[button],+(button===6),+(button===7)),[i+1,i+1]);
    sample();
  }
  for (const [i,value] of [1,2,3,4,15,16,17,18].entries()) {
    const axes=[0,0,0,0];
    axes[i>>1]=i%2?0.35:-0.35;
    assert.deepEqual(sample(axes),[value,value]);
    sample();
  }
  bindings.fill(0);
  const buttons=Array.from({length:17},(_,i)=>i);
  assert.deepEqual(sample([1,1,1,1],buttons,1,1),[0,128]);
  assert.deepEqual(sample([1,1,1,1],buttons,1,1),[0,0]);
});

test("be.gamepad/1: independent analog latches survive alias switches but not disconnect",t=>{
  const bindings=[1,2,4,8,0,16,0,0,0,0,16,32,0,0,1,2,16,32];
  const {sample,device}=padFixture(t,bindings,true);
  assert.deepEqual(sample([.35,0,.3,-.3],[1],.3),[2,18]);
  assert.deepEqual(sample([0,0,.3,-.3],[],.3),[0,0]);
  assert.deepEqual(sample([0,0,.35,0],[],.35,.35),[2,50]);
  assert.deepEqual(sample([0,0,.3,-.35],[],.3,.3),[2,0]);
  assert.deepEqual(sample([0,0,.25,-.3],[],.25,.25),[0,0]);
  assert.deepEqual(sample([0,0,0,-.25],[],.35,.35),[0,32]);
  device.connected=false;
  assert.deepEqual(sample(),[0,0]);
  device.connected=true;
  assert.deepEqual(sample([0,0,.3,-.3],[],.3,.3),[0,0]);
  assert.deepEqual(sample([0,0,-Infinity,NaN],[],1.1,-.8),[0,0]);
  assert.deepEqual(sample([],[1],.35,.35),[0,48]);
});

for (const sprites of [true,false]) test(`be.gamepad/1: ${sprites?"2D":"3D"} partial alias edges`,t=>{
  const bindings=[1,2,4,8,0,16,0,0,0,0,16,32,18,2,1,2,16,32];
  const {sample}=padFixture(t,bindings,sprites);
  const held=sprites?2:18;
  assert.deepEqual(sample([],[10]),[held,18]); // LS click means right + action.
  assert.deepEqual(sample([],[10,1,11]),[held,0]);
  assert.deepEqual(sample([],[1,11]),[held,0]); // Neither bit released.
  assert.deepEqual(sample([],[11]),[2,0]);
  assert.deepEqual(sample([],[10]),[held,16]); // Only action is new.
  assert.deepEqual(sample([],[10,8,9]),[held,128]);
  assert.deepEqual(sample([],[8,9]),[0,0]);
});
