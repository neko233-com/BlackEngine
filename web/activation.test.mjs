import test from "node:test";
import assert from "node:assert/strict";
import {bundleActivation} from "./scene-updates.mjs";

function session(project=true) {
  let alive=true, ready=0;
  const events=[];
  const prepare=id=>()=>ok=>events.push([id,ok]);
  const host={
    applyColor:()=>events.push(["color",true]),
    prepareScene:prepare("scene"), prepareTexture:prepare("texture"),
    prepareAudio:prepare("audio"), prepareSettings:project?prepare("settings"):undefined,
    canActivate:()=>alive,
  };
  const stage=bundleActivation(project?{applicationId:"example.test.demo"}:{},host,()=>{ready++;});
  return {
    host,events,
    get ready() { return ready; },
    lose() { alive=false; },
    stage(reuse=false,quality) {
      return stage(2,{reuse,quality,texture:{pixels:new Uint8Array(4)}},undefined,true);
    },
  };
}

for (const [name,project,reuse,resources] of [
  ["settings",true,true,["settings"]],
  ["full",true,false,["settings","scene","texture","audio"]],
  ["scene only",false,false,["scene","texture","audio"]],
]) {
  test("device lost after preparation: "+name,async ()=>{
    const s=session(project);
    const publish=await s.stage(reuse);
    assert.equal(s.ready,0);
    assert.deepEqual(s.events,[]);
    s.lose();
    assert.throws(()=>publish(true),/cached but not activated/);
    assert.deepEqual(s.events,resources.map(id=>[id,false]));
    assert.equal(s.ready,1);
  });
}
test("device lost during upload rejects before cache publication",async ()=>{
  const s=session();
  const upload=s.stage(false);
  s.lose();
  await assert.rejects(upload,/renderer unavailable/);
  assert.deepEqual(s.events,[["settings",false],["scene",false],["texture",false],["audio",false]]);
  assert.equal(s.ready,0);
});
test("aborted commit discards staging exactly once",async ()=>{
  const s=session();
  const publish=await s.stage();
  publish(false);
  assert.throws(()=>publish(true),/already delivered/);
  assert.equal(s.ready,1);
  assert.deepEqual(s.events,[["settings",false],["scene",false],["texture",false],["audio",false]]);
});
test("quality joins a single synchronous activation after commit",async ()=>{
  const s=session();
  s.host.prepareQuality=(version,speed,particles,reuse,quality)=>{
    assert.equal(quality.tier,3);
    return accepted=>s.events.push(["quality",accepted]);
  };
  const publish=await s.stage(false,{tier:3});
  assert.deepEqual(s.events,[]);
  publish(true);
  assert.deepEqual(s.events,["settings","scene","texture","audio","quality","color"].map(key=>[key,true]));
});
