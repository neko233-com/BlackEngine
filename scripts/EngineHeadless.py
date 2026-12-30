#!/usr/bin/env python3
"""Offline 0.5.0 headless distribution verifier; no build, Git writes, network or publish."""
import argparse, hashlib, io, json, os, pathlib, platform, re, stat, struct, subprocess, tempfile, tomllib, zipfile, zlib
V="0.5.0"; WV="1.0.11"
COMMIT="4491d07a67493b749f6df4d2ac8d5968e13a9c49"; TREE="aba8acaa1ce650a5173fcc442d4eef744216a291"
TARGETS={
 "macos-arm64":("Darwin","arm64","aarch64-apple-darwin","da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b","7515e74d6a7ef41d7eb8e1fe5eaf632147aa6381407702826cabdab5a163d860"),
 "linux-x64":("Linux","x86_64","x86_64-unknown-linux-musl","6d9e46b347e4f833bdf36102db3267db7957fd7df71aff0c242ab5cf8816b5e2","98ad7b7eaa2cd6e70fa481e835e9ff994801228ca228cb9ed1c8cfa583d88651")}
MAX_BINARY=64*1024*1024; MAX_META=1024*1024
SPINE={"name":"Spine2D","git":"https://github.com/neko233-com/BlackEngine-Spine2D","selector":"tag","tag":"v1.1.0","commit":"fbeee70e64f100e0ebd3ac1917fb471a1c5a6bc0"}
NOTICE_HASHES={
 "WANG-LICENSE.txt":"87beca26fe32aab3f58a3bac3aa1c8e44bc2c04d216f7632039297a5a8f6a67c",
 "stock-apple-NOTICES.txt":"43330e2385dfeb2b0eb9056889ffee7346dedfa6a990b813ee94857452b11b32",
 "stock-linux-NOTICES.txt":"d701fcb6cfe4a68b9ce891931001a7c7ac2e43226f53f6cfa169ad4a8cd35348"}
def notice_names(t):return ("WANG-LICENSE.txt","stock-apple-NOTICES.txt" if t=="macos-arm64" else "stock-linux-NOTICES.txt")
def notices(raw,t):
 d={n:raw("scripts/headless-notices/"+n) for n in notice_names(t)}
 need(all(sha(b)==NOTICE_HASHES[n] for n,b in d.items()),"notices differ from exact official Wang source")
 return d
def need(x,msg):
 if not x: raise ValueError(msg)
def sha(b): return hashlib.sha256(b).hexdigest()
def canon(x): return (json.dumps(x,sort_keys=True,separators=(",",":"),ensure_ascii=True)+"\n").encode()
def pairs(items):
 d={}
 for k,v in items:
  need(k not in d,"duplicate JSON member");d[k]=v
 return d
def parse(b): return json.loads(b,object_pairs_hook=pairs,parse_constant=lambda _:(_ for _ in ()).throw(ValueError("invalid JSON number")))
def regular(p,n):
 p=pathlib.Path(p)
 need(p.resolve(strict=True)==p.absolute() and stat.S_ISREG(p.lstat().st_mode) and 0<p.stat().st_size<=n,"not a bounded regular non-symlink file")
 return p.read_bytes()
def digest_ok(s): return isinstance(s,str) and re.fullmatch("[0-9a-f]{64}",s) is not None
def oid(s): return isinstance(s,str) and re.fullmatch("[0-9a-f]{40}",s) is not None
def ident(name,b): return {"name":name,"bytes":len(b),"sha256":sha(b)}
def architecture(b,t):
 if t=="macos-arm64":
  need(len(b)>32 and b[:4]==b"\xcf\xfa\xed\xfe" and struct.unpack_from("<I",b,4)[0]==0x0100000c and struct.unpack_from("<I",b,12)[0]==2,"not thin executable Mach-O arm64")
 else:
  need(len(b)>64 and b[:7]==b"\x7fELF\x02\x01\x01" and struct.unpack_from("<H",b,18)[0]==62 and struct.unpack_from("<H",b,16)[0] in (2,3),"not executable ELF64 x64")
  phoff=struct.unpack_from("<Q",b,32)[0]; entsz,count=struct.unpack_from("<HH",b,54)
  need(entsz==56 and 0<count<=1024 and phoff+entsz*count<=len(b),"invalid ELF program header range")
  types=[struct.unpack_from("<I",b,phoff+i*entsz)[0] for i in range(count)]
  need(1 in types and 3 not in types,"not static native ELF")
def png(b):
 need(len(b)<1024*1024 and b[:8]==b"\x89PNG\r\n\x1a\n","invalid bounded PNG")
 pos=8; first=True; end=False; data=[]
 while pos<len(b):
  need(pos+12<=len(b),"short PNG"); n=struct.unpack_from(">I",b,pos)[0]; tag=b[pos+4:pos+8]
  need(n<=len(b)-pos-12,"PNG extent"); payload=b[pos+8:pos+8+n]
  need(zlib.crc32(tag+payload)&0xffffffff==struct.unpack_from(">I",b,pos+8+n)[0],"PNG CRC")
  if first:
   need(tag==b"IHDR" and n==13 and struct.unpack_from(">II",payload)==(64,48) and payload[8:]==bytes([8,6,0,0,0]),"PNG geometry/format");first=False
  else: need(tag!=b"IHDR","duplicate PNG IHDR")
  if tag==b"IDAT":data.append(payload)
  if tag==b"IEND":
   need(n==0 and pos+12==len(b),"PNG trailing bytes");end=True
  pos+=12+n
 need(end and data,"PNG incomplete")
 dec=zlib.decompressobj(); raw=dec.decompress(b"".join(data),64*48*4+49)
 need(dec.eof and not dec.unused_data and not dec.unconsumed_tail and len(raw)==48*(1+64*4),"PNG uncompressed extent")
 need(all(raw[i] in range(5) for i in range(0,len(raw),257)),"PNG filter")
def run(exe,args,cwd):
 env={"PATH":"","CWANG":"0","WANG_SANDBOX":str(cwd),"HOME":str(cwd),"TMPDIR":str(cwd),"LC_ALL":"C"}
 p=subprocess.run([str(exe),*args],cwd=cwd,env=env,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15,check=False)
 need(len(p.stdout)<=32768 and len(p.stderr)<=32768,"oversized smoke output")
 return p
def smoke(binary,expected_png):
 with tempfile.TemporaryDirectory(prefix="be-headless-smoke-") as td:
  cwd=pathlib.Path(td).resolve()
  exe=cwd/"blackengine"
  with exe.open("xb") as f:f.write(binary)
  exe.chmod(0o700)
  need(regular(exe,MAX_BINARY)==binary,"owned smoke executable identity")
  ver=run(exe,["--mode","version"],cwd)
  need(ver.returncode==0 and ver.stdout==b"blackengine 0.5.0\n" and not ver.stderr,"version smoke")
  args=["--mode","demo","--resolution","pixel","--width","64","--height","48"]
  plan=run(exe,args+["--plan"],cwd)
  need(plan.returncode==0 and not plan.stderr and re.fullmatch(rb"display=pixel size=64x48 scale=100 pixels=3072 band_rows=48 buffer_bytes=[0-9]+ png_bytes=[0-9]+\n",plan.stdout),"plan smoke")
  demo=run(exe,args+["--out","shot"],cwd)
  need(demo.returncode==0 and not demo.stderr and demo.stdout.startswith(plan.stdout+b"platform matrix:\n") and b"frame: 64x48" in demo.stdout,"demo smoke")
  pixel=regular(cwd/"shot/main.png",1024*1024);png(pixel)
  need(sha(pixel)==expected_png,"native/VM approved oracle mismatch")
  bad=run(exe,["--mode","demo","--resolution","pixel","--width","0","--height","48","--plan"],cwd)
  need(bad.returncode!=0 and not bad.stdout and b"invalid number for --width" in bad.stderr,"invalid geometry must refuse")
  return {"version":ident("version.out",ver.stdout),"plan":ident("plan.out",plan.stdout),"demo_stdout_sha256":sha(demo.stdout),"invalid_stderr_sha256":sha(bad.stderr),"png":ident("main.png",pixel),"invalid_exit":bad.returncode}
def git(root,*args):
 return subprocess.check_output(["git","-C",str(root),*args],stderr=subprocess.PIPE,timeout=15)
def source(root,commit,tree):
 need(oid(commit) and oid(tree),"invalid source pin")
 need(git(root,"rev-parse","HEAD").decode().strip()==commit and git(root,"rev-parse","HEAD^{tree}").decode().strip()==tree,"source identity")
 need(not git(root,"status","--porcelain=v1","--untracked-files=normal"),"source dirty")
 origin=git(root,"remote","get-url","origin").decode().strip()
 need(origin in ("https://github.com/neko233-com/BlackEngine","https://github.com/neko233-com/BlackEngine.git"),"wrong source repository")
 def raw(path):
  b=regular(root/path,MAX_META);need(b==git(root,"show",commit+":"+path),"working bytes differ from committed source: "+path);return b
 m=raw("wang.toml"); l=raw("wang.lock"); manifest=tomllib.loads(m.decode()); lock=tomllib.loads(l.decode())
 need(manifest["package"]["name"]=="blackengine" and manifest["package"]["version"]==V and manifest["package"]["entry"]=="src/main.wang","not final headless manifest")
 need(manifest["dependencies"]=={"Spine2D":{"git":SPINE["git"],"tag":SPINE["tag"]}},"unexpected headless root dependency")
 need(lock=={"version":3,"packages":[SPINE]},"not exact locked Spine2D v1.1.0 graph")
 return raw,m,l
def compiler_custody(raw,target,compiler):
 _,_,tr,cli,rec=TARGETS[target]
 lockb=raw("editor/wang-compiler-targets.json"); lock=parse(lockb)
 need((lock["schema"],lock["version"],lock["tag"],lock["commit"],lock["tree"],lock["releaseId"],lock["globalComplete"],lock["engineVersion"])==("be.wang-compiler-targets/1",WV,"v"+WV,COMMIT,TREE,503819800,False,V),"compiler lock identity")
 item=lock["assets"][target]
 need(item["target"]==tr and item["compilerSha256"]==cli and item["receipt"]["sha256"]==rec,"wrong target custody")
 rb=raw("editor/wang-target-receipts/"+item["receipt"]["name"]); sb=raw("editor/wang-target-receipts/"+item["checksum"]["name"])
 need(sha(rb)==rec and ident(item["receipt"]["name"],rb)==item["receipt"] and ident(item["checksum"]["name"],sb)==item["checksum"],"official receipt/sums bytes")
 r=parse(rb)
 need((r["format"],r["tag"],r["source_commit"],r["source_tree"],r["target"],r["compiler_sha256"],r["global_complete"],r["qualification"]["cwang"])==("wang.release-target/1","v"+WV,COMMIT,TREE,tr,cli,False,"0"),"compiler receipt identity")
 need(r["package"]=={"name":item["archive"],"bytes":item["archiveBytes"],"sha256":item["archiveSha256"]} and r["checksums"]==item["checksum"] and sb==(item["archiveSha256"]+"  "+item["archive"]+"\n").encode(),"compiler package checksum")
 cb=regular(compiler,256*1024*1024);need(sha(cb)==cli,"compiler executable differs from official scoped binary")
 architecture(cb,target)
 return {"version":WV,"source_commit":COMMIT,"source_tree":TREE,"release_id":503819800,"target":tr,"compiler_sha256":cli,"receipt_sha256":rec,"lock_sha256":sha(lockb),"provider":r["qualification"]["provider"]}
def name(t): return f"blackengine-{V}-{t}-Headless"
def scope(t): return {"profile":"Headless","entry":"src/main.wang","target":t,"renderer":"software","installer":False,"desktop_editor":False,"web":False,"mobile":False,"global_complete":False}
def documentation(t,dist):
 return (f"BlackEngine {V} Headless ({t})\nStandalone software rendering entry, not Full, Editor, an installer or a mobile/Web package.\nExtract and run ./blackengine --mode version; ./blackengine --mode demo --resolution pixel --width 64 --height 48 --plan.\nSource: https://github.com/neko233-com/BlackEngine/tree/{dist['source_commit']}\nWang: exact official scoped 1.0.11, no fallback.\n").encode()
def zip_bytes(t,b,dist,licenses):
 stem=name(t); stream=io.BytesIO()
 readme=documentation(t,dist)
 with zipfile.ZipFile(stream,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
  for leaf,data,mode in [("blackengine",b,0o100755),("distribution.json",canon(dist),0o100644),("README.txt",readme,0o100644)]+[(n,licenses[n],0o100644) for n in notice_names(t)]:
   i=zipfile.ZipInfo(stem+"/"+leaf,(1980,1,1,0,0,0));i.create_system=3;i.external_attr=mode<<16;i.compress_type=zipfile.ZIP_DEFLATED;z.writestr(i,data,compresslevel=9)
 return stream.getvalue()
def verify_zip(t,zbytes,dist):
 stem=name(t); expected={stem+"/blackengine":0o100755,stem+"/distribution.json":0o100644,stem+"/README.txt":0o100644};expected.update({stem+"/"+n:0o100644 for n in notice_names(t)})
 with zipfile.ZipFile(io.BytesIO(zbytes)) as z:
  rows=z.infolist();need(len(rows)==len(expected) and {i.filename for i in rows}==set(expected),"unexpected ZIP members")
  for i in rows:
   need(i.external_attr>>16==expected[i.filename] and i.date_time==(1980,1,1,0,0,0) and i.create_system==3 and i.compress_type==zipfile.ZIP_DEFLATED and not i.flag_bits&1 and 0<i.file_size<=MAX_BINARY,"ZIP member type/extent")
  b=z.read(stem+"/blackengine");architecture(b,t)
  need(ident("blackengine",b)==dist["binary"] and z.read(stem+"/distribution.json")==canon(dist),"ZIP distribution/binary identity")
  need(z.read(stem+"/README.txt")==documentation(t,dist),"ZIP documentation identity")
  actual_notices={n:z.read(stem+"/"+n) for n in notice_names(t)}
  need(all(sha(b)==NOTICE_HASHES[n] for n,b in actual_notices.items()) and dist["runtime_notices"]==[ident(n,actual_notices[n]) for n in notice_names(t)],"ZIP runtime notice identity")
def assemble(a):
 t=a.target; osname,arch,tr,cli,rec=TARGETS[t];need((platform.system(),platform.machine())==(osname,arch),"must qualify on actual native host")
 wbytes=regular(a.witness,MAX_META);need(sha(wbytes)==a.approved_witness_sha,"unapproved build witness");w=parse(wbytes)
 need(w["format"]=="blackengine.headless-build/1" and w["tag"]=="v"+V and w["target"]==t and w["entry"]=="src/main.wang" and w["cwang"]=="0" and w["source_clean"] is True,"build witness scope")
 raw,m,l=source(a.source,w["source_commit"],w["source_tree"]);need((sha(m),sha(l))==(w["manifest_sha256"],w["lock_sha256"]),"source manifest/lock witness")
 c=compiler_custody(raw,t,a.compiler);need(w["compiler_sha256"]==cli and w["compiler_receipt_sha256"]==rec,"build compiler witness")
 bb=regular(a.binary,MAX_BINARY);architecture(bb,t);need(ident("blackengine",bb)==w["binary"],"build binary witness")
 need(digest_ok(w["vm_png_sha256"]) and w["strict_diagnostics"]==0,"build strict/oracle witness")
 lb=regular(a.build_log,MAX_META);need(sha(lb)==w["build_log_sha256"],"build log witness")
 licenses=notices(raw,t);actual=smoke(bb,w["vm_png_sha256"]);need(sha(regular(a.binary,MAX_BINARY))==w["binary"]["sha256"],"binary changed after smoke")
 source(a.source,w["source_commit"],w["source_tree"])
 dist={"format":"be.headless-distribution/1","version":V,"source_commit":w["source_commit"],"source_tree":w["source_tree"],"manifest_sha256":sha(m),"dependency_lock_sha256":sha(l),"scope":scope(t),"wang":c,"binary":w["binary"],"runtime_notices":[ident(n,licenses[n]) for n in notice_names(t)],"build_witness_sha256":sha(wbytes),"build_log_sha256":sha(lb),"qualification":{"kind":"actual-native-headless","strict_diagnostics":0,"cwang":"0","smoke":actual}}
 zb=zip_bytes(t,bb,dist,licenses);verify_zip(t,zb,dist)
 pkg=name(t)+".zip"; sums="SHA256SUMS-"+t+"-Headless.txt"; receipt="blackengine-release-target-"+t+"-Headless.json"
 sb=(sha(zb)+"  "+pkg+"\n").encode(); r={"format":"be.release-headless-target/1","tag":"v"+V,"distribution":dist,"package":ident(pkg,zb),"checksums":ident(sums,sb)}
 a.out.mkdir(mode=0o700,exist_ok=False)
 for leaf,b in [(pkg,zb),(sums,sb),(receipt,canon(r))]:
  with (a.out/leaf).open("xb") as f:f.write(b)
 print(canon({"package":r["package"],"checksums":r["checksums"],"receipt":ident(receipt,canon(r))}).decode(),end="")
def verify(a):
 t=a.target; rb=regular(a.receipt,MAX_META);need(sha(rb)==a.approved_receipt_sha,"unapproved target receipt");r=parse(rb)
 need(r["format"]=="be.release-headless-target/1" and r["tag"]=="v"+V and r["distribution"]["format"]=="be.headless-distribution/1" and r["distribution"]["scope"]==scope(t),"receipt scope")
 d=r["distribution"];need(d["version"]==V and oid(d["source_commit"]) and oid(d["source_tree"]) and d["wang"]["version"]==WV and d["wang"]["source_commit"]==COMMIT and d["wang"]["source_tree"]==TREE and d["wang"]["compiler_sha256"]==TARGETS[t][3] and d["wang"]["receipt_sha256"]==TARGETS[t][4] and d["qualification"]["kind"]=="actual-native-headless","receipt authority")
 q=d["qualification"];c=d["wang"]
 need(q["cwang"]=="0" and type(q["strict_diagnostics"]) is int and q["strict_diagnostics"]==0,"wrong strict or stock mode")
 need(c["target"]==TARGETS[t][2] and c["release_id"]==503819800 and c["provider"]==("in-tree-macho-experimental" if t=="macos-arm64" else "in-tree-elf-experimental"),"wrong exact compiler target qualification")
 need(all(digest_ok(x) for x in (d["manifest_sha256"],d["dependency_lock_sha256"],d["build_witness_sha256"],d["build_log_sha256"],c["lock_sha256"])),"invalid source/build proof digest")
 smoke_result=q["smoke"];need(type(smoke_result["invalid_exit"]) is int and smoke_result["invalid_exit"]!=0 and digest_ok(smoke_result["demo_stdout_sha256"]) and digest_ok(smoke_result["invalid_stderr_sha256"]),"invalid smoke receipt")
 for k,n in (("version","version.out"),("plan","plan.out"),("png","main.png")):
  row=smoke_result[k];need(row["name"]==n and type(row["bytes"]) is int and 0<row["bytes"]<=MAX_META and digest_ok(row["sha256"]),"missing smoke identity")
 pkg=name(t)+".zip";sums="SHA256SUMS-"+t+"-Headless.txt"
 b=regular(a.receipt.parent/pkg,MAX_BINARY);s=regular(a.receipt.parent/sums,4096)
 need(ident(pkg,b)==r["package"] and ident(sums,s)==r["checksums"] and s==(sha(b)+"  "+pkg+"\n").encode(),"package or checksum identity")
 verify_zip(t,b,d);print(canon({"verified":True,"receipt_sha256":sha(rb),"package":r["package"],"scope":scope(t)}).decode(),end="")
def main():
 p=argparse.ArgumentParser(description=__doc__);sub=p.add_subparsers(dest="operation",required=True)
 a=sub.add_parser("assemble");v=sub.add_parser("verify")
 for q in (a,v):q.add_argument("--target",required=True,choices=TARGETS)
 for key in ("source","binary","compiler","witness","build-log","out"):a.add_argument("--"+key,type=pathlib.Path,required=True)
 a.add_argument("--approved-witness-sha",required=True)
 v.add_argument("--receipt",type=pathlib.Path,required=True);v.add_argument("--approved-receipt-sha",required=True)
 args=p.parse_args(); (assemble if args.operation=="assemble" else verify)(args)
if __name__=="__main__":main()
