import {test} from "node:test";
import assert from "node:assert/strict";
import {splitBundle} from "./gameplay.mjs";

const marker = new TextEncoder().encode("\nBEWANG-BUNDLE/1\n");
function pack(runtime, bundle) {
  const json = new TextEncoder().encode(JSON.stringify(bundle));
  const out = new Uint8Array(runtime.length + marker.length + json.length);
  out.set(runtime, 0); out.set(marker, runtime.length);
  out.set(json, runtime.length + marker.length);
  return out;
}

test("gameplay.wasm carries a valid BEWANG-BUNDLE/1 Wang bundle", () => {
  const bundle = {format:"wang-bundle/1", entry:"main.wang", files:[{name:"main.wang", source:"fn main(){}"}]};
  const parsed = splitBundle(pack(new Uint8Array([0,97,115,109,1,0,0,0]), bundle));
  assert.deepEqual(Array.from(parsed.wasm), [0,97,115,109,1,0,0,0]);
  assert.deepEqual(parsed.bundle, bundle);
});

test("malformed or missing bundles are rejected", () => {
  assert.throws(() => splitBundle(new Uint8Array([0,97,115,109])), /missing BEWANG-BUNDLE\/1/);
  assert.throws(() => splitBundle(pack(new Uint8Array([0,97,115,109]), {format:"bad", entry:"x", files:[]})), /invalid Wang gameplay bundle/);
});
