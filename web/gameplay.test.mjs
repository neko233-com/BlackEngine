import test from "node:test";
import assert from "node:assert/strict";
import {createSettledPoseCache} from "./gameplay.mjs";

test("settled pose cache waits for equal zero-input ticked poses", () => {
  let calls=0;
  const cache=createSettledPoseCache(()=>{calls++;return {poses:[0,1,2],idleCacheSafe:true};});
  assert.deepEqual(cache.frame(0,0),[0,1,2]);
  assert.equal(calls,1);
  assert.deepEqual(cache.frame(1,0),[0,1,2]);
  assert.equal(calls,2);
  assert.deepEqual(cache.frame(1,0),[0,1,2]);
  assert.deepEqual(cache.frame(0,0),[0,1,2]);
  assert.equal(calls,2);
});

test("held input and pause bit wake Wang and clear the settled pose", () => {
  const calls=[];
  const cache=createSettledPoseCache((ticks,buttons)=>{
    calls.push({ticks,buttons});
    return {poses:[7,8],idleCacheSafe:true};
  });
  cache.frame(1,0);
  cache.frame(1,0);
  assert.equal(calls.length,2);
  cache.frame(0,2);
  assert.deepEqual(calls.at(-1),{ticks:0,buttons:2});
  cache.frame(0,0);
  assert.deepEqual(calls.at(-1),{ticks:0,buttons:0});
  cache.frame(1,0);
  assert.deepEqual(calls.at(-1),{ticks:1,buttons:0});
  cache.frame(1,0);
  const beforePause=calls.length;
  cache.frame(0,128);
  assert.equal(calls.length,beforePause+1);
  assert.deepEqual(calls.at(-1),{ticks:0,buttons:128});
  cache.frame(0,0);
  assert.equal(calls.length,beforePause+2);
});

test("pose changes postpone settlement until two adjacent outputs match", () => {
  const rows=[[0],[1],[1],[1]];
  let calls=0;
  const cache=createSettledPoseCache(()=>{calls++;return {poses:rows.shift(),idleCacheSafe:true};});
  assert.deepEqual(cache.frame(1,0),[0]);
  assert.deepEqual(cache.frame(1,0),[1]);
  assert.deepEqual(cache.frame(1,0),[1]);
  assert.equal(calls,3);
  assert.deepEqual(cache.frame(1,0),[1]);
  assert.equal(calls,3);
});

test("projects without an explicit idle-safe marker never skip Wang frames", () => {
  let calls=0;
  const cache=createSettledPoseCache(()=>{calls++;return {poses:[0,0],idleCacheSafe:false};});
  cache.frame(1,0);
  cache.frame(1,0);
  cache.frame(1,0);
  assert.equal(calls,3);
});

import {Logger} from "./logger.mjs";
import {forwardGameLogs} from "./gameplay.mjs";

test("the game log bridge filters independently and ignores replayed startup", () => {
  const log=[];
  Logger.observe((level,text)=>log.push([level,text]));
  try {
    assert.deepEqual(Logger.levels.map(Logger.enabled), [false,true,true,true]);
    assert.equal(Logger.setEnabled("trace",true),false);
    const frame=["[BE:info] start","BE-LOG-FRAME/1","[BE:debug] detail","[BE:warn] disk",
      "[BE:error] fault","BE-GAME/1 7 8", "[BE:trace] bad"];
    forwardGameLogs(frame,false);
    Logger.setEnabled("debug",true);
    Logger.setEnabled("warn",false);
    Logger.setEnabled("error",false);
    forwardGameLogs(frame,true);
    assert.deepEqual(log,[["info","start"],["warn","disk"],["error","fault"],["debug","detail"]]);
  } finally {
    Logger.observe(undefined);
    for (const level of Logger.levels) Logger.setEnabled(level,level!=="debug");
  }
});
