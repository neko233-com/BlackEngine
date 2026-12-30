#!/usr/bin/env python3
"""Independent exact piecewise occupancy seam controls (axis-aligned rays)."""
import json
from fractions import Fraction as F
coarse={(4,4,4),(12,4,4)};fine={(7,0,0)}
def occ(x,y,z,old=True):
    if all(8<=v<24 for v in (x,y,z)):return (x-8,y-8,z-8) in fine
    return (x//2,y//2,z//2) in (coarse if old else {(4,4,4)})
def ray(x,y,z,end,budget,old=True):
    a=F(2*x+1,2);b=F(end,256);lo,hi=sorted((a,b)); crossings=sum(lo<c<=hi for c in range(33))
    if crossings>budget:return False
    return not any(occ(i,y,z,old) and lo<=i+1 and hi>=i for i in range(32))
r={'coarse_overridden':ray(8,8,8,3712,8),'fine_wall':ray(8,8,8,4736,12),'coarse_seam_wall':ray(23,8,8,7040,8),'adjacent_air':ray(23,10,8,7040,8),'budget':ray(23,10,8,7040,2),'after_coarse_remove':ray(23,8,8,7040,8,False)}
assert list(r.values())==[True,False,False,True,False,True];print(json.dumps(r,sort_keys=True))
