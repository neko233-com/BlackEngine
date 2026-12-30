#!/usr/bin/env python3
"""Independent closed slab intersection and distinct plane crossing oracle."""
from fractions import Fraction as F
from itertools import product
import json

def visible(start,end,solids,budget):
    a=tuple(F(2*x+1,2) for x in start); b=tuple(F(x,256) for x in end); d=tuple(y-x for x,y in zip(a,b))
    times=set()
    for x,y,delta in zip(a,b,d):
        if not delta:continue
        for p in range(-1,7):
            t=(p-x)/delta
            if 0<t<=1:times.add(t)
    if len(times)>budget:return False
    for cell in solids:
        lo,hi=F(0),F(1)
        for x,delta,c in zip(a,d,cell):
            if not delta:
                if not c<=x<=c+1:lo,hi=F(1),F(0);break
            else:
                u=(c-x)/delta;v=(c+1-x)/delta;lo=max(lo,min(u,v));hi=min(hi,max(u,v))
        if lo<=hi:return False
    return True
r={'negative_face_block':visible((2,2,2),(512,640,640),[(1,2,2)],1),'negative_face_clear':visible((2,2,2),(512,640,640),[],1),'negative_corner_block':visible((2,2,2),(512,512,512),[(1,1,2)],1),'negative_corner_clear':visible((2,2,2),(512,512,512),[],1),'last_step_exhausted':visible((3,2,2),(256,640,640),[],2),'last_step_clear':visible((3,2,2),(256,640,640),[],3),'last_step_block':visible((3,2,2),(256,640,640),[(0,2,2)],3),'direct_clear_red_q8':(1024*(4*256*256-128*128)+(4*256*256)//2)//(4*256*256),'direct_block_red_q8':0}
assert list(r.values())==[False,True,False,True,False,True,False,960,0]
print(json.dumps(r,sort_keys=True))
