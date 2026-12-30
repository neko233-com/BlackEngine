#!/usr/bin/env python3
"""Independent integer projection/coverage and Q8 RGB oracle for own test scenes.
No engine or GPU is executed. Cube front face is distance4, unit width and
90° vertical FOV in a 32×32 camera; rear unit cube is fully inside silhouette.
The near-triangle is clipped at forward distance1, forming a trapezoid with
exact projected rational edges. All pixel centers are checked independently.
"""
import hashlib,json

def digest(b):return hashlib.sha256(bytes(b)).hexdigest()
def cube(rgb):
    return bytes(c for y in range(32) for x in range(32) for c in (rgb if 14<=x<18 and 14<=y<18 else (7,9,11)))
def light(channel,sky):
    # One occupied inward lane, five escaping sky lanes, bounce1.
    q=(5*sky+3)//6
    return min(255,(channel*q+128)//256)

def near(x,y):
    xx,yy=2*x+1,2*y+1
    return yy>=32 and 3*yy<=160 and 4*xx+yy>=96 and 4*xx-yy<=160

rgb={'red':(light(128,256),0,0),'blue':(0,0,light(32,512)),'dark':(0,0,0)}
assert rgb=={'red':(107,0,0),'blue':(0,0,53),'dark':(0,0,0)}
mask=[int(near(x,y)) for y in range(32) for x in range(32)]
assert sum(mask)==206
print(json.dumps({'cube':{name:{'rgb':value,'rgb_sha256':digest(cube(value))} for name,value in rgb.items()},'cube_coverage':16,'near_coverage':sum(mask),'near_mask_sha256':digest(mask)},sort_keys=True))
