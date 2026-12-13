// Separate correctness gate. No clocks or performance claims from this replay.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {readFile} from "node:fs/promises";
import {basename,dirname,join,resolve} from "node:path";
import {fileURLToPath,pathToFileURL} from "node:url";

const dirs=process.argv.slice(2).map(dir=>resolve(dir));
assert.equal(dirs.length,2,"Pass two build/web/frames-... directories of trusted local builds");
assert.notEqual(dirs[0],dirs[1]);
for (const path of dirs) {
  assert.equal(dirname(path),fileURLToPath(new URL("../build/web",import.meta.url)));
  assert.match(basename(path),/^frames-[a-f0-9]{32}$/);
}

async function session(path,template) {
  const dir=join(path,"players",template);
  const {createGame}=await import(pathToFileURL(join(dir,"game.mjs")));
  const bytes=await readFile(join(dir,"gameplay.wasm"));
  const game=await createGame(bytes,template==="demo2d");
  return {game,pose:Buffer.alloc(68*4),batch:Buffer.alloc(8192*4)};
}
for (const template of ["demo2d","demo3d"]) {
  const hash=createHash("sha256"),sprites=template==="demo2d";
  const pair=await Promise.all(dirs.map(d=>session(d,template)));
  const [a,b]=pair;
  for (const x of pair) {
    x.out=new Float32Array(x.pose.buffer,x.pose.byteOffset,68);
    x.instances=new Float32Array(x.batch.buffer,x.batch.byteOffset,8192);
  }
  let pickups=0,batches=0,instanceCount=0,changed=0;
  try {
    for (let i=0;i<1800;i++) {
      const j=i%300;
      // The initial 24 rightward steps must put the 3D player in pickup range.
      const keys=j===299?128:j===24?(sprites?16:64):[2,8,1,4][Math.floor(j/24)%4];
      const ticks=j<25 || j===299 ? 1 : [0,1,1,2][j%4];
      const lastX=a.out[4];
      for (const x of pair) {
        if (j===0) x.game.speed(0);
        if (j===80) x.game.speed(2+(Math.floor(i/300)%3));
        x.game.frame(ticks,keys,x.out);
        if (sprites) x.count=x.game.batch(1920,1080,x.instances);
      }
      assert(a.pose.equals(b.pose),template+" pose differs at "+i);
      hash.update(a.pose);
      if (a.out[4]!==lastX) changed++;
      if (!sprites && j===24) {
        assert.equal(a.out[1],1);
        assert.equal(a.out[11],100);
        pickups++;
      }
      if (sprites) {
        assert.equal(a.count,b.count,"sprite count differs at "+i);
        const n=a.count*8*4;
        assert.equal(a.batch.compare(b.batch,0,n,0,n),0,"sprite bytes differ at "+i);
        hash.update(a.batch.subarray(0,n));
        batches++;
        instanceCount+=a.count;
      }
    }
    assert(changed>100);
    console.log("PASS",template,"1800 byte-identical poses",{changed,pickups,batches,instanceCount,sha256:hash.digest("hex")});
  } finally {for (const x of pair) x.game.close();}
}
