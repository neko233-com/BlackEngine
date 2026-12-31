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
expected={'experiments/CanvasPixelPreview/PixelMixedTextureGlyph.test.wang': '5138a09ae0fa9c3a50100f57ed8b2c9382d9a4524e83f37e4a34f777817a0e6c', 'experiments/CanvasPixelPreview/PixelMixedTextureGlyphReference.py': '1fc3d3b578f925d397f235b3fddb7c308f2c797dd2ef4db4a7bf5a0ac0367ace', 'experiments/CanvasPixelPreview/ScaledTextureMetal/CanvasScaledTextureMetalProbe.m': '6ef0eb5e1c8018d94f4680031fc8ec214caf12c426aa4cad6bc2bd7ee9a1b673', 'experiments/CanvasPixelPreview/ScaledTextureMetal/TextureScaled.metal': 'c39b1dd0834b1662d3d9d38e8c1fda34a3c2e12103bdc945333cf46df181ffee', 'experiments/CanvasPixelPreview/ScaledTextureMetal/VerifyCanvasScaledTextureMetal.py': '224a8aab28d6c3ec170f3dc82248a7e78554725cfa092b7535385bf28750d05f', 'experiments/ParticleMetalPreview/ParticleInstances.metal': '165ab5baebd91b95e2b8933086bd1c64fa6912114cc857a3f3441e048186bb8a', 'src/core/Bmath.wang': 'e16bfd7f7926de497e30cde52ce34482ed6f80eff696075c0073777fbe7390f8', 'src/core/Deflate.wang': 'bfd1a2cee3dc564c9eb0857a3060db54427324b4420a2dff0e4c9630e132680a', 'src/core/Image.wang': '2568262abc44e6d81bfab7c1427179c8e1fad42f72a5612d80eb2ab21500fc01', 'src/core/Png.wang': 'babad627748b7f218e355ad0002d3df6bc2ce5855214cbb43b70d4732032e6f1', 'src/core/Scene.wang': '8eda4b157b6f1fa2445c19d84474693708d679477bd8ea5a5340a4ff5079245f', 'src/core/Texture.wang': '5e52aade2108f8126c09faca66f62e2b2b837123458f5a99a17c389a8662d5e8', 'src/core/TextureAstc.wang': '326d1f5f81805d42f4bdf3b405e279d3ad3cf68e7010028a5ac1b595792b67ef', 'src/core/TextureAstcColor.wang': '403c87cecc677134f43f2ba24f314e823a782297034ec3588a39b8b664338ab1', 'src/core/TextureAstcWeights.wang': '4b5dff7261db977c27c5da6ebcc03141a756b90e9f440907655ade56a70e698e', 'src/core/TextureBc.wang': 'bd08de00e0a866324dfd24aedd9ae24a985de61562917fcf90921f7424776ba9', 'src/core/TextureBc7.wang': '9f4a549e4f47a3dc0a0fb75b732ab84304658634a460d44e25291647acda24dc', 'src/core/TextureBc7Tables.wang': '9c7bb724bc85007824ff4f353a02a4ee8d29f1f5a1e7ed881799ba2bbc38f9ff', 'src/core/TextureEtc2.wang': 'fc8343869653256f9a0532d357aaaf4d9d622b0a220be189dcfb112d836a84a0', 'src/particles/PixelInstances.wang': 'e16e23a7015d6fc734ad23c653e93ae3a6471d3abc6649f3fb19f7f84e541f43', 'src/particles/Pool.wang': 'f6aa7b11b357ec753d9e5e1a58525ec3f123112f2a60901752f0ab44b6732e4c', 'src/particles/Sim.wang': 'ac98158ab3aa00f4892cd72867b353d20a12b17b00485393def878b4688d681f', 'src/render/AutoGi.wang': '548773a9a62099f7325348749388ca303a2512f49654068b4d3645b3ccf74826', 'src/render/Pipeline.wang': '84a6d9ea5812926014a057810152fdd858068911a6f393231442454647b2feb2', 'src/render/Raster.wang': 'cec6c8b038899cc4ecb2e83d8aee44bd77fc6248dc6934b28354ba61f97e237b', 'src/render/RealtimeGi.wang': 'ae1afccc7bf6aedfe8b508040d8b8d36e395c3e77bab76abe99a9d7e0d1dce66', 'src/render/RealtimeGiTransport.wang': '12d86ae3fa582bdf413b55c8af0cdae008526b840138b40cf758987cd1a96379', 'src/render/RealtimeGiWire.wang': '8893d8a21db678ab801c0d4df7fbdf8d6ce6be94851e2aad83de508f24e4c7ac', 'src/render/Shade.wang': '56687d7f05a2eada1f49ebc247faa776f023d1324dfbf86c54e511771a426e4f', 'src/render/Shadow.wang': 'bbdd9af60472840c13bffce155fbcc7bbfb1cc86a1a73fb7f6e0564158a98e35', 'src/ui/Batch.wang': '15dae8674475c6dbe041dad29f9812be823f275f09520d71e700502688e5d388', 'src/ui/Canvas.wang': 'dff6a27381a78a00d0dc76ddc70346b45cec694aa52408c79c517b8206345369', 'src/ui/CanvasFeedback.wang': '831a10b5b855073e763b90bf3c51e909f67dfb6b91f1657460e237de8477959d', 'src/ui/CanvasSystem.wang': '313786176e9867c7fad52b87ec6bfbf30aec678f37dba0ddc0fd4c4477e10f7d', 'src/ui/Event.wang': '03349437c5824a3427149fc007b7ef0b68bb774bcea6c3758968043d27033f20', 'src/ui/ModelView.wang': '6944e7b7ca1cd56ff83974842c2c911c620c66d34367bece5cd47da86a0082c4', 'src/ui/ProgressBar.wang': 'a6d9371558cdeb4f4f25bdd419b766d9002c3b727ea58964349605c20e95c140', 'src/ui/ScrollView.wang': 'b8872c6dae842a4823856a3dac0a1e860232c0a6ea1272d9f61fab5ad81f196e', 'src/ui/Text.wang': '23e51d5d3bd446d36b29a9b57a190fcc78c535f5cc60471402b841bbb37c10ad', 'experiments/CanvasPixelPreview/MixedTextureGlyphMetal/CanvasMixedTextureGlyphEmit.wang': '5e6eec5dc350b84b5ccd6b5b1466d7f3e64b86ce4e387d50cbff34394197b2a6', 'experiments/CanvasPixelPreview/MixedTextureGlyphMetal/GlyphMask.metal': '2aac22cbfd14fbe01dea9b498abde4d3d70e453f3ef7ad0196b4d16d188f0c0f', 'experiments/CanvasPixelPreview/MixedTextureGlyphMetal/CanvasMixedTextureGlyphMetalProbe.m': 'cd3774acb29edd1ba4a3ed0e93323012078fc90a1b0e5e38be56db569a7cd1e0'}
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
M=E+'MixedTextureGlyphMetal/'
pins=[
 ('glyph-under',3,1,'9332bef0240c3b68484076f96db829bda3829acfb98220db4b8471fcc2191654','9e97d70267a59312135aae52516a2fb7cf6bbbccc4e0e5d7e1e183b76ff0a526'),
 ('glyph-top',1,3,'191f0fd12c34b94fd38df424e1e273ee6781dccfd6ffd46d0c3fe6710beba4ac','058b042c6d1530b72d3d913245bd05ac2ec7f1373fc6770a5304657ba2759c13')]
path=M+'CanvasMixedTextureGlyphEmit.wang';rc,out=run('strict',[str(w),'check',path,'--ownership','--json']);v=json.loads(out);assert rc==0 and v['ok'] and v['ownership']=='strict' and not v['diagnostics'];print(v,flush=True)
rc,out=run('emit',[str(w),'run',path]);assert rc==0;lines=out.splitlines();assert len(lines)==2
rc,out=run('oracle',[sys.executable,E+'PixelMixedTextureGlyphReference.py'],8);assert rc==0;ref=[json.loads(l) for l in out.splitlines()];assert len(ref)==2
for frame,(pin,line,oracle) in enumerate(zip(pins,lines,ref),1):
 name,plantext,rgbtext,hit,below=line.split();packet=bytes.fromhex(plantext);rgb=bytes.fromhex(rgbtext)
 assert name==pin[0] and frame==oracle['frame'] and int(hit)==pin[1]==oracle['hit'] and int(below)==pin[2]==oracle['below'] and oracle['sample_counts']==[4,12,2]
 assert len(packet)==352 and H(packet)==pin[3]==oracle['packet_sha256'] and packet==bytes.fromhex(oracle['packet_hex'])
 assert len(rgb)==576 and H(rgb)==pin[4]==oracle['rgb_sha256'] and rgb==bytes.fromhex(oracle['rgb_hex'])
 for suff,data in [('cpt',packet),('rgb',rgb)]:
  with (fdir/(name+'.'+suff)).open('xb') as f:f.write(data)
# Maintainer-only SDK compiler, not a runtime or user C dependency.
dev=dict(os.environ,PATH='/usr/bin:/bin',LC_ALL='C');exe=d/'CanvasMixedTextureGlyphMetalProbe'
rc,_=run('compile',['/usr/bin/xcrun','clang','-fobjc-arc','-Wno-deprecated-declarations','-framework','Foundation','-framework','Metal',str(d/(M+'CanvasMixedTextureGlyphMetalProbe.m')),'-o',str(exe)],45,dev);assert rc==0
particle=d/'experiments/ParticleMetalPreview/ParticleInstances.metal';floor=d/(E+'ScaledTextureMetal/TextureScaled.metal');glyph=d/(M+'GlyphMask.metal')
def altered(src,target,index):
 b=bytearray(src.read_bytes());b[index]^=1
 with target.open('xb') as f:f.write(b)
badfloor=d/'bad-floor.metal';altered(floor,badfloor,0)
badglyph=d/'bad-glyph.metal';altered(glyph,badglyph,0)
badmask=d/'bad-mask';shutil.copytree(fdir,badmask);q=badmask/'glyph-under.cpt';raw=bytearray(q.read_bytes());raw[160]^=1;q.write_bytes(raw)
badpayload=d/'bad-payload';shutil.copytree(fdir,badpayload);q=badpayload/'glyph-under.cpt';raw=bytearray(q.read_bytes());raw[-1]^=1;q.write_bytes(raw)
for label,fixture,scaled,ink in [('tamper-mask',badmask,floor,glyph),('tamper-payload',badpayload,floor,glyph),('tamper-floor',fdir,badfloor,glyph),('tamper-glyph',fdir,floor,badglyph)]:
 rc,out=run(label,[str(exe),str(fixture),str(particle),str(scaled),str(ink)],8);assert rc==2 and out=='' and 'pre-GPU SHA mismatch' in (r/(label+'.err')).read_text()
rc,out=run('metal',[str(exe),str(fdir),str(particle),str(floor),str(glyph)],60);print(out,flush=True)
raw=[{'path':str(p.relative_to(d)),'bytes':p.stat().st_size,'sha256':h(p)} for p in sorted(list(r.iterdir())+list(fdir.iterdir())+list(badmask.iterdir())+list(badpayload.iterdir())+[badfloor,badglyph])]
(r/'receipt.json').write_text(json.dumps({'compiler_sha256':h(w),'verifier_sha256':h(Path(__file__).resolve()),'probe_sha256':h(exe),'source':expected,'records':records,'rows':raw,'scope':'own synthetic 16x12 CPT3 mixed existing instanced render + exact integer Q8 scaled image and new binary glyph mask ping-pong compute; no visible display/default provider or performance'},sort_keys=True,indent=2)+'\n')
assert rc==0
lines=out.splitlines();assert len(lines)==5 and lines[0].startswith('device=') and lines[1]=='roundtrip rgbaBytesEach=768 distinctValues=256 image=1 glyph=1 pad=1 completed=1' and lines[-1]=='terminal fixtures=2 exact=1'
for pin,line in zip(pins,lines[2:-1]):
 assert line==f"{pin[0]} instances=2 imagePasses=1 glyphPasses=1 runs=4 rgb={pin[4]} mismatch=0 maxDelta=0 alphaPad=1 completed=1"
assert all(h(d/p)==v for p,v in expected.items())
