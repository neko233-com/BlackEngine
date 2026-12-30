#!/usr/bin/env python3
"""Explicit own synthetic Metal result → full existing CPU scene Pipeline."""
import argparse,hashlib,json,os,pathlib,platform,signal,subprocess,sys,tempfile
HERE=pathlib.Path(__file__).resolve().parent
# Reuse earlier exact reviewed patch parser, never duplicated provider source.
assert hashlib.sha256((HERE/'VerifySceneRasterCandidate.py').read_bytes()).hexdigest()=='007b1b4aea4c0193766ea75a1abfdde94516ec45bd3f5526a2659d2fd95675b4'
sys.dont_write_bytecode=True
from VerifySceneRasterCandidate import patch_files,sha,PREFIX

def main():
    p=argparse.ArgumentParser();p.add_argument('--compiler',required=True);p.add_argument('--source-root',required=True);p.add_argument('--run-own-metal',action='store_true');p.add_argument('--receipt',required=True);a=p.parse_args()
    assert a.run_own_metal and platform.system()=='Darwin' and platform.machine()=='arm64'
    root=pathlib.Path(a.source_root).resolve();compiler=pathlib.Path(a.compiler).resolve();receipt=pathlib.Path(a.receipt).resolve();assert not receipt.exists()
    manifest=HERE/'ScenePipelineCandidate.json';m=json.loads(manifest.read_bytes());assert m.get('engine_source_commit') and m.get('engine_source_tree');assert sha(compiler.read_bytes())==m['private_candidate_compiler_sha256']
    for name,digest in m['experiment_inputs'].items():assert sha((HERE/name).read_bytes())==digest
    old=patch_files((HERE/'ScenePreview.patch').read_bytes(),['GiSceneSession.wang','SceneProbe.wang']);new=patch_files((HERE/'ScenePipelinePreview.patch').read_bytes(),['ScenePipelineProbe.wang'])
    preview={PREFIX+'GiSceneSession.wang':old[PREFIX+'GiSceneSession.wang'],**new}
    assert sorted(preview)==sorted(row['path'] for row in m['files'] if row['path'].startswith(PREFIX))
    with tempfile.TemporaryDirectory(prefix='gi-own-metal-pipeline-') as tmp:
        t=pathlib.Path(tmp);(t/'home').mkdir();(t/'empty').mkdir();src=t/'source';src.mkdir()
        for row in m['files']:
            name=row['path'];rel=pathlib.Path(name);assert not rel.is_absolute() and '..' not in rel.parts
            if name in preview:raw=preview[name]
            else:
                f=root/rel;assert f.is_file() and not f.is_symlink();raw=f.read_bytes()
            assert len(raw)==row['bytes'] and sha(raw)==row['sha256'],rel
            dest=src/rel;dest.parent.mkdir(parents=True,exist_ok=True);assert not dest.exists();dest.write_bytes(raw)
        env={'CWANG':'0','PATH':str(t/'empty'),'HOME':str(t/'home'),'TMPDIR':str(t),'WANG_SANDBOX':str(t),'LC_ALL':'C'};records=[]
        def run(label,args,limit):
            q=subprocess.Popen([str(x) for x in args],cwd=src,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
            try:out,err=q.communicate(timeout=limit);code=q.returncode
            except subprocess.TimeoutExpired:
                try:os.killpg(q.pid,signal.SIGKILL)
                except ProcessLookupError:pass
                out,err=q.communicate(timeout=10);code=124
            assert len(out)<=2097152 and len(err)<=2097152
            records.append({'label':label,'exit':code,'stdout_sha256':sha(out),'stderr_sha256':sha(err),'stdout':out.decode(errors='replace'),'stderr':err.decode(errors='replace')})
            assert code==0,(label,code,out[-2000:],err[-2000:]);return out
        assert run('version',[compiler,'--version'],5).decode().strip()=='wang 1.1.0'
        entry=PREFIX+'ScenePipelineProbe.wang';strict=json.loads(run('strict',[compiler,'check',entry,'--ownership','--json'],30));assert strict['ok'] and strict['ownership']=='strict' and strict['diagnostics']==[]
        out=t/'native';run('build',[compiler,'build',entry,'--target','macos','--no-plugins','-o',out],60)
        binary=out/'ScenePipelineProbe';assert binary.is_file();actual=run('own-metal-pipeline',[binary],60);assert actual.decode().splitlines()==m['expected_stdout']
        q={'format':'blackengine-typed-gi-pipeline-preview/1','compiler_sha256':sha(compiler.read_bytes()),'manifest_sha256':sha(manifest.read_bytes()),'binary_sha256':sha(binary.read_bytes()),'records':records,'scope':'exact private candidate own synthetic Metal BGR to existing full CPU Scene Pipeline, two RGB3072 frames; no released provider or physical display/GPU raster'}
        with receipt.open('x') as f:f.write(json.dumps(q,sort_keys=True,indent=2)+'\n')
        print(json.dumps({'ok':True,'receipt_sha256':sha(receipt.read_bytes()),'scope':q['scope']},sort_keys=True))
if __name__=='__main__':main()
