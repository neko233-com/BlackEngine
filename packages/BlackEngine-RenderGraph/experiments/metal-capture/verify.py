#!/usr/bin/env python3
"""Optional maintainer-only synthetic own-target Apple Metal witness.
No network, no GUI/Desktop capture, no user/runtime use."""
import argparse,hashlib,json,os,pathlib,platform,re,signal,subprocess,tempfile
here=pathlib.Path(__file__).resolve().parent
def digest(b):return hashlib.sha256(b).hexdigest()
def run(args,*,cwd,timeout,env=None):
    p=subprocess.Popen(args,cwd=cwd,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,start_new_session=True)
    try:out,err=p.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(p.pid,signal.SIGKILL);p.communicate();raise
    if p.returncode:raise RuntimeError(f'failed ({p.returncode}): {err[:2000]!r}')
    assert len(out)<=65536 and len(err)<=65536
    return out,err
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--maintainer',action='store_true',required=True)
    parser.add_argument('--wang-source',type=pathlib.Path,required=True,help='existing authorized local Wang Git repo with exact source commit')
    args=parser.parse_args()
    assert platform.system()=='Darwin' and platform.machine()=='arm64'
    repo=args.wang_source.resolve(strict=True)
    meta=json.loads((here/'CaptureReceipt.json').read_text())
    assert meta['base_commit']=='5d81089b5d613349f112ca504d4e123512fcfdea'
    assert digest((here/'MetalCapturePreview.patch').read_bytes())==meta['patch_sha256']
    assert digest((here/'CaptureProbe.m').read_bytes())==meta['probe_source_sha256']
    with tempfile.TemporaryDirectory(prefix='wang-owned-capture-preview-') as td:
        root=pathlib.Path(td);os.chmod(root,0o700)
        for name,key in [('GuiMetalProvider.m','base_gui_source_sha256'),('GuiMetalProvider.h','base_gui_header_sha256')]:
            data,_=run(['/usr/bin/git','-C',str(repo),'show',meta['base_commit']+':crates/wang-aot/src/'+name],cwd=root,timeout=15)
            assert digest(data)==meta[key];(root/name).write_bytes(data)
        patch=str(here/'MetalCapturePreview.patch')
        run(['/usr/bin/git','apply','--check',patch],cwd=root,timeout=10)
        run(['/usr/bin/git','apply',patch],cwd=root,timeout=10)
        for name,expected in meta['patched_sources'].items():assert digest((root/name).read_bytes())==expected
        (root/'CaptureProbe.m').write_bytes((here/'CaptureProbe.m').read_bytes())
        home=root/'home';home.mkdir()
        exe=root/'CaptureProbe'
        run(['/usr/bin/clang','-arch','arm64','-mmacosx-version-min=12.0','-fobjc-arc','-O2','-Werror',str(root/'CaptureProbe.m'),'-framework','Foundation','-framework','Metal','-o',str(exe)],cwd=root,timeout=30)
        out,err=run([str(exe)],cwd=root,timeout=40,env={'HOME':str(home),'PATH':'','CWANG':'0'})
        lines=out.decode().splitlines();assert not err
        assert len(lines)==6
        assert re.fullmatch(r'actual capture enqueue_ns=\d+',lines[0]) and re.fullmatch(r'actual capture enqueue_ns=\d+',lines[1])
        assert lines[2]=='actual two retained committed Metal targets, ordered fences, exact padded RGBA PASS'
        assert re.fullmatch(r'actual capture enqueue_ns=\d+',lines[3]) and re.fullmatch(r'actual capture enqueue_ns=\d+',lines[4])
        assert lines[5]=='actual owner-exit retirement, bounded slot reallocation, terminal discard PASS'
        print(out.decode(),end='');print(json.dumps({'actual_exit':0,'stdout_sha256':digest(out),'binary_sha256':digest(exe.read_bytes()),'scope':'synthetic own offscreen Metal capture only'},sort_keys=True))
if __name__=='__main__':main()
