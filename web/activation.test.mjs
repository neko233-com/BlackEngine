import test from "node:test";
import assert from "node:assert/strict";
import {watchUpdates} from "./updates.mjs";

// Mirror the BE4 worker's prepare -> IDB -> activate handshake. Keep both
// the boolean ACKs and the actual decisions seen by every staged resource.
function session(t,project=true) {
  let worker,alive=true,closed=0;
  class Worker extends EventTarget {
    constructor() { super();worker=this; }
    postMessage() {}
    terminate() { this.terminated=true; }
  }
  for (const [name,value] of Object.entries({Worker,document:{hidden:false},setInterval(){}})) {
    const old=Object.getOwnPropertyDescriptor(globalThis,name);
    Object.defineProperty(globalThis,name,{configurable:true,value});
    t.after(()=>old ? Object.defineProperty(globalThis,name,old) : delete globalThis[name]);
  }
  t.mock.method(console,"warn",()=>{});
  t.mock.method(console,"error",()=>{});
  const events=[],acks=[];
  const prepare=id=>()=>ok=>events.push([id,ok]);
  const config=project?{bundle:true,applicationId:"example.test.demo"}:{bundle:true};
  const ready=watchUpdates(config,()=>events.push(["color",true]),prepare("scene"),prepare("texture"),
                           prepare("audio"),project?prepare("settings"):undefined,()=>alive);
  const port={postMessage:value=>acks.push(value),close:()=>closed++};
  return {
    ready,worker,events,acks,
    get closed() { return closed; },
    lose() { alive=false; },
    stage(reuse) {
      return worker.onmessage({data:{kind:"BE4",version:2,values:{reuse},cold:true},ports:[port]});
    },
    publish() { port.onmessage({data:true}); },
  };
}

for (const [name,project,reuse,resources] of [
  ["settings",true,true,["settings"]],
  ["full",true,false,["settings","scene","texture","audio"]],
  ["scene only",false,false,["scene","texture","audio"]],
]) {
  test("device lost after prepare ACK: "+name,async t=>{
    const s=session(t,project);
    await s.stage(reuse);
    s.lose();
    s.publish();
    await s.ready;
    assert.deepEqual(s.acks,[true,false]);
    assert.deepEqual(s.events,resources.map(id=>[id,false]));
    assert.equal(s.closed,1);
  });
}
test("device lost during upload rejects before cache publication",async t=>{
  const s=session(t);
  const upload=s.stage(false);
  s.lose();
  await upload;
  assert.deepEqual(s.acks,[false]);
  assert.deepEqual(s.events,[["settings",false],["scene",false],["texture",false],["audio",false]]);
  // The worker reports no usable cold cache after prepare rejection.
  await s.worker.onmessage({data:{noCache:true},ports:[]});
  await s.ready;
});
test("worker failure with unknown cache status discards staging exactly once",async t=>{
  const s=session(t);
  await s.stage(false);
  s.worker.dispatchEvent(new Event("error"));
  s.worker.dispatchEvent(new Event("messageerror"));
  await s.ready;
  assert(s.worker.terminated);
  assert.equal(s.closed,1);
  assert.deepEqual(s.acks,[true]);
  assert.deepEqual(s.events,[["settings",false],["scene",false],["texture",false],["audio",false]]);
});
