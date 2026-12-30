#!/usr/bin/env python3
"""Independent rational scalar direct-point probe expectations."""
from fractions import Fraction as F
import json

def sample(e,d,r,clear=True):
    remaining=r*r-d*d
    if not clear or remaining<=0:return 0
    q=F(e*remaining,r*r);return q.numerator//q.denominator+(2*(q.numerator%q.denominator)>=q.denominator)
values={'fine_override':[sample(x,1536,2048) for x in (1024,512,256)],'coarse_seam_block':[sample(x,1024,2048,False) for x in (256,512,1024)],'adjacent_air':[sample(x,1024,2048) for x in (256,512,1024)],'exact_radius':sample(256,1024,1024),'direct_grid':[sample(x,128,512) for x in (1024,512,256)],'max_radius':sample(1048320,256,65536),'min_radius_same_centre':sample(1048320,0,1)}
assert values=={'fine_override':[448,224,112],'coarse_seam_block':[0,0,0],'adjacent_air':[192,384,768],'exact_radius':0,'direct_grid':[960,480,240],'max_radius':1048304,'min_radius_same_centre':1048320}
print(json.dumps(values,sort_keys=True))
