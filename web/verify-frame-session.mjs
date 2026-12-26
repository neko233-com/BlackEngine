import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {createGame} from "./game.mjs";

const path=process.argv[2];
assert(path,"pass the compiled gameplay.wasm path");
const bytes=new Uint8Array(await readFile(path));
const game=await createGame(bytes,false);
const pose=new Float32Array(68);
try {
  game.frame(0,0,pose);
  const initial=pose[1];
  for(let tick=0;tick<120;tick++) game.frame(1,2,pose);
  assert(Math.abs(pose[1]-initial-2)<1e-5,"loaded Wang VM did not retain its project session");
  const start=process.hrtime.bigint();
  for(let tick=0;tick<1000;tick++) game.frame(1,2,pose);
  const elapsedMs=Number(process.hrtime.bigint()-start)/1e6;
  assert(pose[1]>18,"continued held input did not reach the expected state");
  console.log(JSON.stringify({ok:true,abi:"wang-wasm/2",frames:1120,x:pose[1],benchFrames:1000,
    elapsedMs,msPerFrame:elapsedMs/1000}));
} finally {
  game.close();
}
