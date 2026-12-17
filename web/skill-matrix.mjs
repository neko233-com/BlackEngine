// node web/skill-matrix.mjs <build/web/skill-...> <cases.bin> <web.bin>
// One release WASM session, no browser, no JS simulation. game.mjs checks
// BEGameCreate, BEGameSpeed and BEGameFrame and refreshes HEAPF32 after growth.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {lstat,readFile,writeFile} from "node:fs/promises";
import {basename,dirname,join,resolve} from "node:path";
import {fileURLToPath,pathToFileURL} from "node:url";

const [build,input,output]=process.argv.slice(2);
assert(build && input && output,"Expected a skill build, input matrix and new output path");
const root=resolve(build),dir=join(root,"player");
assert.equal(dirname(root),fileURLToPath(new URL("../build/web",import.meta.url)));
assert.match(basename(root),/^skill-[a-f0-9]{32}$/);
assert((await lstat(root)).isDirectory() && (await lstat(dir)).isDirectory());
const wasm=await readFile(join(dir,"gameplay.wasm"));
const html=await readFile(join(dir,"index.html"),"utf8");
const hash=createHash("sha256").update(wasm).digest("hex");
assert.equal(html.match(/<canvas [^>]* data-game="([^"]+)"/)?.[1],hash);
const cases=await readFile(input);
assert(cases.length && cases.length%4===0,"Expected u8 speed, hold ticks, held mask and release mask");
const count=cases.length/4,results=Buffer.alloc(count*3*12*4);
const {createGame}=await import(pathToFileURL(join(dir,"game.mjs")));
const game=await createGame(wasm,false),pose=new Float32Array(68);
let offset=0,index=0;
function record(ticks,mask) {
  game.frame(ticks,mask,pose);
  for (let j=0;j<12;j++) offset=results.writeFloatLE(pose[j],offset);
}
console.log("WASM skill matrix:",count,"cases, gameplay.wasm SHA256",hash);
try {
  for (;index<count;index++) {
    const i=index*4;
    const speed=cases[i],hold=cases[i+1],held=cases[i+2],release=cases[i+3];
    assert(speed>=1 && speed<=4 && hold>=1 && hold<=8 && held<64 && release<64,"Invalid matrix row");
    game.speed(speed);
    game.frame(1,128,pose);
    record(hold,held+64);
    record(1,release);
    record(1,64);
    if ((index+1)%16384===0) console.log("WASM rows:",index+1,"/",count);
  }
} catch (cause) {
  throw new Error("WASM matrix row "+index+" (zero-based)",{cause});
} finally {
  game.close();
}
assert.equal(offset,results.length);
await writeFile(output,results,{flag:"wx"});
console.log("WASM skill poses:",count,"rows,",offset,"bytes,",output);
