import {test} from "node:test";
import assert from "node:assert/strict";
import {keyboardInput} from "./game.mjs";

const codes=(
  "KeyA KeyB KeyC KeyD KeyE KeyF KeyG KeyH KeyI KeyJ KeyK KeyL KeyM KeyN KeyO KeyP KeyQ "+
  "KeyS KeyT KeyU KeyV KeyW KeyX KeyY KeyZ Digit0 Digit1 Digit2 Digit3 Digit4 Digit5 Digit6 Digit7 Digit8 Digit9 "+
  "Numpad0 Numpad1 Numpad2 Numpad3 Numpad4 Numpad5 Numpad6 Numpad7 Numpad8 Numpad9 "+
  "ArrowLeft ArrowRight ArrowUp ArrowDown Space").split(" ");
const audio={play(){}};

for (const sprites of [true,false]) {
  const mode=sprites?"2D":"3D";
  const defaults={KeyA:1,KeyD:2,KeyW:4,KeyS:8,ArrowLeft:1,ArrowRight:2,ArrowUp:4,ArrowDown:8,
    ...(sprites ? {Digit1:16,Digit2:32,Digit3:64,Numpad1:16,Numpad2:32,Numpad3:64} :
      {KeyQ:16,KeyE:32,Space:64})};
  test(mode+": all 50 slots, defaults, unbinding and reserved R",()=>{
    assert.equal(codes.length,50);
    for (const bindings of [null,codes.map((_,i)=>i+1),codes.map(()=>0)]) {
      const input=keyboardInput(sprites,audio,bindings);
      for (const [i,code] of codes.entries()) {
        const mask=bindings ? bindings[i] : defaults[code]??0;
        assert.equal(input.press(code),!!mask,code);
        assert.deepEqual([input.held,input.pending],[mask & (sprites ? 15 : 127),mask],code);
        input.release(code);
        assert.deepEqual([input.held,input.pending],[0,mask],code);
        input.pending=0;
      }
      assert.equal(input.press("Enter"),false);
      input.press("KeyR");
      assert.deepEqual([input.held,input.pending],[0,128]);
      input.pending=0;
      input.press("KeyR",true);
      input.press("KeyR");
      assert.equal(input.pending,0);
    }
  });
  test(mode+": overlapping masks, alias edges, blur and action cues",()=>{
    const cues=[];
    const map={...defaults,KeyA:0,KeyJ:1,KeyK:18,KeyX:16,KeyZ:66,KeyC:64};
    const input=keyboardInput(sprites,{play:id=>cues.push(id)},codes.map(code=>map[code]??0));
    assert.match(input.guide,/J\/← 左移/);
    assert.match(input.guide,sprites ? /K 右移\+选项1/ : /K 右移\+左转/);
    function expect(held,pending) {
      assert.deepEqual([input.held,input.pending],[held,pending]);
      input.pending=0;
    }
    input.press("KeyK");
    expect(sprites?2:18,18);
    input.press("KeyX");
    input.press("KeyD");
    input.release("KeyK");
    expect(sprites?2:18,0);
    input.release("KeyX");
    input.press("KeyK");
    expect(sprites?2:18,16);
    input.release("KeyK");
    input.press("KeyZ");
    input.press("KeyC");
    input.release("KeyZ");
    expect(sprites?2:66,64);
    input.press("KeyR");
    input.clear();
    input.press("KeyD",true);
    expect(0,0);
    assert.deepEqual(cues,sprites?[1,1,1,2]:[1,2]);
  });
}
