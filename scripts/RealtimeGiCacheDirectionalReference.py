#!/usr/bin/env python3
"""Independent small exact integer reference for material tile relocation and directional ray."""
import json
from itertools import product
N=16;DIRECTIONS=((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1))
def lane(p,axis,emit,prior):
 last=p
 for step in range(1,6):
  q=tuple(a+b*step for a,b in zip(p,DIRECTIONS[axis]))
  if any(not 0<=i<N for i in q):return 0
  if q in emit:return 1024+(239*prior(last)+127)//255
  last=q
 return 0
def eval_face(tile_x,tiles,fine_x):
 emit={(8*(x-tile_x)+4,2,2) for x in tiles}
 def prior(p):return (sum(lane(p,a,emit,lambda _:0) for a in range(6))+3)//6 if p not in emit else 0
 samples=[]
 for v,u in product(range(3),repeat=2):
  local=((fine_x+3)//2-8*tile_x,(2+u)//2,(3+v)//2)
  if any(not 0<=i<N for i in local):return None
  samples.append(lane(local,0,emit,prior))
 return samples
initial=eval_face(0,{0,1},1);moved=eval_face(1,{1},17);dirty=eval_face(1,set(),17)
assert initial==moved==[0,0,0,0,0,1184,0,0,1184] and dirty==[0]*9
assert eval_face(1,{1},1) is None
print(json.dumps({'format':'blackengine-gi-cache-directional-reference/1','coarse_cells':N**3,'initial_tile_x':0,'shifted_tile_x':1,'retained_tiles':4,'entering_tiles':4,'initial_directional_face':initial,'shifted_directional_face':moved,'dirty_face':dirty,'old_fine_anchor_after_shift':'outside','ray_work':N**3*6*5*2,'face_work':3*3*5},sort_keys=True))
