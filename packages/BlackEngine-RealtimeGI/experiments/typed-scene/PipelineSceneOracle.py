#!/usr/bin/env python3
"""Independent exact certified unit-cube scene, one-bounce axis sky and 32×32 RGB.
No Wang or GPU execution. Every cell and RGB byte is derived from the simple
integer solid set, exact cardinal visibility and analytic perspective square.
"""
from hashlib import sha256
from itertools import product
from struct import pack
import json
N=16;CELLS=N**3;STEPS=16;WORK=CELLS*6*STEPS
ORDER=[(x,y,z) for z,y,x in product(range(N),repeat=3)]
D=((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1))
FRONT={(x,y,z):0x01204080 for x,y,z in product((3,4),repeat=3)}
REAR={(x,y,z):0x0100ff00 for x,y,z in product((3,4),(3,4),(1,2))}
SOLID={**FRONT,**REAR};assert len(SOLID)==16
u32=lambda *v:pack('<'+'I'*len(v),*v)
sha=lambda b:sha256(b).hexdigest()
def frame(sky):
    off=128+4*CELLS
    req=bytearray(b'BGI1'+u32(128,off,N,N,N,STEPS,1,CELLS,0,0,WORK,*sky));req+=bytes(112-len(req))+u32(128,off,0,0);assert len(req)==128
    for p in ORDER:req+=u32(SOLID.get(p,0))
    field={}
    for p in ORDER:
        if p in SOLID:field[p]=(0,0,0);continue
        open_lanes=0
        for d in D:
            for i in range(1,STEPS+1):
                q=tuple(x+i*y for x,y in zip(p,d))
                if not all(0<=x<N for x in q):open_lanes+=1;break
                if q in SOLID:break
        field[p]=tuple((open_lanes*c+3)//6 for c in sky)
    out=bytearray(b'BGR1'+u32(72,72+12*CELLS,N,N,N,CELLS,1,WORK,0)+sha256(req).digest());assert len(out)==72
    for p in ORDER:out+=u32(*field[p])
    front_q={field[(x,y,5)] for x,y in product((3,4),repeat=2)};assert len(front_q)==1;q=front_q.pop();assert q==tuple((5*c+3)//6 for c in sky)
    rgb=tuple(min(255,(a*b+128)//256) for a,b in zip((128,64,32),q))
    pixels=bytes(c for y in range(32) for x in range(32) for c in (rgb if 14<=x<18 and 14<=y<18 else (7,9,11)))
    return {'request_sha256':sha(req),'result_sha256':sha(out),'rgb_sha256':sha(pixels),'request_bytes':len(req),'result_bytes':len(out),'rgb_bytes':len(pixels),'occupied':len(SOLID),'work':WORK,'probe_q8':q,'rgb':rgb,'covered':16}
if __name__=='__main__':
    out={'red':frame((256,0,0)),'blue':frame((0,0,512))};assert out['red']['rgb']==(107,0,0) and out['blue']['rgb']==(0,0,53);print(json.dumps(out,sort_keys=True))
