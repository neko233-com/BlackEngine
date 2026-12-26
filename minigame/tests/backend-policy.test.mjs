import test from "node:test";
import assert from "node:assert/strict";
import {createRequire} from "node:module";
const require = createRequire(import.meta.url);
const {selectBackend, probeWeChatHost} = require("../runtime/backend_policy.js");
import {resolveProfile} from "../settings.mjs";

const all = {metalBridge: true, metalDevice: true, webgpu: true, webgpuAdapter: true, webgl2: true};
const noMetal = {...all, metalBridge: false, metalDevice: false};
const onlyWebGL2 = {metalBridge: false, metalDevice: false, webgpu: false, webgpuAdapter: false, webgl2: true};

test("WeChat iOS prefers direct Metal and falls back to WebGPU", () => {
  const metal = selectBackend({platform: "wechat", os: "iOS", requested: "auto", capabilities: all});
  assert.deepEqual(metal, {platform: "wechat", os: "ios", requested: "auto", backend: "metal",
    chain: ["metal", "webgpu", "webgl2"], fallbackReason: "", directMetal: true});
  const fallback = selectBackend({platform: "wechat", os: "iOS", requested: "auto", capabilities: noMetal});
  assert.equal(fallback.backend, "webgpu");
  assert.equal(fallback.directMetal, false);
  assert.match(fallback.fallbackReason, /native Metal bridge unavailable/);
  const strict = selectBackend({platform: "wechat", os: "iOS", requested: "metal", capabilities: noMetal});
  assert.equal(strict.backend, "webgpu");
  assert.deepEqual(strict.chain, ["metal", "webgpu"]);
  const legacy = selectBackend({platform: "wechat", os: "iOS", requested: "auto", capabilities: onlyWebGL2});
  assert.equal(legacy.backend, "webgl2");
  assert.match(legacy.fallbackReason, /Metal.*WebGPU/);
});

test("WeChat Android prefers WebGPU; Douyin requires WebGPU", () => {
  const android = selectBackend({platform: "wechat", os: "Android", requested: "auto", capabilities: all});
  assert.equal(android.backend, "webgpu");
  assert.equal(android.directMetal, false);
  const douyin = selectBackend({platform: "douyin", os: "Android", requested: "webgpu", capabilities: all});
  assert.deepEqual(douyin.chain, ["webgpu"]);
  assert.throws(() => selectBackend({platform: "douyin", os: "Android", requested: "webgpu", capabilities: onlyWebGL2}), /requires WebGPU/);
  assert.throws(() => selectBackend({platform: "wechat", os: "Android", requested: "metal", capabilities: all}), /only available on WeChat iOS/);
  assert.throws(() => selectBackend({platform: "wechat", os: "iOS", requested: "webgpu", capabilities: onlyWebGL2}), /No usable graphics backend/);
  assert.throws(() => selectBackend({platform: "unknown", os: "iOS", requested: "auto", capabilities: all}), /Unknown mini-game platform/);
  assert.throws(() => selectBackend({platform: "wechat", os: "iOS", requested: "vulkan", capabilities: all}), /Unsupported/);
});

test("WeChat DevTools simulator falls back from metal package to WebGL2, Android rejects metal", () => {
  const sim = selectBackend({platform:'wechat', os:'devtools', requested:'metal',
    capabilities:{metalBridge:false, metalDevice:false, webgpu:false, webgpuAdapter:false, webgl2:true}});
  assert.equal(sim.backend, 'webgl2');
  assert.match(sim.fallbackReason, /requires WeChat iOS/);
  assert.throws(() => selectBackend({platform:'wechat', os:'android', requested:'metal',
    capabilities:{webgpu:true, webgpuAdapter:true, webgl2:true}}), /only available on WeChat iOS/);
});

test("host probe reports native Metal bridge only when exposed", () => {
  assert.equal(probeWeChatHost({getMetalContext(){}}).metalBridge, true);
  assert.equal(probeWeChatHost({getGPU(){}}).webgpu, true);
  assert.equal(probeWeChatHost({}).metalBridge, false);
});


test("mini-game settings accept WeChat metal and keep Douyin WebGPU-only", () => {
  const wechat = resolveProfile(JSON.stringify({wechat: {backend: "metal"}}), "wechat", {title: "BE", width: 1280, height: 720});
  assert.equal(wechat.backend, "metal");
  assert.throws(() => resolveProfile(JSON.stringify({douyin: {backend: "metal"}}), "douyin", {title: "BE", width: 1280, height: 720}), /requires WebGPU|Unsupported|Invalid/);
});
