#!/usr/bin/env python3
"""Explicit developer-only own synthetic Metal proof; never a shipped runtime."""
import argparse,hashlib,json,os,pathlib,platform,signal,subprocess,tempfile
sha=lambda b:hashlib.sha256(b).hexdigest()
p=argparse.ArgumentParser();p.add_argument('--compiler',required=True);p.add_argument('--source-root',required=True);p.add_argument('--run-own-metal',action='store_true');p.add_argument('--receipt',required=True);a=p.parse_args()
assert a.run_own_metal and platform.system()=='Darwin' and platform.machine()=='arm64'
root=pathlib.Path(a.source_root).resolve();compiler=pathlib.Path(a.compiler).resolve();receipt=pathlib.Path(a.receipt).resolve();assert not receipt.exists()
manifest_path=pathlib.Path(__file__).with_name('SceneCandidate.json');m=json.loads(manifest_path.read_bytes());assert sha(compiler.read_bytes())==m['private_candidate_compiler_sha256']
expected=['scene revision=2 BGI16540=7112e0eda0fe8ec4d11c629bf6f87231bf711cf2bd7c636916e2edd386e0be47 BGR49224=d6acc99b908d909ecd705a0ab03a529ed41cadc200853cf241098977082a0b6e work=389120 actual Metal readback exact','scene revision=4 BGI16540=9b5cbba3c69af97d49480881e59839765533aaf9b5875d28dfb1128c82ede76e BGR49224=cc9f982ea31f7991a67729cf3384674efe10902ff6d0648b00ba4c78c53e718e work=389120 actual Metal readback exact','typed scene lifecycle read/discard/close PASS']
with tempfile.TemporaryDirectory(prefix='gi-own-metal-scene-') as tmp:
    t=pathlib.Path(tmp);(t/'home').mkdir();(t/'empty').mkdir();src=t/'source';src.mkdir()
    # Exactly two new-file hunks only. Materialize the reviewed preview
    # bytes in private scratch; no unsupported candidate .wang enters the
    # default engine source inventory or a user's checkout.
    patch_path=manifest_path.with_name('ScenePreview.patch');patch=patch_path.read_bytes();assert sha(patch)==m['preview_patch_sha256']
    lines=patch.decode().splitlines(keepends=True);preview={};at=0
    for name in ('GiSceneSession.wang','SceneProbe.wang'):
        rel='packages/BlackEngine-RealtimeGI/experiments/typed-scene/'+name
        assert lines[at:at+4]==[f'diff --git a/{rel} b/{rel}\n','new file mode 100644\n','--- /dev/null\n',f'+++ b/{rel}\n'];at+=4
        import re
        match=re.fullmatch(r'@@ -0,0 \+1,(\d+) @@\n',lines[at]);assert match;count=int(match.group(1));at+=1;assert 1<=count<=500 and at+count<=len(lines)
        body=lines[at:at+count];assert all(x.startswith('+') for x in body);preview[rel]=''.join(x[1:] for x in body).encode();at+=count
    assert at==len(lines)
    for row in m['files']:
        name=row['path'];rel=pathlib.Path(name);assert not rel.is_absolute() and '..' not in rel.parts
        if name in preview:raw=preview[name]
        else:
            f=root/rel;raw=f.read_bytes();assert not f.is_symlink()
        assert len(raw)==row['bytes'] and sha(raw)==row['sha256'],rel
        dest=src/rel;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(raw)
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
    entry='packages/BlackEngine-RealtimeGI/experiments/typed-scene/SceneProbe.wang';s=json.loads(run('strict',[compiler,'check',entry,'--ownership','--json'],30));assert s['ok'] and s['ownership']=='strict' and s['diagnostics']==[]
    out=t/'native';run('build',[compiler,'build',entry,'--target','macos','--no-plugins','-o',out],60)
    binary=out/'SceneProbe';assert binary.is_file();actual=run('own-metal',[binary],60);assert actual.decode().splitlines()==expected
    q={'format':'blackengine-typed-gi-scene-preview/1','compiler_sha256':sha(compiler.read_bytes()),'manifest_sha256':sha(manifest_path.read_bytes()),'binary_sha256':sha(binary.read_bytes()),'records':records,'scope':'exact private candidate own synthetic headless Metal, two readbacks and terminal discard/close; no released stock provider or display'}
    with receipt.open('x') as f:f.write(json.dumps(q,sort_keys=True,indent=2)+'\n')
    print(json.dumps({'ok':True,'receipt_sha256':sha(receipt.read_bytes()),'scope':q['scope']},sort_keys=True))
