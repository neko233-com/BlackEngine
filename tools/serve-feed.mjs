// Loopback only. Never expose a directory listing, symlink, hardlink or signing material.
import http from 'node:http';
import https from 'node:https';
import { lstat, open, realpath } from 'node:fs/promises';
import { readFileSync } from 'node:fs';
import { resolve, join } from 'node:path';
import { pipeline } from 'node:stream/promises';

const [root, port, owner, cert, key] = process.argv.slice(2);
const base = resolve(root);
const physical = await realpath(base);
if (physical.toLowerCase() !== base.toLowerCase()) throw Error('Linked feed directory');
const publicName = /^\/(?:(?:bundle|manifest|texture|scene|audio)\.txt|[0-9a-f]{64}\.(?:becat|bechunk|bemesh|betex|beaudio|rgb))$/;
const server = cert ? https.createServer({cert:readFileSync(cert), key:readFileSync(key)}) : http.createServer();
server.maxConnections = 32;
server.keepAliveTimeout = 3000;
server.setTimeout(15000, socket => socket.destroy());
server.on('request', async (req,res) => {
  if (req.method !== 'GET') return res.writeHead(405).end();
  if (!publicName.test(req.url)) return res.writeHead(404).end();
  let file;
  try {
    const name = join(base, req.url.slice(1));
    const item = await lstat(name,{bigint:true});
    if (!item.isFile() || item.nlink !== 1n || item.size > 33554432n ||
        await realpath(base) !== physical) throw Error();
    file = await open(name,'r');
    const stat = await file.stat({bigint:true});
    if (stat.dev !== item.dev || stat.ino !== item.ino || stat.nlink !== 1n ||
        stat.size !== item.size || !stat.isFile()) throw Error();
    res.writeHead(200,{'Cache-Control':'no-store','Content-Type':'application/octet-stream',
      'X-Content-Type-Options':'nosniff','Content-Length':String(stat.size)});
    await pipeline(file.createReadStream({autoClose:false}),res);
    console.log('GET', req.url, String(stat.size));
  } catch {
    if (!res.headersSent) res.writeHead(404).end(); else res.destroy();
  } finally { await file?.close().catch(()=>{}); }
});
server.listen(Number(port),'127.0.0.1',()=>{
  console.log('Feed ready: '+(cert?'https':'http')+'://127.0.0.1:'+port+'/');
});
setInterval(()=>{try{process.kill(Number(owner),0);}catch{process.exit(0);}},1000).unref();
