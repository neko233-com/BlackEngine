#!/usr/bin/env python3
"""Independent tiny integer tuple-grid oracle for the admitted constant boundary cohort."""
from itertools import product
import hashlib,json
DIRECTIONS=((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1))
BLACK=(0,0,0); SKY=(256,128,0); RED=(256,0,0)
def solve(n,edges,walls,steps):
    result={}
    for p in product(range(n), repeat=3):
        lane=[]
        for axis,delta in enumerate(DIRECTIONS):
            hit=BLACK
            for t in range(1,steps+1):
                q=tuple(a+b*t for a,b in zip(p,delta))
                if any(i<0 or i>=n for i in q):
                    hit=edges[axis];break
                if q in walls:break
            lane.append(hit)
        result[p]=BLACK if p in walls else tuple((sum(v[c] for v in lane)+3)//6 for c in range(3))
    return result
coarse=solve(3,[SKY]*6,set(),4);assert set(coarse.values())=={SKY}
for u,v in product(range(4),repeat=2):assert coarse[(2,u//2+1,v//2+1)]==SKY
left=solve(4,[SKY]*6,set(),4);right=solve(4,[SKY]*6,set(),4)
assert set(left.values())==set(right.values())=={SKY}
assert all(left[(3,y,z)]==right[(0,y,z)] for y,z in product(range(4),repeat=2))
dark=solve(3,[BLACK]+[SKY]*5,set(),3);assert dark[(1,1,1)]==(213,107,0)
unblocked=solve(3,[RED]+[BLACK]*5,set(),3);assert unblocked[(1,1,1)]==(43,0,0)
blocked=solve(3,[RED]+[BLACK]*5,{(2,1,1)},3);assert blocked[(1,1,1)]==BLACK
assert [-3//2,-1//2,3//2]==[-2,-1,1]
print(json.dumps({'format':'blackengine-gi-boundary-reference/1','coarse_cells':27,'fine_cells_each':64,'seam_cells':16,'shared_q8':SKY,'dark_center':dark[(1,1,1)],'red_center':unblocked[(1,1,1)],'occluded_center':blocked[(1,1,1)]},sort_keys=True))
