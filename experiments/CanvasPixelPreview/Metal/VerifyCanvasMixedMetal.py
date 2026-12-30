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
expected={'src/ui/CanvasSystem.wang': '0795b7120e1abcccd4af771f5c2547964cbf5fb7a2e8db0570681a24f0c2c674', 'src/core/Bmath.wang': 'e16bfd7f7926de497e30cde52ce34482ed6f80eff696075c0073777fbe7390f8', 'src/core/Image.wang': '2568262abc44e6d81bfab7c1427179c8e1fad42f72a5612d80eb2ab21500fc01', 'src/ui/ModelView.wang': '6944e7b7ca1cd56ff83974842c2c911c620c66d34367bece5cd47da86a0082c4', 'src/ui/ProgressBar.wang': 'a6d9371558cdeb4f4f25bdd419b766d9002c3b727ea58964349605c20e95c140', 'src/ui/Canvas.wang': 'dff6a27381a78a00d0dc76ddc70346b45cec694aa52408c79c517b8206345369', 'src/ui/Batch.wang': '161ccbd869d7b3660057d65fa0dad6de28846c60a2f389b55f246e17a7ff416d', 'src/ui/Event.wang': '03349437c5824a3427149fc007b7ef0b68bb774bcea6c3758968043d27033f20', 'src/ui/CanvasFeedback.wang': '831a10b5b855073e763b90bf3c51e909f67dfb6b91f1657460e237de8477959d', 'src/ui/ScrollView.wang': 'b8872c6dae842a4823856a3dac0a1e860232c0a6ea1272d9f61fab5ad81f196e', 'src/ui/Text.wang': '23e51d5d3bd446d36b29a9b57a190fcc78c535f5cc60471402b841bbb37c10ad', 'src/particles/Pool.wang': 'f6aa7b11b357ec753d9e5e1a58525ec3f123112f2a60901752f0ab44b6732e4c', 'src/particles/Sim.wang': 'ac98158ab3aa00f4892cd72867b353d20a12b17b00485393def878b4688d681f', 'src/core/Png.wang': 'babad627748b7f218e355ad0002d3df6bc2ce5855214cbb43b70d4732032e6f1', 'src/core/Scene.wang': '8eda4b157b6f1fa2445c19d84474693708d679477bd8ea5a5340a4ff5079245f', 'src/render/Pipeline.wang': '84a6d9ea5812926014a057810152fdd858068911a6f393231442454647b2feb2', 'src/core/Deflate.wang': 'bfd1a2cee3dc564c9eb0857a3060db54427324b4420a2dff0e4c9630e132680a', 'src/core/Texture.wang': '5e52aade2108f8126c09faca66f62e2b2b837123458f5a99a17c389a8662d5e8', 'src/render/Raster.wang': 'cec6c8b038899cc4ecb2e83d8aee44bd77fc6248dc6934b28354ba61f97e237b', 'src/render/Shade.wang': '56687d7f05a2eada1f49ebc247faa776f023d1324dfbf86c54e511771a426e4f', 'src/render/Shadow.wang': 'bbdd9af60472840c13bffce155fbcc7bbfb1cc86a1a73fb7f6e0564158a98e35', 'src/render/AutoGi.wang': '548773a9a62099f7325348749388ca303a2512f49654068b4d3645b3ccf74826', 'src/render/RealtimeGiWire.wang': '8893d8a21db678ab801c0d4df7fbdf8d6ce6be94851e2aad83de508f24e4c7ac', 'src/core/TextureBc.wang': 'bd08de00e0a866324dfd24aedd9ae24a985de61562917fcf90921f7424776ba9', 'src/core/TextureBc7.wang': '9f4a549e4f47a3dc0a0fb75b732ab84304658634a460d44e25291647acda24dc', 'src/core/TextureEtc2.wang': 'fc8343869653256f9a0532d357aaaf4d9d622b0a220be189dcfb112d836a84a0', 'src/core/TextureAstc.wang': '326d1f5f81805d42f4bdf3b405e279d3ad3cf68e7010028a5ac1b595792b67ef', 'src/render/RealtimeGi.wang': 'ae1afccc7bf6aedfe8b508040d8b8d36e395c3e77bab76abe99a9d7e0d1dce66', 'src/render/RealtimeGiTransport.wang': '12d86ae3fa582bdf413b55c8af0cdae008526b840138b40cf758987cd1a96379', 'src/core/TextureBc7Tables.wang': '9c7bb724bc85007824ff4f353a02a4ee8d29f1f5a1e7ed881799ba2bbc38f9ff', 'src/core/TextureAstcWeights.wang': '4b5dff7261db977c27c5da6ebcc03141a756b90e9f440907655ade56a70e698e', 'src/core/TextureAstcColor.wang': '403c87cecc677134f43f2ba24f314e823a782297034ec3588a39b8b664338ab1', 'src/particles/PixelInstances.wang': '03ea1d7158eb8237d8522eb75a76ece30ee230bbe9f9f5e2860e3b7a1e6decab', 'experiments/CanvasPixelPreview/CanvasPixelPreview.wang': 'b7610ed94a0bdfff14b0413e64aed3fb7144509027529ff7b3a4eb8645678ef0', 'experiments/CanvasPixelPreview/CanvasPixelReference.py': '27333c503f36292dd39e8d6e927e2eefb13c131686e8e0d3550505a642b4884f', 'experiments/CanvasPixelPreview/Metal/CanvasMixedEmit.wang': '41151d5e071e25ecc3e751cd6ee4254271a424aa71a11ef04ac64a1720707020', 'experiments/CanvasPixelPreview/Metal/CanvasMixedMetalManifest.json': 'c7bc5f31c69c90ced4de038df126c99133907e2da109427f0d7b6871d23b2968', 'experiments/CanvasPixelPreview/Metal/CanvasMixedMetalProbe.m': '389ac2082a438fb439827422d25bebd47602607f5f9a83b6e7e15c4db51efacc', 'experiments/ParticleMetalPreview/ParticleInstances.metal': '165ab5baebd91b95e2b8933086bd1c64fa6912114cc857a3f3441e048186bb8a'}
orig={k:repo/k for k in expected}
contents={}
for k,path in orig.items():
 assert path.is_file() and path.stat().st_size<=1048576
 data=path.read_bytes();assert H(data)==expected[k],k;contents[k]=data
# No output, compilation or device effects until all exact source bytes pass.
if os.getloadavg()[0]>=5:raise SystemExit('load cap before effects')
d.mkdir(mode=0o700)
for k,data in contents.items():
 path=d/k;path.parent.mkdir(parents=True,exist_ok=True)
 with path.open('xb') as f:f.write(data)
for n in ['home','empty','wang-home']:(d/n).mkdir(exist_ok=True)
r=d/'receipts';r.mkdir();fdir=d/'fixtures';fdir.mkdir()
env=dict(os.environ,CWANG='0',HOME=str(d/'home'),WANG_HOME=str(d/'wang-home'),WANG_SANDBOX=str(d),LC_ALL='C',PATH=str(d/'empty'),GIT_ALLOW_PROTOCOL='')
records=[]
def run(label,cmd,seconds=30,e=env):
 if os.getloadavg()[0]>=5:raise SystemExit('load cap before process')
 with (r/(label+'.out')).open('xb') as o,(r/(label+'.err')).open('xb') as err:
  p=subprocess.Popen(cmd,cwd=d,env=e,stdout=o,stderr=err,start_new_session=True)
  try: rc=p.wait(seconds)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait();rc=124
 print(label,rc,flush=True);records.append({'label':label,'exit':rc})
 return rc,(r/(label+'.out')).read_text()
E='experiments/CanvasPixelPreview/'
M=E+'Metal/'
manifest=json.loads((d/(M+'CanvasMixedMetalManifest.json')).read_bytes());pins=manifest['fixtures'];assert len(pins)==2 and [p['case'] for p in pins]==['front','back']
shader=d/'experiments/ParticleMetalPreview/ParticleInstances.metal'
assert manifest['shader_bytes']==shader.stat().st_size and manifest['shader_sha256']==h(shader)
path=M+'CanvasMixedEmit.wang';rc,out=run('strict',[str(w),'check',path,'--ownership','--json']);q=json.loads(out);assert rc==0 and q['ok'] and q['ownership']=='strict' and not q['diagnostics'];print(q,flush=True)
rc,out=run('emit',[str(w),'run',path]);assert rc==0;lines=out.splitlines();assert len(lines)==2
rc,out=run('oracle',[sys.executable,E+'CanvasPixelReference.py'],8);assert rc==0;ref=[json.loads(l) for l in out.splitlines()];assert len(ref)==2
for pin,line,oracle in zip(pins,lines,ref):
 name,plantext,rgbtext,hit=line.split();packet=bytes.fromhex(plantext);rgb=bytes.fromhex(rgbtext)
 assert name==pin['case']==oracle['case'] and int(hit)==pin['hit']==oracle['hit'] and oracle['frame']==pin['frame']
 assert len(packet)==pin['bytes'] and H(packet)==pin['plan_sha256']==oracle['plan_sha256'] and packet==bytes.fromhex(oracle['plan_hex'])
 assert len(rgb)==192 and H(rgb)==pin['rgb_sha256']==oracle['rgb_sha256'] and rgb==bytes.fromhex(oracle['rgb_hex'])
 for suffix,data in [('cmp',packet),('rgb',rgb)]:
  with (fdir/(name+'.'+suffix)).open('xb') as f:f.write(data)
# Explicit developer-only SDK compiler. No runtime C usage, no user compiler setting change.
dev=dict(os.environ,PATH='/usr/bin:/bin',LC_ALL='C');exe=d/'CanvasMixedMetalProbe'
rc,_=run('compile',['/usr/bin/xcrun','clang','-fobjc-arc','-Wno-deprecated-declarations','-framework','Foundation','-framework','Metal',str(d/(M+'CanvasMixedMetalProbe.m')),'-o',str(exe)],45,dev);assert rc==0
shader=d/'experiments/ParticleMetalPreview/ParticleInstances.metal'
# Both same-size tamper cases fail before GPU device creation, no stdout.
badshader=d/'bad.metal';raw=bytearray(shader.read_bytes());raw[0]^=1;badshader.write_bytes(raw)
rc,out=run('tamper-shader',[str(exe),str(fdir),str(badshader)],8);assert rc==2 and out=='' and 'pre-GPU SHA mismatch' in (r/'tamper-shader.err').read_text()
bad=d/'bad-fixtures';shutil.copytree(fdir,bad);p=bad/'front.cmp';raw=bytearray(p.read_bytes());raw[-1]^=1;p.write_bytes(raw)
rc,out=run('tamper-packet',[str(exe),str(bad),str(shader)],8);assert rc==2 and out=='' and 'pre-GPU SHA mismatch' in (r/'tamper-packet.err').read_text()
rc,out=run('metal',[str(exe),str(fdir),str(shader)],60)
print(out,flush=True)
raw=[{'path':str(p.relative_to(d)),'bytes':p.stat().st_size,'sha256':h(p)} for p in sorted(list(r.iterdir())+list(fdir.iterdir()))]
(r/'receipt.json').write_text(json.dumps({'compiler_sha256':h(w),'verifier_sha256':h(Path(__file__).resolve()),'probe_sha256':h(exe),'source':expected,'records':records,'rows':raw,'scope':'own synthetic 8x8 mixed Canvas CMP1 Metal instanced render only; no visible display/default provider or performance'},sort_keys=True,indent=2)+'\n')
assert rc==0
lines=out.splitlines();assert len(lines)==4 and lines[0].startswith('device=') and lines[-1]=='terminal fixtures=2 exact=1'
for pin,line in zip(pins,lines[1:-1]):
 assert line==f"{pin['case']} instances={pin['count']} runs={pin['runs']} rgb={pin['rgb_sha256']} mismatch=0 maxDelta=0 alphaPad=1 completed=1"
assert all(h(d/p)==v for p,v in expected.items())
