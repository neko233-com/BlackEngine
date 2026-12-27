import {randomUUID} from 'node:crypto';
import {constants} from 'node:fs';
import {link,lstat,open,readdir,realpath,unlink} from 'node:fs/promises';
import {basename,dirname,isAbsolute,join,relative,resolve,sep} from 'node:path';
import {sealBundle,openBundle} from '../web/assetbundle.mjs';

class CliError extends Error {}
function requireThat(ok,message) {
  if (!ok) throw new CliError(message);
}

async function directory(path) {
  for (let p=path;;p=dirname(p)) {
    requireThat((await lstat(p)).isDirectory(),'Expected a directory without links');
    if (dirname(p)===p) return realpath(path);
  }
}
function outside(root,path) {
  const rel=relative(root,path);
  return rel==='..' || rel.startsWith('..'+sep) || isAbsolute(rel);
}
function regular(stat) {
  requireThat(stat.isFile() && stat.nlink===1,'Expected a regular file without links');
}
function unchanged(a,b) {
  regular(b);
  requireThat(a.dev===b.dev && a.ino===b.ino && a.size===b.size &&
    a.mtimeMs===b.mtimeMs && a.ctimeMs===b.ctimeMs,'Input changed while processing');
}
async function openInput(path,stat) {
  regular(stat);
  const file=await open(path,constants.O_RDONLY | (constants.O_NOFOLLOW??0) | (constants.O_NONBLOCK??0));
  try {
    unchanged(stat,await file.stat());
    return file;
  } catch (e) {
    await file.close();
    throw e;
  }
}
async function* source(path,stat) {
  const file=await openInput(path,stat);
  try {
    yield* file.createReadStream({autoClose:false});
    unchanged(stat,await file.stat());
  } finally {
    await file.close();
  }
}
async function collect(root) {
  // Never traverse authoring-only subtrees, even when the user explicitly
  // selects a subdirectory of assets/ instead of packing the project root.
  for (let dir=root;dirname(dir)!==dir;dir=dirname(dir)) {
    const marker=await lstat(join(dir,'blackengine.project.json')).catch(e=>{
      if (e.code!=='ENOENT') throw e;
    });
    if (marker?.isFile()) break; // The checkout itself can have any name.
    const name=basename(dir);
    requireThat(!/^pm[. ]*$/i.test(name) &&
      !(name.startsWith('_') && (dir===root || dirname(dir).split(sep).some(p=>p.toLowerCase()==='assets'))),
      'Editor-only asset bundle input');
  }
  const entries=[];
  async function visit(folder,prefix) {
    for (const name of await readdir(folder)) {
      if (name.startsWith('_') || /^pm[. ]*$/i.test(name)) continue;
      const path=join(folder,name),id=prefix+name,stat=await lstat(path);
      if (stat.isDirectory()) await visit(path,id+'/');
      else {
        regular(stat);
        entries.push({id,size:stat.size,stream:()=>source(path,stat)});
      }
    }
  }
  await visit(root,'');
  return entries.sort((a,b)=>a.id<b.id?-1:a.id>b.id?1:0);
}
async function readExact(file,size,offset,length) {
  requireThat(Number.isSafeInteger(offset) && Number.isSafeInteger(length) &&
    length>=0 && offset>=0 && offset<=size-length,'Invalid read range');
  const bytes=Buffer.alloc(length);
  for (let i=0;i<length;) {
    const {bytesRead}=await file.read(bytes,i,length-i,offset+i);
    requireThat(bytesRead>0,'Truncated input');
    i+=bytesRead;
  }
  return bytes;
}

async function publish(path,produce) {
  const tmp=join(dirname(path),'.be-'+randomUUID()+'.partial');
  const file=await open(tmp,'wx',0o600);
  try {
    let result;
    try {
      result=await produce(async bytes=>{
        for (let i=0;i<bytes.length;) {
          const {bytesWritten}=await file.write(bytes,i,bytes.length-i);
          requireThat(bytesWritten>0,'Short write');
          i+=bytesWritten;
        }
      });
      await file.sync();
    } finally {
      await file.close();
    }
    // rename() can overwrite a racing writer. A same-directory hard link
    // publishes only the complete file and fails if the name already exists.
    await link(tmp,path);
    return result;
  } finally {
    await unlink(tmp);
  }
}
async function main(args) {
  const [mode]=args;
  requireThat((mode==='pack' && args.length===4) || (mode==='read' && args.length===5) ||
    (mode==='list' && args.length===3),'Usage: pack INPUT_DIR NEW.assetbundle KEY_FILE | read BUNDLE.assetbundle ID NEW_OUTPUT KEY_FILE | list BUNDLE.assetbundle KEY_FILE');
  const packing=mode==='pack',archive=resolve(args[packing?2:1]),keyPath=resolve(args.at(-1));
  requireThat(archive.toLowerCase().endsWith('.assetbundle'),'Expected .assetbundle extension');
  const root=packing?await directory(resolve(args[1])):null;
  let output;
  if (mode!=='list') {
    const path=packing?archive:resolve(args[3]);
    output=join(await directory(dirname(path)),basename(path));
    requireThat(!root || outside(root,output),'Bundle must be outside input directory');
    const existing=await lstat(output).catch(e=>{if (e.code!=='ENOENT') throw e;});
    requireThat(!existing,'Output already exists');
  }
  await directory(dirname(keyPath));
  const keyStat=await lstat(keyPath);
  regular(keyStat);
  requireThat(!root || outside(root,await realpath(keyPath)),'Key must be outside input directory');
  requireThat(keyStat.size===32,'Key must contain exactly 32 binary bytes');
  const keyFile=await openInput(keyPath,keyStat);
  let key;
  try {
    try {
      key=await readExact(keyFile,32,0,32);
      unchanged(keyStat,await keyFile.stat());
    } finally {
      await keyFile.close();
    }
    if (packing) {
      const entries=await collect(root);
      return await publish(output,write=>sealBundle(key,entries,write));
    }
    await directory(dirname(archive));
    const stat=await lstat(archive),file=await openInput(archive,stat);
    try {
      const b=await openBundle(key,{size:stat.size,read:(offset,length)=>readExact(file,stat.size,offset,length)});
      if (mode==='list') return {files:b.files};
      const id=args[2],entry=b.files.find(f=>f.id===id);
      requireThat(entry,'Unknown asset ID');
      return await publish(output,async write=>{
        let bytes=0;
        for await (const chunk of b.stream(id)) {
          await write(chunk);
          bytes+=chunk.length;
        }
        requireThat(bytes===entry.size,'Unexpected output length');
        unchanged(stat,await file.stat());
        return {id,bytes};
      });
    } finally {
      await file.close();
    }
  } finally {
    key?.fill(0);
  }
}

try {
  const result=await main(process.argv.slice(2));
  console.log(JSON.stringify({ok:true,...result}));
} catch (e) {
  // Keep file paths and key material out of logs.
  const error=e instanceof CliError?e.message:e.code==='EEXIST'?'Output already exists':
    e.syscall?'Filesystem error '+e.code:'Asset bundle operation failed';
  console.error(JSON.stringify({ok:false,error}));
  process.exitCode=1;
}
