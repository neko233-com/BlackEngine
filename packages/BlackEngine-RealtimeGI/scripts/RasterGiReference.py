#!/usr/bin/env python3
"""Independent integer reference for the tiny 8×8 raster fixture.
No engine code, renderer, or GPU is executed; all 64 RGB pixels are predicted.
"""
import hashlib,json

def shade(base,energy,distance2,radius2):
    q=[(e*(radius2-distance2)+radius2//2)//radius2 if distance2<radius2 else 0 for e in energy]
    return tuple(min(255,(c*k+128)//256) for c,k in zip(base,q))

def image(rgb):
    # Triangle (1,1), (1,6), (6,1); integer 2× pixel centers.
    pts=[(x,y) for y in range(8) for x in range(8) if 2*x+1>=2 and 2*y+1>=2 and 2*x+2*y+2<=14]
    assert len(pts)==15
    return bytes(c for y in range(8) for x in range(8) for c in (rgb if (x,y) in pts else (7,9,11)))

cases={'red':shade((128,64,32),(256,0,0),0,4), 'moved_blue':shade((128,64,32),(0,0,512),1,4), 'texture_green':shade((0,255,0),(0,128,0),0,4),'occupied_or_outside':(0,0,0)}
assert cases=={'red':(128,0,0),'moved_blue':(0,0,48),'texture_green':(0,128,0),'occupied_or_outside':(0,0,0)}
print(json.dumps({'coverage':15,'rgb':{name:{'rgb':value,'sha256':hashlib.sha256(image(value)).hexdigest()} for name,value in cases.items()}},sort_keys=True))
