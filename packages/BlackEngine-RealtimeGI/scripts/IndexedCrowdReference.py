#!/usr/bin/env python3
"""Independent 64 half-cell cube occupancy and bounded CSR work reference.
Each certified cube's half-cell triangle endpoints stay inside one cell;
all 12 faces' triangles touch its unique cell. Exactly eight cubes per tile.
One cube moves from tile0 to a vacant cell in tile1. No engine/GPU execution.
"""
import hashlib,json,struct
from itertools import product
N=16;CELLS=N**3;WORK=CELLS*6
u32=lambda *v:struct.pack('<'+'I'*len(v),*v)
def material(color):return 0x01000000+((color&255)<<16)+(color&0xff00)+(color>>16)
def packet(moved):
    cells={}
    for tile in range(8):
        tx,ty,tz=tile%2,(tile//2)%2,tile//4
        for j in range(8):
            eid=tile*8+j+1
            p=(8*tx+2+3*(j%2),8*ty+2+3*((j//2)%2),8*tz+2+3*(j//4))
            if moved and eid==1:p=(11,3,3)
            assert p not in cells;cells[p]=material(0x204060+eid)
    out=bytearray(b'BGI1'+u32(128,128+4*CELLS,N,N,N,1,1,CELLS,0,0,WORK,0,0,0));out+=bytes(112-len(out))+u32(128,128+4*CELLS,0,0);assert len(out)==128
    for z,y,x in product(range(N),repeat=3):out+=u32(cells.get((x,y,z),0))
    return hashlib.sha256(out).hexdigest()
if __name__=='__main__':
    print(json.dumps({'entities':64,'cells':64,'full':{'tiles':8,'triangle_refs':768,'sample_bound':2304},'dirty':{'tiles':2,'triangle_refs':192,'sample_bound':576},'initial_bgi_sha256':packet(False),'moved_bgi_sha256':packet(True)},sort_keys=True))
