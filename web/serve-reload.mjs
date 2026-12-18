// Foreground-only static site. No list, project mount, upload or reload API.
// The user explicitly selects a local binary in the development page.
import {createServer} from "node:http";
import {lstat,readFile} from "node:fs/promises";
import {fileURLToPath,pathToFileURL} from "node:url";
import {join} from "node:path";

const types={html:"text/html; charset=utf-8",mjs:"text/javascript",wasm:"application/wasm",png:"image/png",json:"application/json",wgsl:"text/plain"};
const files=new Set(["index.html","app-icon.png","player.mjs","game.mjs","game-host.mjs","gameplay.wasm","gameplay.mjs",
  "updates.json","base.bemesh","base.beaudio","base.betex","geometry.mjs","behavior.mjs","audio.mjs","updates.mjs","asset_cache.mjs","texture_runtime.mjs","bundle.mjs","assetbundle.mjs","graphics.mjs","webgl2.mjs","player.wgsl","sprites.wgsl","particles.mjs","post.mjs"]);

export async function serve(profile) {
  if (typeof profile!=="string" || !/^[a-z0-9][a-z0-9-]{0,47}$/.test(profile)) throw Error("Specify a local profile ID");
  let site=fileURLToPath(new URL("../",import.meta.url));
  for (const part of ["build","web","dev-"+profile,"site"]) {
    site=join(site,part);
    if (!(await lstat(site)).isDirectory()) throw Error("Missing or linked local profile");
  }
  if (!(await lstat(join(site,"game-host.mjs"))).isFile()) throw Error("Expected a local preview");
  const server=createServer(async(req,res)=>{
    const name=req.url==="/" ? "index.html" : req.url.slice(1);
    if (req.method!=="GET" || req.headers.host!=="127.0.0.1:"+server.address().port ||
        !req.url.startsWith("/") || !files.has(name)) return res.writeHead(404).end();
    try {
      const file=join(site,name);
      const stat=await lstat(file);
      if (!stat.isFile() || stat.size>32*1024*1024) return res.writeHead(404).end();
      const data=await readFile(file);
      res.writeHead(200,{
        "Content-Type":types[name.split(".").pop()]??"application/octet-stream",
        "Cache-Control":"no-store","X-Content-Type-Options":"nosniff",
        "Cross-Origin-Resource-Policy":"same-origin",
        "Content-Security-Policy":"default-src 'none'; frame-ancestors 'none'; base-uri 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self'",
      }).end(data);
    } catch { res.writeHead(404).end(); }
  });
  await new Promise((resolve,reject)=>server.once("error",reject).listen(0,"127.0.0.1",resolve));
  return {server,url:"http://127.0.0.1:"+server.address().port+"/"};
}
if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  const {url}=await serve(process.argv[2]);
  console.log("Local trusted Wang preview only, Ctrl+C to stop:",url);
}
