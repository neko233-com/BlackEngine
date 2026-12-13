import assert from "node:assert/strict";
import test from "node:test";
import {generateKeyPairSync,sign} from "node:crypto";
import {authenticate,importKey,updateConfig} from "./updates.mjs";

const valid = {game:"1".repeat(64), applicationId:"com.example.garden", appVersion:"1.0.0", appBuild:"1",updateProtocol:"BEP1"};
const feed = {url:"https://example.org/",bundle:true,applicationId:"com.foreign.game"};

test("all five signature inputs bind the local app, never the wire data or title",async()=>{
  const {publicKey,privateKey}=generateKeyPairSync("ec",{namedCurve:"P-256"});
  const key=await importKey(publicKey.export({type:"spki",format:"der"}).toString("base64"));
  const hash="f".repeat(64),version=2147483647;
  for (const kind of ["BE1","BE2","BE3","BE4","BE5"]) {
    const text=kind+":"+version+":"+hash;
    const signed=prefix=>text+":"+sign("sha256",Buffer.from(prefix+text,"ascii"),
      {key:privateKey,dsaEncoding:"ieee-p1363"}).toString("base64");
    const project=signed("BEP1:"+valid.applicationId+":");
    const unscoped=signed("");
    assert.deepEqual(await authenticate(key,project,kind,valid.applicationId),{hash,version});
    assert.deepEqual(await authenticate(key,unscoped,kind),{hash,version});
    await assert.rejects(authenticate(key,project,kind),/signature/);
    await assert.rejects(authenticate(key,unscoped,kind,valid.applicationId),/signature/);
    await assert.rejects(authenticate(key,project,kind,feed.applicationId),/signature/);
    await assert.rejects(authenticate(key,project+"\n",kind,valid.applicationId),/manifest/);
    await assert.rejects(authenticate(key,signed("BEP1:"+valid.applicationId+":1.0.0:"),kind,valid.applicationId),/signature/);
  }
});

test("packaged app controls the namespace; releases share a cache",()=>{
  assert.equal(updateConfig({},feed).applicationId,undefined);
  assert.equal(updateConfig(valid,null),null);
  const config=updateConfig(valid,feed);
  assert.equal(config.applicationId,valid.applicationId);
  assert.equal(feed.applicationId,"com.foreign.game");
  assert.deepEqual(config,updateConfig({...valid,appVersion:"255.255.65535",appBuild:"9999"},feed));
  assert.notDeepEqual(config,updateConfig({...valid,applicationId:"com.example.other"},feed));
});

test("missing or malformed metadata never falls through to a sample cache",()=>{
  const invalid=data=>assert.throws(()=>updateConfig({...valid,...data},null),/invalid packaged project identity/);
  for (const key of Object.keys(valid)) invalid({[key]:undefined});
  invalid({updateProtocol:"BEP2"});
  for (const applicationId of ["","a.b","CON.b.c","con.b.c","a.2.c","a.-.b","a.b.c\n","android.b.c",
    "com.neko233.blackengine.game","com.neko233.blackengine.player","a.b."+"c".repeat(33),"a.".repeat(48)+"c"])
    invalid({applicationId});
  for (const appVersion of ["","0.1.2","01.2.3","1.2","1.02.3","1.1.00","256.1.1","1.256.1","1.1.65536"])
    invalid({appVersion});
  for (const appBuild of ["","0","-1","10000","2.0","01"]) invalid({appBuild});
});
