#!/usr/bin/env python3
"""Independent bounded two-level CPU ray fixture; no Wang or GPU dependency."""
from itertools import product
import hashlib,json
N=16
D=((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1))
def lane(p,axis,emit,prior):
    last=p
    for step in range(1,6):
        q=tuple(a+b*step for a,b in zip(p,D[axis]))
        if any(not 0<=i<N for i in q):return 0
        if q in emit:return 1024+(239*prior(last)+127)//255
        last=q
    return 0
def raster(coarse_tile_x, fine_tile_x, emit_tiles, y):
    emit={(8*(x-coarse_tile_x)+4,2,2) for x in emit_tiles}
    def prior(p):return (sum(lane(p,a,emit,lambda _:0) for a in range(6))+3)//6 if p not in emit else 0
    raw=bytearray()
    for z,x in product(range(N),repeat=2):
        q=0
        if x==N-1:
            coarse=((8*fine_tile_x+N)//2-8*coarse_tile_x,y//2,z//2)
            assert all(0<=i<N for i in coarse) and coarse not in emit
            q=(lane(coarse,0,emit,prior)+3)//6
        # Explicit true exterior -Y, with Q8 green=256, one fine step.
        g=43 if y==0 else 0
        raw.extend((min(255,(q*255+128)//256),min(255,(g*255+128)//256),0,255))
    return bytes(raw)
a=raster(0,-2,{0,1},4);b=raster(1,0,{1},4);c=raster(1,0,set(),4);sky=raster(1,0,set(),0)
assert a==b and a[4*(4*N+15)]==196 and a[4*(5*N+15)]==196 and sum(a[::4])==392
assert sum(c[::4])==0 and all(sky[i]==43 for i in range(1,len(sky),4))
print(json.dumps({'initial_sha256':hashlib.sha256(a).hexdigest(),'moved_sha256':hashlib.sha256(b).hexdigest(),'dirty_sha256':hashlib.sha256(c).hexdigest(),'sky_sha256':hashlib.sha256(sky).hexdigest(),'fine_cells':N**3,'ray_work':N**3*6+N*N*5,'red_boundary_pixel':196,'green_exterior_pixel':43},sort_keys=True))
