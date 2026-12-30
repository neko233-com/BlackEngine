#!/usr/bin/env python3
"""Independent exact full BGI1/BGR1 point-only black solid oracle.
Closed rational segment/slab intersection and distinct crossed-plane times,
not the incremental supercover implementation. Includes old tie controls.
Developer-only; no runtime Python or arbitrary scene input.
"""
import hashlib,json,struct,sys
from fractions import Fraction as F
from itertools import product
H=lambda b:hashlib.sha256(b).hexdigest()
u32=lambda *v:struct.pack('<'+'I'*len(v),*v)
def visible(start,end,solids,budget,n):
    a=tuple(F(2*x+1,2) for x in start);b=tuple(F(x,256) for x in end);d=tuple(y-x for x,y in zip(a,b));times=set()
    for x,delta in zip(a,d):
        if delta:
            for plane in range(0,n+1):
                t=(plane-x)/delta
                if 0<t<=1:times.add(t)
    if len(times)>budget:return False
    for cell in solids:
        lo,hi=F(0),F(1)
        for start,delta,c in zip(a,d,cell):
            if not delta:
                if not c<=start<=c+1:lo,hi=F(1),F(0);break
            else:
                u=(c-start)/delta;v=(c+1-start)/delta;lo=max(lo,min(u,v));hi=min(hi,max(u,v))
        if lo<=hi:return False
    return True
def make(name,n,endpoint,radius,energy,solids,steps,probe):
    cells=n**3;offset=128+4*cells;total=offset+28;work=cells*13*steps
    req=bytearray(b'BGI1'+u32(128,total,n,n,n,steps,1,cells,1,0,work,0,0,0));req+=bytes(112-len(req))+u32(128,offset,0,0)
    for z,y,x in product(range(n),repeat=3):req+=u32(0x01000000 if (x,y,z) in solids else 0)
    req+=u32(*endpoint,radius,energy,0,0);assert len(req)==total
    res=bytearray(b'BGR1'+u32(72,72+12*cells,n,n,n,cells,1,work,0)+hashlib.sha256(req).digest());sample=None
    for z,y,x in product(range(n),repeat=3):
        p=(x,y,z);dist2=sum((q-(c*256+128))**2 for q,c in zip(endpoint,p));r2=radius*radius;red=0
        if p not in solids and dist2<r2 and visible(p,endpoint,solids,steps,n):red=(energy*(r2-dist2)+r2//2)//r2
        if p==probe:sample=red
        res+=u32(red,0,0)
    assert sample is not None and len(res)==72+12*cells
    return dict(name=name,request_sha256=H(req),result_sha256=H(res),cells=cells,bounces=1,work=work,probe=probe,probe_red_q8=sample),bytes(req),bytes(res)
CASES=[('tie-boundary',3,(512,256,384),512,256,[],4,(1,1,1)),('tie-blocked',3,(512,256,384),512,256,[(1,0,1)],4,(1,1,1)),('negative-face-open',5,(512,640,640),512,1024,[],1,(2,2,2)),('negative-face-blocked',5,(512,640,640),512,1024,[(1,2,2)],1,(2,2,2)),('negative-corner-open',5,(512,512,512),512,1024,[],1,(2,2,2)),('negative-corner-blocked',5,(512,512,512),512,1024,[(1,1,2)],1,(2,2,2)),('last-step-exhausted',5,(256,640,640),1024,1024,[],2,(3,2,2)),('last-step-open',5,(256,640,640),1024,1024,[],3,(3,2,2))]
rows=[make(*c) for c in CASES];assert [r[0]['probe_red_q8'] for r in rows[2:]]==[960,0,832,0,0,624]
if len(sys.argv)==2:
    found={}
    for line in open(sys.argv[1],encoding='utf-8'):
        name,a,b=line.strip().split(':');assert name not in found;found[name]=(bytes.fromhex(a),bytes.fromhex(b))
    for row,q,r in rows:assert found[row['name']]==(q,r),row['name']
else:assert len(sys.argv)==1
print(json.dumps([r[0] for r in rows],sort_keys=True,indent=2))
