"""Independent exact rational grid-plane intersections for synthetic direct GI.

The Wang implementation uses integer cross-products and tied-axis subsets.
This oracle instead enumerates plane intersection fractions and all cells
which touch each exact crossing point. No Wang source is imported.
"""
from fractions import Fraction
from itertools import product
import hashlib,json
DIMS=(5,5,3); SCALE=256

def inside(cell):
    return all(0<=v<n for v,n in zip(cell,DIMS))

def visible(cell, vector, blocks, steps, endpoint=None):
    start=tuple(SCALE*x+SCALE//2 for x in cell)
    target=tuple(x//SCALE for x in endpoint) if endpoint is not None else None
    if target==cell:return True
    times=set()
    for o,d,n in zip(start,vector,DIMS):
        if d:
            for j in range(n+1):
                t=Fraction(j*SCALE-o,d)
                if t>0 and (endpoint is None or t<=1):times.add(t)
    for t in sorted(times)[:steps]:
        crossing=tuple(Fraction(o)+t*d for o,d in zip(start,vector))
        touched=[]
        for c in crossing:
            a=c//SCALE
            touched.append((a-1,a) if c==a*SCALE else (a,))
        if any(p in blocks for p in product(*touched)):return False
        if endpoint is not None and t==1:return True
        forward=tuple((c//SCALE)-int(c%SCALE==0 and d<0) for c,d in zip(crossing,vector))
        if not inside(forward):return endpoint is None
        if forward==target:return True
    return False

def render(blocks, point=True):
    color=[]
    endpoint=(896,896,384); radius=1024; energy=512
    for z,x in product(range(3),range(5)):
        p=(x,1,z);rgb=[0,0,0]
        if p not in blocks:
            if point:
                start=tuple(SCALE*v+SCALE//2 for v in p)
                delta=tuple(a-b for a,b in zip(endpoint,start))
                r2=radius*radius;d2=sum(n*n for n in delta)
                if d2<r2 and visible(p,delta,blocks,8,endpoint):
                    rgb[0]=(energy*(r2-d2)+r2//2)//r2
            else:
                if visible(p,(181,181,0),blocks,8):rgb[2]=256
        color.extend([min(255,(q*255+128)//256) for q in rgb]+[255])
    return hashlib.sha256(bytes(color)).hexdigest()

if __name__=='__main__':
    solid={(2,1,1)}
    assert visible((1,1,1),(512,512,0),set(),8,(896,896,384))
    assert not visible((1,1,1),(512,512,0),solid,8,(896,896,384))
    assert not visible((1,1,1),(181,181,0),set(),1)
    result={'point-open':render(set()),'point-blocked':render(solid),'sun-blocked':render(solid,False)}
    print(json.dumps(result,sort_keys=True))
