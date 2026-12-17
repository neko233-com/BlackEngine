import {test} from "node:test";
import assert from "node:assert/strict";
import {browserGraphics} from "./graphics.mjs";
test("forced GL skips probing, auto handles no adapter or refused device",async()=>{
  const canvas = {};
  const gpu = {async requestAdapter(){throw Error("disabled");}};
  assert.equal((await browserGraphics(canvas,gpu,"webgl2")).reason,undefined);
  for (const adapter of [null,{async requestDevice(){throw Error("device");}}]) {
    const api = {async requestAdapter(){return adapter;}};
    assert.equal((await browserGraphics(canvas,api)).backend,"webgl2");
    await assert.rejects(browserGraphics(canvas,api,"webgpu"));
  }
  await assert.rejects(browserGraphics(canvas,gpu,"invalid"));
});
test("release failed GPU context and bind GL to a fresh canvas",async()=>{
  const calls=[], fresh={};
  const context={configure(){throw Error("configure");},unconfigure(){calls.push("release");}};
  const canvas={getContext(){return context;},cloneNode(){return fresh;},replaceWith(c){assert.equal(c,fresh);calls.push("replace");}};
  const gpu={async requestAdapter(){return {async requestDevice(){return {destroy(){calls.push("destroy");}};}};},getPreferredCanvasFormat(){return "rgba8unorm";}};
  assert.deepEqual(await browserGraphics(canvas,gpu),{backend:"webgl2",canvas:fresh,reason:"configure"});
  assert.deepEqual(calls,["release","destroy","replace"]);
});
