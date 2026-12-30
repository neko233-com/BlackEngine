#!/usr/bin/env python3
"""Independent numeric geometry, analytic point and six-cardinal diffuse BGI/BGR oracle."""
from itertools import product
from struct import pack
from hashlib import sha256
import json
N=16;CELLS=N**3;STEPS=5;BOUNCES=2;WORK=CELLS*(6*STEPS*BOUNCES+7*STEPS);SKY=(64,32,16);POINT=(2,4,4);ENERGY=(0,512,0);RADIUS=3
D=((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1));CELLS_ORDER=[(x,y,z) for z,y,x in product(range(N),repeat=3)]
u32=lambda *v:pack('<'+'I'*len(v),*v)
inside=lambda p:all(0<=x<N for x in p)
clamp=lambda q:min(1048575,max(0,q))
def build(center):
    def solid(p):
        x,y,z=p;return center-2<=x<=center+2 and 3<=y<=5 and 3<=z<=5 and (x in (center-2,center+2) or y in (3,5) or z in (3,5))
    solids={p for p in CELLS_ORDER if solid(p)}
    off=128+4*CELLS;req=bytearray(b'BGI1'+u32(128,off+28,N,N,N,STEPS,BOUNCES,CELLS,1,0,WORK,*SKY))
    req+=bytes(112-len(req))+u32(128,off,0,0);assert len(req)==128
    for p in CELLS_ORDER:req+=u32(0x110033ff if p in solids else 0)
    req+=u32(*(256*x+128 for x in POINT),RADIUS*256,*ENERGY)
    assert len(req)==off+28
    def direct(p):
        d2=sum((x-y)**2 for x,y in zip(p,POINT));r2=RADIUS**2
        if d2>=r2:return (0,0,0)
        # Every nonzero-radius path lies entirely left of x6, so no cube
        # surface or tie can be touched, independent of a DDA implementation.
        assert p[0]<=5 and all(q[0]>=6 for q in solids)
        return tuple((e*(r2-d2)+r2//2)//r2 for e in ENERGY)
    def ray(p,d,prev):
        last=p
        for i in range(1,STEPS+1):
            q=tuple(x+i*y for x,y in zip(p,d))
            if not inside(q):return SKY
            if q in solids:
                incident=prev.get(last,(0,0,0))
                return tuple(clamp((c*16*16+127)//255+(min(c,239)*v+127)//255) for c,v in zip((255,51,0),incident))
            last=q
        return (0,0,0)
    field={}
    for _ in range(BOUNCES):
        nxt={}
        for p in CELLS_ORDER:
            if p in solids:nxt[p]=(0,0,0);continue
            lanes=[ray(p,d,field) for d in D];base=direct(p)
            nxt[p]=tuple(clamp(base[i]+(sum(v[i] for v in lanes)+3)//6) for i in range(3))
        field=nxt
    out=bytearray(b'BGR1'+u32(72,72+12*CELLS,N,N,N,CELLS,BOUNCES,WORK,0)+sha256(req).digest());assert len(out)==72
    for p in CELLS_ORDER:out+=u32(*field[p])
    return {'request_bytes':len(req),'result_bytes':len(out),'request_sha256':sha256(req).hexdigest(),'result_sha256':sha256(out).hexdigest(),'occupied':len(solids),'work':WORK,'probe_point':field[POINT]}
if __name__=='__main__':print(json.dumps({'initial':build(8),'moved':build(12)},sort_keys=True))
