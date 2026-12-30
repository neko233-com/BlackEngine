"""Developer-only materializer. Fixed fixture names/digests, bounded bytes.

Usage: python3 -I MaterializeGiMetalProof.py EXISTING_OWNED_PROOF_DIRECTORY
The directory must contain IntegerGi.metal and fixtures.out produced by the
two Wang emitters. New BGI/BGR outputs are created exclusively; no overwrite.
"""
from pathlib import Path
import hashlib,json,sys
def sha(b):return hashlib.sha256(b).hexdigest()
def main():
    assert len(sys.argv)==2
    given=Path(sys.argv[1]);root=given.resolve(strict=True)
    assert root.is_dir() and not given.is_symlink()
    here=Path(__file__).resolve().parent
    manifest=json.loads((here/'RealtimeGiMetalManifest.json').read_text())
    assert len(manifest)==13 and len({r['name'] for r in manifest})==13
    expect={r['name']:r for r in manifest}
    source=root/'IntegerGi.metal';stdout=root/'fixtures.out'
    assert source.is_file() and not source.is_symlink() and 0<source.stat().st_size<=32768
    assert sha(source.read_bytes())=='f9b161166411d4ffe4b01edd7c8e54e1302cfe8344053f0e2e8ea19f115cafef'
    assert stdout.is_file() and not stdout.is_symlink() and 0<stdout.stat().st_size<=1048576
    found={};lines=stdout.read_text().splitlines();assert len(lines)==13
    for line in lines:
        name,a,b=line.split(':');assert name in expect and name not in found
        request=bytes.fromhex(a);result=bytes.fromhex(b);row=expect[name]
        assert len(request)<=131648 and len(result)<=393288
        assert sha(request)==row['request_sha256'] and sha(result)==row['result_sha256']
        found[name]=(request,result)
    assert set(found)==set(expect)
    assert all(not (root/(n+ext)).exists() and not (root/(n+ext)).is_symlink() for n in found for ext in ('.bgi','.bgr'))
    for name,(req,res) in found.items():
        for ext,data in (('.bgi',req),('.bgr',res)):
            with open(root/(name+ext),'xb') as f:f.write(data)
    print('exact thirteen BGI1/BGR1 fixture pairs')
if __name__=='__main__':main()
