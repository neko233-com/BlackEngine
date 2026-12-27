#!/usr/bin/env node
// BlackEngine built-in local hot-update and CDN HTTP(S) server.
// Loopback only by default. Never exposes directory listings, symlinks or hardlinks.
import http from 'node:http';
import https from 'node:https';
import {lstat, open, realpath} from 'node:fs/promises';
import {readFileSync, mkdirSync, statSync} from 'node:fs';
import {resolve, join, relative, isAbsolute} from 'node:path';
import {pipeline} from 'node:stream/promises';
import {pathToFileURL} from 'node:url';

const FEED_NAME=/^(?:(?:bundle|manifest|texture|scene|audio)\.txt|[0-9a-f]{64}\.(?:becat|bechunk|bemesh|betex|beaudio|rgb))$/;
const CDN_EXT=new Set(['.png','.jpg','.jpeg','.webp','.gif','.bmp','.bin','.ab','.assetbundle','.wav','.ogg','.mp3','.m4a','.mp4','.json','.txt']);
const MIME=Object.freeze({
  '.png':'image/png','.jpg':'image/jpeg','.jpeg':'image/jpeg','.webp':'image/webp','.gif':'image/gif',
  '.bin':'application/octet-stream','.wav':'audio/wav','.ogg':'audio/ogg','.mp3':'audio/mpeg',
  '.m4a':'audio/mp4','.mp4':'video/mp4','.bmp':'image/bmp','.json':'application/json','.txt':'text/plain; charset=utf-8'
});
const MODES=new Set(['auto','feed','cdn','static']);
const DEFAULT_PORT=6570;
const LOCAL_CDN_DIR='.local-cdn-server';
const MAX_FILE=64*1024*1024;
const LOOPBACK=new Set(['127.0.0.1','::1','localhost']);

export function isLoopbackHost(host) {
  return LOOPBACK.has(String(host));
}

function normalizePrefix(prefix) {
  if (!prefix.startsWith('/')) prefix='/'+prefix;
  prefix=prefix.replace(/\/+$/,'');
  if (prefix==='') return '';
  if (!/^\/(?:[A-Za-z0-9._-]+(?:\/[A-Za-z0-9._-]+)*)?$/.test(prefix))
    throw Error('Invalid mount prefix: '+prefix);
  return prefix;
}

function parseMountSpec(spec, defaultMode) {
  let raw=String(spec), mode=null;
  for (const candidate of MODES) {
    if (raw.startsWith(candidate+':')) {
      mode=candidate;
      raw=raw.slice(candidate.length+1);
      break;
    }
  }
  const eq=raw.indexOf('=');
  if (eq<=1 || eq===raw.length-1) throw Error('Invalid mount (expected [mode:]PREFIX=DIR): '+spec);
  return {prefix:normalizePrefix(raw.slice(0,eq)), dir:raw.slice(eq+1), mode:mode||defaultMode};
}

function mountMatches(mount, pathname) {
  if (mount.prefix==='') return true;
  return pathname===mount.prefix || pathname.startsWith(mount.prefix+'/');
}

function inside(base, target) {
  const rel=relative(base, target);
  return Boolean(rel) && !rel.startsWith('..') && !isAbsolute(rel);
}

function contentType(mode, name) {
  if (mode==='feed') return 'application/octet-stream';
  const dot=name.lastIndexOf('.');
  return (dot>=0 && MIME[name.slice(dot).toLowerCase()]) || 'application/octet-stream';
}

function corsHeaders() {
  return {
    'Access-Control-Allow-Origin':'*',
    'Access-Control-Allow-Methods':'GET, HEAD, OPTIONS',
    'Access-Control-Allow-Headers':'Range, If-None-Match',
    'Access-Control-Expose-Headers':'Accept-Ranges, Content-Range, Content-Length, Content-Type, ETag'
  };
}

async function prepareMount(mount) {
  const requested=resolve(mount.dir);
  const info=await lstat(requested);
  if (!info.isDirectory() || info.isSymbolicLink()) throw Error('Expected a physical directory: '+mount.dir);
  const physical=await realpath(requested);
  if (process.platform==='win32' ? physical.toLowerCase()!==requested.toLowerCase() : physical!==requested)
    throw Error('Linked mount directory: '+mount.dir);
  return {...mount, base:physical};
}

export async function createHotServer(options={}) {
  const mode=String(options.mode||'auto').toLowerCase();
  if (!MODES.has(mode)) throw Error('Unknown server mode: '+mode);
  const host=String(options.host||'127.0.0.1');
  if (!isLoopbackHost(host) && !options.allowLan)
    throw Error('Hot server binds loopback only; pass --allow-lan to bind '+host);
  const maxAge=options.maxAge===undefined ? 0 : Number(options.maxAge);
  if (!Number.isInteger(maxAge) || maxAge<0 || maxAge>31536000) throw Error('Invalid maxAge');
  const port=options.port===undefined ? DEFAULT_PORT : Number(options.port);
  if (!Number.isInteger(port) || port<0 || port>65535) throw Error('Invalid port');
  let rootDir=options.root;
  if (!rootDir && options.project) {
    const project=resolve(String(options.project));
    const info=statSync(project,{throwIfNoEntry:false});
    if (!info || !info.isDirectory()) throw Error('Project directory not found: '+options.project);
    rootDir=join(project,LOCAL_CDN_DIR);
    try { mkdirSync(rootDir); }
    catch (error) { if (!error || error.code!=='EEXIST') throw error; }
  }
  const rawMounts=[];
  if (rootDir) rawMounts.push({prefix:'', dir:String(rootDir), mode});
  if (Array.isArray(options.mounts)) {
    for (const spec of options.mounts) {
      if (typeof spec==='string') rawMounts.push(parseMountSpec(spec,mode));
      else if (spec && typeof spec==='object' && spec.dir) {
        const specMode=spec.mode ? String(spec.mode).toLowerCase() : mode;
        if (!MODES.has(specMode)) throw Error('Unknown server mode: '+specMode);
        rawMounts.push({prefix:normalizePrefix(String(spec.prefix||'/')), dir:String(spec.dir), mode:specMode});
      } else throw Error('Invalid mount');
    }
  }
  if (!rawMounts.length) throw Error('Specify --project, --root or --mount');
  const seen=new Set();
  for (const m of rawMounts) {
    if (seen.has(m.prefix)) throw Error('Duplicate mount prefix: '+(m.prefix||'/'));
    seen.add(m.prefix);
  }
  const mounts=[];
  for (const m of rawMounts) mounts.push(await prepareMount(m));
  mounts.sort((a,b)=>b.prefix.length-a.prefix.length);
  const quiet=Boolean(options.quiet);
  const log=line=>{ if (!quiet) console.log(line); };
  let cert=null, key=null;
  if (options.cert || options.key) {
    if (!options.cert || !options.key) throw Error('Specify both cert and key or neither');
    cert=readFileSync(options.cert);
    key=readFileSync(options.key);
  }
  const transport=cert ? https : http;
  const server=transport.createServer(cert ? {cert,key} : undefined);
  server.maxConnections=64;
  server.keepAliveTimeout=3000;
  server.setTimeout(15000,socket=>socket.destroy());
  server.on('clientError',(_error,socket)=>{ socket.end('HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n'); });

  function send(res,status,headers={}) {
    res.writeHead(status,headers);
    res.end();
  }

  async function handle(req,res) {
    const method=String(req.method||'GET').toUpperCase();
    const rawUrl=req.url||'/';
    const rawPath=rawUrl.split('?')[0].split('#')[0];
    let pathname;
    try { pathname=decodeURIComponent(rawPath); }
    catch (error) {
      log(method+' '+rawUrl+' 400'); send(res,400); return;
    }
    if (!pathname.startsWith('/') || pathname.includes('\\') || pathname.includes('\0')) {
      log(method+' '+pathname+' 400'); send(res,400); return;
    }
    const segments=pathname.split('/').slice(1);
    if (segments.some(s=>s==='.'||s==='..')) {
      log(method+' '+pathname+' 400'); send(res,400); return;
    }
    const mount=mounts.find(m=>mountMatches(m,pathname));
    if (!mount) { log(method+' '+pathname+' 404'); send(res,404); return; }
    const rel=mount.prefix==='' ? pathname.slice(1) : pathname.slice(mount.prefix.length+1);
    if (!rel || rel.endsWith('/') || rel.split('/').some(s=>!s || s.startsWith('.'))) {
      log(method+' '+pathname+' 404'); send(res,404); return;
    }
    const dot=rel.lastIndexOf('.');
    const ext=dot>=0 ? rel.slice(dot).toLowerCase() : '';
    const effective=mount.mode==='auto'
      ? (FEED_NAME.test(rel) ? 'feed' : CDN_EXT.has(ext) ? 'cdn' : null)
      : mount.mode;
    if (!effective) { log(method+' '+pathname+' 404'); send(res,404); return; }
    const cdn=effective!=='feed';
    const headerBase=cdn ? corsHeaders() : {};
    if (cdn && method==='OPTIONS') {
      log(method+' '+pathname+' 204');
      send(res,204,headerBase);
      return;
    }
    if (method!=='GET' && !(cdn && method==='HEAD')) {
      log(method+' '+pathname+' 405');
      send(res,405,{...headerBase,Allow:cdn?'GET, HEAD, OPTIONS':'GET'});
      return;
    }
    if (effective==='feed') {
      if (!FEED_NAME.test(rel)) { log(method+' '+pathname+' 404'); send(res,404); return; }
    } else if (effective==='cdn') {
      if (!CDN_EXT.has(ext)) { log(method+' '+pathname+' 404'); send(res,404); return; }
    }
    const name=join(mount.base,...rel.split('/'));
    let file;
    try {
      const item=await lstat(name,{bigint:true});
      if (!item.isFile() || item.nlink!==1n || item.size>BigInt(MAX_FILE)) throw Error();
      const actual=await realpath(name);
      if (!inside(mount.base,actual)) throw Error();
      file=await open(name,'r');
      const stat=await file.stat({bigint:true});
      if (stat.dev!==item.dev || stat.ino!==item.ino || stat.nlink!==1n ||
          stat.size!==item.size || !stat.isFile() || stat.size>BigInt(MAX_FILE)) throw Error();
      const size=Number(stat.size);
      const headers={
        ...headerBase,
        'Cache-Control':cdn && maxAge>0 ? 'public, max-age='+maxAge : 'no-store',
        'Content-Type':contentType(effective,rel),
        'Content-Length':String(size),
        'X-Content-Type-Options':'nosniff'
      };
      let etag=null;
      if (cdn) {
        etag='"'+stat.ino.toString(36)+'-'+stat.size.toString(36)+'-'+stat.mtimeNs.toString(36)+'"';
        headers.ETag=etag;
        if (req.headers['if-none-match']===etag) {
          delete headers['Content-Length'];
          log(method+' '+pathname+' 304');
          send(res,304,headers);
          return;
        }
      }
      let status=200, start=0, end=size-1;
      if (cdn && ext==='.mp4') {
        headers['Accept-Ranges']='bytes';
        const range=req.headers.range;
        if (method==='GET' && range && (!req.headers['if-range'] || req.headers['if-range']===etag)) {
          const match=/^bytes=(\d*)-(\d*)$/.exec(range);
          if (match?.[1]) {
            start=Number(match[1]);
            if (match[2]) end=Math.min(end,Number(match[2]));
          } else if (match?.[2]) start=Math.max(0,size-Number(match[2]));
          else start=size;
          if (start>end) {
            send(res,416,{...headerBase,'Content-Range':'bytes */'+size});return;
          }
          headers['Content-Range']='bytes '+start+'-'+end+'/'+size;
          headers['Content-Length']=String(end-start+1);
          status=206;
        }
      }
      res.writeHead(status,headers);
      if (method==='HEAD') {
        res.end();
        log(method+' '+pathname+' 200 '+size);
        return;
      }
      await pipeline(file.createReadStream({autoClose:false,...(status===206?{start,end}:{})}),res);
      log(method+' '+pathname+' '+status+' '+headers['Content-Length']);
    } catch (error) {
      if (!res.headersSent) {
        log(method+' '+pathname+' 404');
        send(res,404,headerBase);
      } else res.destroy();
    } finally {
      if (file) await file.close().catch(()=>{});
    }
  }

  server.on('request',(req,res)=>{
    handle(req,res).catch(error=>{
      if (!res.headersSent) send(res,500);
      else res.destroy();
      if (!quiet) console.error(String(error&&error.message||error));
    });
  });

  function listen() {
    return new Promise((resolveListen,reject)=>{
      const onError=error=>{ server.off('listening',onListening); reject(error); };
      const onListening=()=>{ server.off('error',onError); resolveListen(server.address()); };
      server.once('error',onError);
      server.once('listening',onListening);
      server.listen(port,host);
    });
  }
  function close() {
    return new Promise(resolveClose=>{
      if (!server.listening) { resolveClose(); return; }
      server.close(()=>resolveClose());
      if (typeof server.closeAllConnections==='function') server.closeAllConnections();
    });
  }
  return {
    server, mounts:mounts.map(m=>({prefix:m.prefix,mode:m.mode,base:m.base})),
    listen, close, secure:Boolean(cert),
    address() { return server.address(); }
  };
}

export function parseArgs(argv) {
  const options={root:null,project:null,mounts:[],mode:'auto',port:DEFAULT_PORT,host:'127.0.0.1',
    cert:null,key:null,maxAge:0,owner:0,quiet:false,allowLan:false};
  const mountSpecs=[];
  const value=name=>{
    if (i+1>=argv.length) throw Error('Missing value for '+name);
    return argv[++i];
  };
  let i=0;
  for (;i<argv.length;i++) {
    const a=argv[i];
    if (a==='--root') options.root=value(a);
    else if (a==='--project') options.project=value(a);
    else if (a==='--mount') mountSpecs.push(value(a));
    else if (a==='--mode') options.mode=value(a).toLowerCase();
    else if (a==='--port') options.port=Number(value(a));
    else if (a==='--host') options.host=value(a);
    else if (a==='--cert') options.cert=value(a);
    else if (a==='--key') options.key=value(a);
    else if (a==='--max-age') options.maxAge=Number(value(a));
    else if (a==='--owner') options.owner=Number(value(a));
    else if (a==='--quiet') options.quiet=true;
    else if (a==='--allow-lan') options.allowLan=true;
    else throw Error('Unknown option: '+a);
  }
  if (!MODES.has(options.mode)) throw Error('Unknown server mode: '+options.mode);
  if (!Number.isInteger(options.port) || options.port<0 || options.port>65535) throw Error('Invalid port');
  if (!Number.isInteger(options.maxAge) || options.maxAge<0 || options.maxAge>31536000) throw Error('Invalid max-age');
  if (!Number.isInteger(options.owner) || options.owner<0) throw Error('Invalid owner PID');
  if (!options.root && !mountSpecs.length && options.project) {
    const project=resolve(options.project);
    const info=statSync(project,{throwIfNoEntry:false});
    if (!info || !info.isDirectory()) throw Error('Project directory not found: '+options.project);
    options.root=join(project,LOCAL_CDN_DIR);
    try { mkdirSync(options.root); }
    catch (error) { if (!error || error.code!=='EEXIST') throw error; }
  }
  if (!options.root && !mountSpecs.length) throw Error('Specify --project, --root or --mount');
  for (const spec of mountSpecs) options.mounts.push(parseMountSpec(spec,options.mode));
  return options;
}

function hostPort(address) {
  const host=address.address.includes(':') ? '['+address.address+']' : address.address;
  return host+':'+address.port;
}

async function main() {
  let config;
  try { config=parseArgs(process.argv.slice(2)); }
  catch (error) { console.error(String(error&&error.message||error)); process.exitCode=1; return; }
  if (!isLoopbackHost(config.host)) {
    if (!config.allowLan) {
      console.error('Hot server binds loopback only; pass --allow-lan to bind '+config.host);
      process.exitCode=1; return;
    }
    console.warn('WARNING: hot server is listening on non-loopback host '+config.host);
  }
  let hot;
  try { hot=await createHotServer(config); }
  catch (error) { console.error(String(error&&error.message||error)); process.exitCode=1; return; }
  let address;
  try { address=await hot.listen(); }
  catch (error) { console.error(String(error&&error.message||error)); process.exitCode=1; return; }
  const scheme=hot.secure?'https':'http';
  console.log('Hot server ready: '+scheme+'://'+hostPort(address)+'/');
  for (const mount of hot.mounts) {
    console.log('Mount '+mount.mode+' '+(mount.prefix||'/')+' -> '+mount.base);
  }
  if (config.owner>0) {
    setInterval(()=>{
      try { process.kill(config.owner,0); }
      catch (error) { hot.close().then(()=>process.exit(0)); }
    },1000).unref();
  }
  let closing=false;
  const shutdown=()=>{
    if (closing) return;
    closing=true;
    hot.close().then(()=>process.exit(0));
  };
  process.on('SIGINT',shutdown);
  process.on('SIGTERM',shutdown);
}

if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  main().catch(error=>{
    console.error(String(error&&error.message||error));
    process.exitCode=1;
  });
}
