// Local browser integration test. Never remove the fake-device and mute gates.
"use strict";
const assert = require("node:assert/strict");
const {readFile} = require("node:fs/promises");
const http = require("node:http");
const path = require("node:path");

const requiredFlags = [
  "--enable-automation",
  "--use-fake-device-for-media-stream",
  "--use-fake-ui-for-media-stream",
  "--mute-audio",
];

async function serve() {
  const root = path.resolve(__dirname, "../web");
  const routes = new Map([
    ["/", ["text/html", '<!doctype html><meta charset="utf-8"><link rel="icon" href="data:,"><title>Duplex test</title><button id="enable">Enable</button><button id="capture">Open fake input</button>']],
    ["/duplex.mjs", ["text/javascript", await readFile(path.join(root, "duplex.mjs"))]],
    ["/audio.mjs", ["text/javascript", await readFile(path.join(root, "audio.mjs"))]],
  ]);
  const server = http.createServer((request, response) => {
    const asset = routes.get(request.url);
    if (request.method !== "GET" || !asset || request.headers.host !== "127.0.0.1:" + server.address().port) {
      response.writeHead(404).end();
      return;
    }
    response.writeHead(200, {
      "Content-Type":asset[0] + "; charset=utf-8",
      "Cache-Control":"no-store",
      "X-Content-Type-Options":"nosniff",
      "Permissions-Policy":"microphone=(self), camera=(), display-capture=()",
      "Content-Security-Policy":"default-src 'none'; script-src 'self'; worker-src 'self'; connect-src 'self'; img-src data:; frame-ancestors 'none'; base-uri 'none'",
    });
    response.end(asset[1]);
  });
  await new Promise((resolve,reject) => {
    server.once("error",reject);
    server.listen(0,"127.0.0.1",resolve);
  });
  return server;
}

// Executed on a fresh navigation, outside page.evaluate's artificial user
// activation. All samples and media handles stay inside the isolated page.
function installProbe() {
  document.addEventListener("DOMContentLoaded", async () => {
    const state = window.probe = {phase:"starting", error:"", requests:0, ended:[]};
    const fail = error => { state.error = String(error.stack || error); };
    try {
      if (!window.isSecureContext || !navigator.mediaDevices) throw Error("Secure media context unavailable");
      const {createDuplex} = await import(location.origin + "/duplex.mjs");
      let ctx, reader, raw, device, input;
      const media = navigator.mediaDevices;
      const original = media.getUserMedia.bind(media);
      // Observe real APIs without fabricating an AudioContext, a worklet,
      // media tracks, or PCM. Block any unexpected route to a capture device.
      media.getUserMedia = async options => {
        if (!device || options.video !== false || options.audio?.deviceId?.exact !== device.deviceId ||
            !navigator.userActivation.isActive || !/^Fake .*Audio Input/i.test(device.label))
          throw Error("Refusing any capture other than the selected fake microphone");
        state.requests++;
        raw = await original(options);
        return raw;
      };
      window.AudioContext = new Proxy(AudioContext, {
        construct(type,args) { ctx = new type(...args);return ctx; },
      });
      window.AudioWorkletNode = new Proxy(AudioWorkletNode, {
        construct(type,args) {
          if (args[2]?.numberOfOutputs !== 0) throw Error("Capture must not produce speaker output");
          reader = new type(...args);
          return reader;
        },
      });
      const host = createDuplex({onInputEnd:(id,reason)=>state.ended.push([id,reason])});
      window.disposeDuplex = () => host.close();
      for (const request of [()=>host.enable(), ()=>host.openInput("untrusted")]) {
        try { await request();throw Error("Untrusted request unexpectedly succeeded"); }
        catch (error) { if (error.name !== "NotAllowedError") throw error; }
      }
      if (ctx || state.requests || host.enabled) throw Error("A device opened before user interaction");
      document.querySelector("#enable").onclick = async event => {
        try {
          if (!event.isTrusted) throw Error("Untrusted enable event");
          await host.enable();
          host.setMuted("master",true);
          if (ctx.sampleRate !== 48000 || ctx.state !== "running") throw Error("48 kHz context unavailable");
          const devices = await host.devices();
          device = devices.find(item => item.deviceId && item.deviceId !== "default" &&
            item.deviceId !== "communications" && /^Fake .*Audio Input/i.test(item.label));
          if (!device) throw Error("No explicitly labelled fake microphone. Capture refused.");
          if (state.requests !== 0) throw Error("Enumeration unexpectedly opened capture");
          state.phase = "enabled";
        } catch (error) { fail(error); }
      };
      document.querySelector("#capture").onclick = async event => {
        try {
          if (!event.isTrusted) throw Error("Untrusted capture event");
          input = await host.openInput("fake",device.deviceId,{pcm:true});
          const track = raw.getAudioTracks()[0], output = input.stream.getAudioTracks()[0];
          if (!reader || reader.context !== ctx || !/^Fake .*Audio Input/i.test(track.label) ||
              track.readyState !== "live" || output.readyState !== "live" || host.inputs !== 1)
            throw Error("Real capture graph was not initialized");
          let samples = 0, dropped = 0;
          const deadline = performance.now() + 6000;
          while (samples < 1920 && performance.now() < deadline) {
            await new Promise(resolve=>setTimeout(resolve,40));
            const frame = await input.readPCM(960);
            if (!(frame.pcm instanceof Float32Array) || frame.pcm.length > 960 ||
                !frame.pcm.every(Number.isFinite)) throw Error("Invalid PCM samples");
            samples += frame.pcm.length;
            dropped += frame.dropped;
          }
          if (samples < 1920) throw Error("The real AudioWorklet returned too few samples");
          input.setMuted(true);
          if (track.enabled || (await input.readPCM()).pcm.length) throw Error("Mute failed");
          input.setMuted(false);
          if (!track.enabled) throw Error("Unmute failed");
          if (!host.closeInput("fake") || input.close() || host.inputs !== 0 ||
              track.readyState !== "ended" || output.readyState !== "ended")
            throw Error("Capture tracks were not released exactly once");
          try { await input.readPCM();throw Error("Closed input remained readable"); }
          catch (error) { if (error.name !== "AbortError") throw error; }
          await host.close();
          await host.close();
          if (ctx.state !== "closed" || host.enabled || host.voices || host.inputs)
            throw Error("AudioContext was not released");
          state.samples = samples;
          state.dropped = dropped;
          state.rate = ctx.sampleRate;
          state.phase = "closed";
        } catch (error) { fail(error); }
      };
      state.phase = "ready";
    } catch (error) { fail(error); }
    finally { console.info("duplex-initial-check-finished"); }
  },{once:true});
}

async function main() {
  const location = process.argv[2] || process.env.BE_PLAYWRIGHT_CORE;
  if (!location || !path.isAbsolute(location)) throw Error("Pass an absolute playwright-core path as argument 1 or BE_PLAYWRIGHT_CORE");
  const {chromium} = require(location);
  const server = await serve();
  const origin = "http://127.0.0.1:" + server.address().port;
  let browser, page;
  try {
    browser = await chromium.launch({
      channel:"msedge", headless:true, timeout:15000,
      args:[...requiredFlags,"--disable-background-networking","--disable-sync","--disable-extensions","--disable-component-update"],
    });
    // Verify the launched process itself before granting any permissions.
    const cdp = await browser.newBrowserCDPSession();
    const flags = (await cdp.send("Browser.getBrowserCommandLine")).arguments;
    await cdp.detach();
    for (const flag of requiredFlags) assert(flags.includes(flag),"Missing mandatory Edge flag " + flag);
    assert(!flags.some(flag=>flag.startsWith("--use-file-for-fake-audio-capture")),"File input is not allowed");
    const context = await browser.newContext({serviceWorkers:"block"});
    await context.grantPermissions(["microphone"],{origin});
    await context.route("**/*",route=>{
      const url = new URL(route.request().url());
      return url.origin === origin ? route.continue() : route.abort();
    });
    page = await context.newPage();
    page.setDefaultTimeout(12000);
    const errors = [];
    page.on("pageerror",error=>errors.push(error.message));
    await page.addInitScript(installProbe);
    // Do not inject Playwright polling while checking transient activation.
    // CDP evaluations may themselves be treated as a browser user gesture.
    await Promise.all([
      page.waitForEvent("console",{predicate:message=>message.text()==="duplex-initial-check-finished"}),
      page.goto(origin + "/"),
    ]);
    async function phase(expected) {
      await page.waitForFunction(want=>window.probe?.phase === want || window.probe?.error,expected);
      const state = await page.evaluate(()=>window.probe);
      if (state.error) throw Error(state.error);
      return state;
    }
    await phase("ready");
    await page.locator("#enable").click();
    await phase("enabled");
    await page.locator("#capture").click();
    const result = await phase("closed");
    assert.equal(result.requests,1);
    assert.deepEqual(result.ended,[["fake","closed"]]);
    assert.deepEqual(errors,[]);
    console.log("Duplex Edge PASS: isolated fake input, gestures, real AudioWorklet,",
      result.samples,"samples at",result.rate,"Hz, dropped",result.dropped,"and clean shutdown");
  } finally {
    try {
      if (page && !page.isClosed()) await page.evaluate(()=>window.disposeDuplex?.()).catch(()=>{});
    } finally {
      try { await browser?.close(); }
      finally {
        server.closeAllConnections();
        await new Promise(resolve=>server.close(resolve));
      }
    }
  }
}
main().catch(error=>{console.error(error);process.exitCode=1;});
