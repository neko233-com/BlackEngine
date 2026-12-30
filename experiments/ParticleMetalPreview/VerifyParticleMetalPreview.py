#!/usr/bin/env python3
"""Maintainer-only own synthetic Metal proof. Not part of a runtime build."""
from pathlib import Path
import os,subprocess,json,hashlib,signal,sys,platform,shutil,argparse
if not __debug__:raise SystemExit("optimized Python would bypass exact qualification assertions")
ap=argparse.ArgumentParser()
ap.add_argument('--repo-root',type=Path,required=True)
ap.add_argument('--wang',type=Path,required=True)
ap.add_argument('--output',type=Path,required=True,help='fresh caller-owned directory, must not exist')
ap.add_argument('--run-own-metal',action='store_true')
args=ap.parse_args()
if not args.run_own_metal:raise SystemExit('explicit own synthetic Metal flag required')
assert platform.system()=='Darwin' and platform.machine()=='arm64'
repo=args.repo_root.resolve(strict=True);w=args.wang.resolve(strict=True);d=args.output.absolute()
h=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();H=lambda b:hashlib.sha256(b).hexdigest()
assert h(w)=='da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b'
preview=repo/'experiments/ParticleMetalPreview'
expected={'src/particles/PixelInstances.wang':'03ea1d7158eb8237d8522eb75a76ece30ee230bbe9f9f5e2860e3b7a1e6decab','src/particles/Pool.wang':'f6aa7b11b357ec753d9e5e1a58525ec3f123112f2a60901752f0ab44b6732e4c','src/particles/Sim.wang':'ac98158ab3aa00f4892cd72867b353d20a12b17b00485393def878b4688d681f','tests/fixtures/ParticlePixelEmit.wang':'c5200a930a2630f6797196ff283e6752e863fe2e9054f82773dd217edf07ffd0','experiments/ParticlePixelReference.py':'d7cd7c2ce380ca44afd663a06a94bc082ce9f90430dfc34449031a989527fa82','experiments/ParticleInstances.metal':'165ab5baebd91b95e2b8933086bd1c64fa6912114cc857a3f3441e048186bb8a','experiments/ParticleMetalManifest.json':'edecbe218f358b122803d7ab5e04c7df10e816aaaa2da7f70ef7d1042f41050b','experiments/ParticleMetalProbe.m':'b6c2c2b8d888f1eab9bfe0aedef6873486a567f474d9a88bf0171740a618c6a3'}
orig={
 'src/particles/PixelInstances.wang':repo/'src/particles/PixelInstances.wang',
 'src/particles/Pool.wang':repo/'src/particles/Pool.wang',
 'src/particles/Sim.wang':repo/'src/particles/Sim.wang',
 'tests/fixtures/ParticlePixelEmit.wang':preview/'ParticlePixelEmit.wang',
 'experiments/ParticlePixelReference.py':repo/'scripts/ParticlePixelReference.py',
 'experiments/ParticleInstances.metal':preview/'ParticleInstances.metal',
 'experiments/ParticleMetalManifest.json':preview/'ParticleMetalManifest.json',
 'experiments/ParticleMetalProbe.m':preview/'ParticleMetalProbe.m',
}
assert orig.keys()==expected.keys()
contents={}
for k,path in orig.items():
 assert path.is_file() and path.stat().st_size<=1048576
 data=path.read_bytes();assert H(data)==expected[k],k;contents[k]=data
# No output, compilation or device effects until all exact source bytes pass.
d.mkdir(mode=0o700)
for k,data in contents.items():
 path=d/k;path.parent.mkdir(parents=True,exist_ok=True)
 with path.open('xb') as f:f.write(data)
for n in ['home','empty','wang-home']:(d/n).mkdir(exist_ok=True)
r=d/'receipts';r.mkdir();fdir=d/'fixtures';fdir.mkdir()
env=dict(os.environ,CWANG='0',HOME=str(d/'home'),WANG_HOME=str(d/'wang-home'),WANG_SANDBOX=str(d),LC_ALL='C',PATH=str(d/'empty'),GIT_ALLOW_PROTOCOL='')
records=[]
def run(label,cmd,seconds=30,e=env):
 with (r/(label+'.out')).open('xb') as o,(r/(label+'.err')).open('xb') as err:
  p=subprocess.Popen(cmd,cwd=d,env=e,stdout=o,stderr=err,start_new_session=True)
  try: rc=p.wait(seconds)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait();rc=124
 print(label,rc,flush=True);records.append({'label':label,'exit':rc})
 return rc,(r/(label+'.out')).read_text()
manifest=json.loads((d/'experiments/ParticleMetalManifest.json').read_bytes());pins=manifest['fixtures'];assert len(pins)==4 and [p['case'] for p in pins]==['aba','ba','ab','empty']
assert manifest['shader_bytes']==(d/'experiments/ParticleInstances.metal').stat().st_size and manifest['shader_sha256']==h(d/'experiments/ParticleInstances.metal')
path='tests/fixtures/ParticlePixelEmit.wang';rc,out=run('strict',[str(w),'check',path,'--ownership','--json']);q=json.loads(out);assert rc==0 and q['ok'] and q['ownership']=='strict' and not q['diagnostics'];print(q,flush=True)
rc,out=run('emit',[str(w),'run',path]);assert rc==0;lines=out.splitlines();assert len(lines)==4
rc,out=run('oracle',[sys.executable,'experiments/ParticlePixelReference.py'],8);assert rc==0;ref=[json.loads(l) for l in out.splitlines()];assert len(ref)==4
for pin,line,oracle in zip(pins,lines,ref):
 name,hextext=line.split(' ',1);packet=bytes.fromhex(hextext);rgb=bytes.fromhex(oracle['rgb_hex'])
 assert name==pin['case']==oracle['case'] and oracle['records']==pin['count'] and oracle['generation']==pin['generation']
 assert len(packet)==pin['bytes'] and H(packet)==pin['wire_sha256']==oracle['wire_sha256']
 assert len(rgb)==144 and H(rgb)==pin['rgb_sha256']==oracle['rgb_sha256']
 for suffix,data in [('bpi',packet),('rgb',rgb)]:
  with (fdir/(name+'.'+suffix)).open('xb') as f:f.write(data)
# Explicit developer-only SDK compiler. No runtime C usage, no user compiler setting change.
dev=dict(os.environ,PATH='/usr/bin:/bin',LC_ALL='C');exe=d/'ParticleMetalProbe'
rc,_=run('compile',['/usr/bin/xcrun','clang','-fobjc-arc','-Wno-deprecated-declarations','-framework','Foundation','-framework','Metal',str(d/'experiments/ParticleMetalProbe.m'),'-o',str(exe)],45,dev);assert rc==0
shader=d/'experiments/ParticleInstances.metal'
# Both same-size tamper cases fail before GPU device creation, no stdout.
badshader=d/'bad.metal';raw=bytearray(shader.read_bytes());raw[0]^=1;badshader.write_bytes(raw)
rc,out=run('tamper-shader',[str(exe),str(fdir),str(badshader)],8);assert rc==2 and out=='' and 'pre-GPU SHA mismatch' in (r/'tamper-shader.err').read_text()
bad=d/'bad-fixtures';shutil.copytree(fdir,bad);p=bad/'aba.bpi';raw=bytearray(p.read_bytes());raw[-1]^=1;p.write_bytes(raw)
rc,out=run('tamper-packet',[str(exe),str(bad),str(shader)],8);assert rc==2 and out=='' and 'pre-GPU SHA mismatch' in (r/'tamper-packet.err').read_text()
rc,out=run('metal',[str(exe),str(fdir),str(shader)],60)
print(out,flush=True)
raw=[{'path':str(p.relative_to(d)),'bytes':p.stat().st_size,'sha256':h(p)} for p in sorted(list(r.iterdir())+list(fdir.iterdir()))]
(r/'receipt.json').write_text(json.dumps({'compiler_sha256':h(w),'verifier_sha256':h(Path(__file__).resolve()),'probe_sha256':h(exe),'source':expected,'records':records,'rows':raw,'scope':'own synthetic 8x6 Metal instanced render only; no visible display/default provider'},sort_keys=True,indent=2)+'\n')
assert rc==0
lines=out.splitlines();assert len(lines)==6 and lines[0].startswith('device=') and lines[-1]=='terminal fixtures=4 exact=1'
for pin,line in zip(pins,lines[1:-1]):
 assert line==f"{pin['case']} instances={pin['count']} runs={pin['runs']} rgb={pin['rgb_sha256']} mismatch=0 maxDelta=0 alphaPad=1 completed=1"
assert all(h(d/p)==v for p,v in expected.items())
