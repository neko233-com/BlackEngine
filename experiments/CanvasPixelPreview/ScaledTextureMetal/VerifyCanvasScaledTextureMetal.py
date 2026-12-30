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
expected={'src/ui/CanvasSystem.wang': 'a3fb02413c4bf7452ec4391eeee533a24b5d57fa5fae88cd00fe6b5fff48221d', 'src/core/Bmath.wang': 'e16bfd7f7926de497e30cde52ce34482ed6f80eff696075c0073777fbe7390f8', 'src/core/Image.wang': '2568262abc44e6d81bfab7c1427179c8e1fad42f72a5612d80eb2ab21500fc01', 'src/ui/ModelView.wang': '6944e7b7ca1cd56ff83974842c2c911c620c66d34367bece5cd47da86a0082c4', 'src/ui/ProgressBar.wang': 'a6d9371558cdeb4f4f25bdd419b766d9002c3b727ea58964349605c20e95c140', 'src/ui/Canvas.wang': 'dff6a27381a78a00d0dc76ddc70346b45cec694aa52408c79c517b8206345369', 'src/ui/Batch.wang': '62b741f8ffc2e0fcd2abde6eea60c8a603d64b401de837c0e11ed71ca92ebb35', 'src/ui/Event.wang': '03349437c5824a3427149fc007b7ef0b68bb774bcea6c3758968043d27033f20', 'src/ui/CanvasFeedback.wang': '831a10b5b855073e763b90bf3c51e909f67dfb6b91f1657460e237de8477959d', 'src/ui/ScrollView.wang': 'b8872c6dae842a4823856a3dac0a1e860232c0a6ea1272d9f61fab5ad81f196e', 'src/ui/Text.wang': '23e51d5d3bd446d36b29a9b57a190fcc78c535f5cc60471402b841bbb37c10ad', 'src/particles/Pool.wang': 'f6aa7b11b357ec753d9e5e1a58525ec3f123112f2a60901752f0ab44b6732e4c', 'src/particles/Sim.wang': 'ac98158ab3aa00f4892cd72867b353d20a12b17b00485393def878b4688d681f', 'src/core/Png.wang': 'babad627748b7f218e355ad0002d3df6bc2ce5855214cbb43b70d4732032e6f1', 'src/core/Scene.wang': '8eda4b157b6f1fa2445c19d84474693708d679477bd8ea5a5340a4ff5079245f', 'src/render/Pipeline.wang': '84a6d9ea5812926014a057810152fdd858068911a6f393231442454647b2feb2', 'src/core/Deflate.wang': 'bfd1a2cee3dc564c9eb0857a3060db54427324b4420a2dff0e4c9630e132680a', 'src/core/Texture.wang': '5e52aade2108f8126c09faca66f62e2b2b837123458f5a99a17c389a8662d5e8', 'src/render/Raster.wang': 'cec6c8b038899cc4ecb2e83d8aee44bd77fc6248dc6934b28354ba61f97e237b', 'src/render/Shade.wang': '56687d7f05a2eada1f49ebc247faa776f023d1324dfbf86c54e511771a426e4f', 'src/render/Shadow.wang': 'bbdd9af60472840c13bffce155fbcc7bbfb1cc86a1a73fb7f6e0564158a98e35', 'src/render/AutoGi.wang': '548773a9a62099f7325348749388ca303a2512f49654068b4d3645b3ccf74826', 'src/render/RealtimeGiWire.wang': '8893d8a21db678ab801c0d4df7fbdf8d6ce6be94851e2aad83de508f24e4c7ac', 'src/core/TextureBc.wang': 'bd08de00e0a866324dfd24aedd9ae24a985de61562917fcf90921f7424776ba9', 'src/core/TextureBc7.wang': '9f4a549e4f47a3dc0a0fb75b732ab84304658634a460d44e25291647acda24dc', 'src/core/TextureEtc2.wang': 'fc8343869653256f9a0532d357aaaf4d9d622b0a220be189dcfb112d836a84a0', 'src/core/TextureAstc.wang': '326d1f5f81805d42f4bdf3b405e279d3ad3cf68e7010028a5ac1b595792b67ef', 'src/render/RealtimeGi.wang': 'ae1afccc7bf6aedfe8b508040d8b8d36e395c3e77bab76abe99a9d7e0d1dce66', 'src/render/RealtimeGiTransport.wang': '12d86ae3fa582bdf413b55c8af0cdae008526b840138b40cf758987cd1a96379', 'src/core/TextureBc7Tables.wang': '9c7bb724bc85007824ff4f353a02a4ee8d29f1f5a1e7ed881799ba2bbc38f9ff', 'src/core/TextureAstcWeights.wang': '4b5dff7261db977c27c5da6ebcc03141a756b90e9f440907655ade56a70e698e', 'src/core/TextureAstcColor.wang': '403c87cecc677134f43f2ba24f314e823a782297034ec3588a39b8b664338ab1', 'src/particles/PixelInstances.wang': '03ea1d7158eb8237d8522eb75a76ece30ee230bbe9f9f5e2860e3b7a1e6decab', 'experiments/CanvasPixelPreview/PixelScaledTextureReference.py': 'a2f06fa0f64eecd8775f033e5c8991233ad5f1ddad9be164d172e324bdf9929a', 'experiments/ParticleMetalPreview/ParticleInstances.metal': '165ab5baebd91b95e2b8933086bd1c64fa6912114cc857a3f3441e048186bb8a', 'experiments/CanvasPixelPreview/ScaledTextureMetal/CanvasScaledTextureEmit.wang': '90c783112f55eefe4c23998e4513cf35555b923a26f0c954b5783767b6641e05', 'experiments/CanvasPixelPreview/ScaledTextureMetal/TextureScaled.metal': 'c39b1dd0834b1662d3d9d38e8c1fda34a3c2e12103bdc945333cf46df181ffee', 'experiments/CanvasPixelPreview/ScaledTextureMetal/CanvasScaledTextureMetalProbe.m': '6ef0eb5e1c8018d94f4680031fc8ec214caf12c426aa4cad6bc2bd7ee9a1b673'}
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
M=E+'ScaledTextureMetal/'
pins=[
 ('image-top',1,'44e518ba129fe10a707aee4338598d3c6a763842d81419c037add357ab2da263','af189fedc64d13c352822acd3db60d3440ae5cb14f21b0bab57cd671bc3a8359'),
 ('back-top',0,'6309b1f963f27f2d7217d408908fc130f16094619a4e370113d19930116087c5','689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2')]
path=M+'CanvasScaledTextureEmit.wang';rc,out=run('strict',[str(w),'check',path,'--ownership','--json']);v=json.loads(out);assert rc==0 and v['ok'] and v['ownership']=='strict' and not v['diagnostics'];print(v,flush=True)
rc,out=run('emit',[str(w),'run',path]);assert rc==0;lines=out.splitlines();assert len(lines)==2
rc,out=run('oracle',[sys.executable,E+'PixelScaledTextureReference.py'],8);assert rc==0;ref=[json.loads(l) for l in out.splitlines()];assert len(ref)==2
for pin,line,oracle in zip(pins,lines,ref):
 name,plantext,rgbtext,hit=line.split();packet=bytes.fromhex(plantext);rgb=bytes.fromhex(rgbtext)
 assert name==pin[0]==oracle['case'] and int(hit)==pin[1]==oracle['hit']
 assert len(packet)==280 and H(packet)==pin[2]==oracle['packet_sha256'] and packet==bytes.fromhex(oracle['packet_hex'])
 assert len(rgb)==192 and H(rgb)==pin[3]==oracle['rgb_sha256'] and rgb==bytes.fromhex(oracle['rgb_hex'])
 for suff,data in [('cpt',packet),('rgb',rgb)]:
  with (fdir/(name+'.'+suff)).open('xb') as f:f.write(data)
# Maintainer-only SDK compiler, not a runtime or user C dependency.
dev=dict(os.environ,PATH='/usr/bin:/bin',LC_ALL='C');exe=d/'CanvasScaledTextureMetalProbe'
rc,_=run('compile',['/usr/bin/xcrun','clang','-fobjc-arc','-Wno-deprecated-declarations','-framework','Foundation','-framework','Metal',str(d/(M+'CanvasScaledTextureMetalProbe.m')),'-o',str(exe)],45,dev);assert rc==0
particle=d/'experiments/ParticleMetalPreview/ParticleInstances.metal';floor=d/(M+'TextureScaled.metal')
def altered(src,target,index):
 b=bytearray(src.read_bytes());b[index]^=1
 with target.open('xb') as f:f.write(b)
badparticle=d/'bad-particle.metal';altered(particle,badparticle,0)
badfloor=d/'bad-floor.metal';altered(floor,badfloor,0)
bad=d/'bad-fixtures';shutil.copytree(fdir,bad);p=bad/'image-top.cpt';raw=bytearray(p.read_bytes());raw[-1]^=1;p.write_bytes(raw)
for label,fixture,a,b in [('tamper-particle',fdir,badparticle,floor),('tamper-floor',fdir,particle,badfloor),('tamper-payload',bad,particle,floor)]:
 rc,out=run(label,[str(exe),str(fixture),str(a),str(b)],8);assert rc==2 and out=='' and 'pre-GPU SHA mismatch' in (r/(label+'.err')).read_text()
rc,out=run('metal',[str(exe),str(fdir),str(particle),str(floor)],60);print(out,flush=True)
raw=[{'path':str(p.relative_to(d)),'bytes':p.stat().st_size,'sha256':h(p)} for p in sorted(list(r.iterdir())+list(fdir.iterdir()))]
(r/'receipt.json').write_text(json.dumps({'compiler_sha256':h(w),'verifier_sha256':h(Path(__file__).resolve()),'probe_sha256':h(exe),'source':expected,'records':records,'rows':raw,'scope':'own synthetic 8x8 CPT2 mixed existing instanced render + exact integer Q8 scaled image ping-pong compute; no visible display/default provider or performance'},sort_keys=True,indent=2)+'\n')
assert rc==0
lines=out.splitlines();assert len(lines)==5 and lines[0].startswith('device=') and lines[1]=='roundtrip rgbaBytes=256 exact=1 pad=1 completed=1' and lines[-1]=='terminal fixtures=2 exact=1'
for pin,line in zip(pins,lines[2:-1]):
 assert line==f"{pin[0]} instances=2 imagePasses=1 runs=3 rgb={pin[3]} mismatch=0 maxDelta=0 alphaPad=1 completed=1"
assert all(h(d/p)==v for p,v in expected.items())
