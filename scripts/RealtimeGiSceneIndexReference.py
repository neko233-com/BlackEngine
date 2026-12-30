#!/usr/bin/env python3
"""Independent analytical shell and closed-AABB index witness, not a voxelizer."""
from itertools import product
from collections import Counter
from struct import pack
import hashlib,json
T=8
# Axis-aligned box surfaces. Every quad consists of two triangles sharing
# its whole coordinate-axis AABB; no Wang mesh or sample algorithm used.
def boxes(center):
    lo=(center-2,3,3);hi=(center+2,5,5)
    for fixed in range(3):
        for side in (0,1):
            a=list(lo);b=list(hi);a[fixed]=b[fixed]=(lo,hi)[side][fixed]
            yield a,b;yield a,b
def counts(center,nx=2,ny=2,nz=2):
    out=Counter()
    for a,b in boxes(center):
        for x,y,z in product(range(nx),range(ny),range(nz)):
            k=(x,y,z)
            if all(a[i] <= (k[i]+1)*T and b[i] >= k[i]*T for i in range(3)):out[k]+=1
    return out
def payload(center,tx,material):
    lo=(center-2,3,3);hi=(center+2,5,5);raw=bytearray()
    for z,y,x in product(range(T),repeat=3):
        p=(tx*T+x,y,z)
        shell=all(lo[i]<=p[i]<=hi[i] for i in range(3)) and any(p[i] in (lo[i],hi[i]) for i in range(3))
        raw+=pack('<I',material if shell else 0)
    return bytes(raw)
a=counts(8);b=counts(12);c=counts(10)
assert a[(0,0,0)]==a[(1,0,0)]==10 and sum(a.values())==20
assert b[(0,0,0)]==0 and b[(1,0,0)]==12 and sum(b.values())==12
assert c[(0,0,0)]==10 and c[(1,0,0)]==12 and sum(c.values())==22
sha=lambda v:hashlib.sha256(v).hexdigest()
print(json.dumps({'initial_total':20,'initial_tile_refs':[10,10],'moved_total':12,'closed_plane_total':22,'closed_plane_tile_refs':[10,12],'overlap_total':24,'before_left':sha(payload(8,0,0x110033ff)),'before_right':sha(payload(8,1,0x110033ff)),'overlap_right':sha(payload(12,1,0x11ffaa00)),'closed_plane_left':sha(payload(10,0,0x110033ff)),'empty':sha(bytes(2048))},sort_keys=True))
