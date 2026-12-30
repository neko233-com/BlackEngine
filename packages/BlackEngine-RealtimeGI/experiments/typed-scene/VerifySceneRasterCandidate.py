#!/usr/bin/env python3
"""Explicit candidate-only own synthetic Metal-to-current CPU raster proof."""
import argparse,hashlib,json,os,pathlib,platform,re,signal,subprocess,tempfile
sha=lambda b:hashlib.sha256(b).hexdigest()
HERE=pathlib.Path(__file__).resolve().parent
PREFIX='packages/BlackEngine-RealtimeGI/experiments/typed-scene/'

def patch_files(raw,names):
    lines=raw.decode().splitlines(keepends=True);result={};at=0
    for name in names:
        rel=PREFIX+name
        assert lines[at:at+4]==[f'diff --git a/{rel} b/{rel}\n','new file mode 100644\n','--- /dev/null\n',f'+++ b/{rel}\n'];at+=4
        match=re.fullmatch(r'@@ -0,0 \+1,(\d+) @@\n',lines[at]);assert match;count=int(match.group(1));at+=1;assert 1<=count<=500 and at+count<=len(lines)
        body=lines[at:at+count];assert all(line.startswith('+') for line in body);result[rel]=''.join(line[1:] for line in body).encode();at+=count
    assert at==len(lines);return result

def main():
    p=argparse.ArgumentParser();p.add_argument('--compiler',required=True);p.add_argument('--source-root',required=True);p.add_argument('--run-own-metal',action='store_true');p.add_argument('--receipt',required=True);a=p.parse_args()
    assert a.run_own_metal and platform.system()=='Darwin' and platform.machine()=='arm64'
    root=pathlib.Path(a.source_root).resolve();compiler=pathlib.Path(a.compiler).resolve();receipt=pathlib.Path(a.receipt).resolve();assert not receipt.exists()
    manifest=HERE/'SceneRasterCandidate.json';m=json.loads(manifest.read_bytes());assert sha(compiler.read_bytes())==m['private_candidate_compiler_sha256']
    for name,digest in m['experiment_inputs'].items():assert sha((HERE/name).read_bytes())==digest
    old=patch_files((HERE/'ScenePreview.patch').read_bytes(),['GiSceneSession.wang','SceneProbe.wang']);new=patch_files((HERE/'SceneRasterPreview.patch').read_bytes(),['SceneRasterProbe.wang'])
    preview={PREFIX+'GiSceneSession.wang':old[PREFIX+'GiSceneSession.wang'],**new}
    assert sorted(preview)==sorted(row['path'] for row in m['files'] if row['path'].startswith(PREFIX))
    with tempfile.TemporaryDirectory(prefix='gi-own-metal-raster-') as tmp:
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
        entry=PREFIX+'SceneRasterProbe.wang';strict=json.loads(run('strict',[compiler,'check',entry,'--ownership','--json'],30));assert strict['ok'] and strict['ownership']=='strict' and strict['diagnostics']==[]
        out=t/'native';run('build',[compiler,'build',entry,'--target','macos','--no-plugins','-o',out],60)
        binary=out/'SceneRasterProbe';assert binary.is_file();actual=run('own-metal-raster',[binary],60);assert actual.decode().splitlines()==m['expected_stdout']
        q={'format':'blackengine-typed-gi-raster-preview/1','compiler_sha256':sha(compiler.read_bytes()),'manifest_sha256':sha(manifest.read_bytes()),'binary_sha256':sha(binary.read_bytes()),'records':records,'scope':'exact private candidate own synthetic Metal BGR to common CPU raster, two RGB8 images; no released provider, physical display or full scene renderer'}
        with receipt.open('x') as f:f.write(json.dumps(q,sort_keys=True,indent=2)+'\n')
        print(json.dumps({'ok':True,'receipt_sha256':sha(receipt.read_bytes()),'scope':q['scope']},sort_keys=True))
if __name__=='__main__':main()
