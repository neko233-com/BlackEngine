#!/usr/bin/env python3
"""Independent two-move 64-prop BGI1 bytes; own synthetic normalized grid."""
import hashlib,json
from IndexedCrowdReference import N,CELLS,WORK,u32,material
from itertools import product
cells={}
for tile in range(8):
    tx,ty,tz=tile%2,(tile//2)%2,tile//4
    for j in range(8):
        eid=tile*8+j+1
        p=(8*tx+2+3*(j%2),8*ty+2+3*((j//2)%2),8*tz+2+3*(j//4))
        if eid==1:p=(11,3,3)
        if eid==9:p=(3,3,3)
        assert p not in cells;cells[p]=material(0x204060+eid)
out=bytearray(b'BGI1'+u32(128,128+4*CELLS,N,N,N,1,1,CELLS,0,0,WORK,0,0,0));out+=bytes(112-len(out))+u32(128,128+4*CELLS,0,0)
for z,y,x in product(range(N),repeat=3):out+=u32(cells.get((x,y,z),0))
assert len(out)==16512 and len(cells)==64
print(json.dumps({'bgi_bytes':len(out),'bgi_sha256':hashlib.sha256(out).hexdigest(),'cells':len(cells),'batch_tiles':2,'sequential_tiles':4,'batch_refs':192,'sequential_refs':384,'batch_samples':576,'sequential_samples':1152},sort_keys=True))
