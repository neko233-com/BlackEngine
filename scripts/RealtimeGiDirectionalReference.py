#!/usr/bin/env python3
"""Independent tuple-grid scalar oracle, no product imports or native runtime."""
from itertools import product
import json
N=5;DIRECTIONS=((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1))
CELLS=list(product(range(N),repeat=3));EMITTER=(4,2,2)
def lane(p,axis,prior,wall):
 last=p
 for step in range(1,6):
  q=tuple(a+b*step for a,b in zip(p,DIRECTIONS[axis]))
  if any(not 0<=i<N for i in q):return 0
  if q in wall:return 0
  if q==EMITTER:return 1024+(239*prior.get(last,0)+127)//255
  last=q
 return 0
def pass_field(prior,wall):
 return {p:0 if p==EMITTER or p in wall else (sum(lane(p,a,prior,wall) for a in range(6))+3)//6 for p in CELLS}
p1=pass_field({},set());p2=pass_field(p1,set());assert p1[(3,2,2)]==171 and p2[(2,2,2)]==197
assert lane((2,2,2),0,p1,set())==1184
# Fine +X face: outside x is 4; adjacent y=2..4 and 5..7 share
# the same coarse cell y=2 at the adjoining face seam.
def face(y0,prior,wall):
 return [lane((4//2,(y0+u)//2,(3+v)//2),0,prior,wall) for v,u in product(range(3),repeat=2)]
a=face(2,p1,set());b=face(5,p1,set());assert [a[2+3*z] for z in range(3)]==[b[3*z] for z in range(3)]==[0,1184,1184]
assert [a[2+3*z]//6 for z in range(3)]==[0,197,197]
assert face(2,{}, {(3,2,2)})==[0]*9
print(json.dumps({'format':'blackengine-gi-directional-reference/1','coarse_cells':125,'coarse_average_q8':197,'prior_hit_side_q8':171,'actual_direction_q8':1184,'face_a':a,'face_b':b,'seam':[0,1184,1184],'wall_face':[0]*9},sort_keys=True))
