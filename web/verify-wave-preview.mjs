// Optional local check. A muted headless browser exercises Web Audio and
// reports the actual AudioBuffer handed to start(), without recording sound.
import assert from "node:assert/strict";
import {createRequire} from "node:module";
import {readFile} from "node:fs/promises";
import {pathToFileURL} from "node:url";
import {join,dirname} from "node:path";
const {chromium}=createRequire(import.meta.url)("playwright-core");
const [image,wav,executablePath]=process.argv.slice(2);
const browser=await chromium.launch({headless:true,executablePath:executablePath||undefined,args:["--mute-audio"]});
try {
  const page=await browser.newPage({viewport:{width:1500,height:940}});
  const exceptions=[];
  page.on("pageerror",e=>exceptions.push(e.message));
  page.setDefaultTimeout(6000);
  await page.addInitScript(()=>{
    const start=AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start=function(...args){
      const clip=this.buffer;
      window.observedAudioStart={frames:clip.length,channels:clip.numberOfChannels,rate:clip.sampleRate,
        sample:clip.getChannelData(0)[20]};
      return start.apply(this,args);
    };
  });
  await page.goto(pathToFileURL(join(dirname(image),"index.html")).href);
  await page.waitForFunction(()=>document.querySelector("#picture img")?.naturalWidth===960);
  const listen=page.locator("#listen"),pick=page.locator("#sourceFile");
  assert(await listen.isDisabled());
  const bytes=await readFile(wav);
  const corrupted=Buffer.from(bytes);
  corrupted[100]^=1;
  await pick.setInputFiles({name:"other.wav",mimeType:"audio/wav",buffer:corrupted});
  await page.waitForFunction(()=>document.querySelector("#sourceInfo").textContent.includes("不匹配"));
  assert(await listen.isDisabled());
  await pick.setInputFiles(wav);
  await page.waitForFunction(()=>!document.querySelector("#listen").disabled);
  assert.equal(await page.evaluate(()=>window.observedAudioStart),undefined);
  await listen.click();
  await page.waitForFunction(()=>window.observedAudioStart?.frames===48000);
  await page.keyboard.press("End");
  assert.equal(await listen.textContent(),"试听选段");
  await page.waitForFunction(()=>document.querySelector("#file").textContent==="frame-1.png");
  await listen.click();
  await page.waitForFunction(()=>window.observedAudioStart?.frames===4800);
  const actual=await page.evaluate(()=>window.observedAudioStart);
  const channels=bytes.readUInt16LE(22);
  assert.deepEqual(actual,{frames:4800,rate:48000,channels,sample:bytes.readInt16LE(44+2*channels*12020)/32768});
  await page.waitForFunction(()=>document.querySelector("#listen").textContent==="试听选段");
  assert.deepEqual(exceptions,[]);
  console.log(JSON.stringify(actual));
} finally {await browser.close();}
