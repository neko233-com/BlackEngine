"""Independent struct-packed BGI1/BGR1 golden for a single synthetic grid.

No Wang solver/encoder imported. One center point and unshadowed sun, black
solid corner, one bounce. All clear point paths approach the center without
touching that corner. Direct radial energy computed from integer cell
distance. Python only maintainer oracle; runtime is entirely Wang.
"""
import struct,hashlib,json
def u32(*values):return struct.pack('<'+'I'*len(values),*values)
def digest(data):return hashlib.sha256(data).hexdigest()
def build():
    n=27;work=n*(6*2+7*2+1);offset=128+4*n
    req=bytearray(b'BGI1'+u32(128,offset+28,3,3,3,2,1,n,1,2,work,0,0,0,0,128,0))
    req+=struct.pack('<iii',256,0,0)+struct.pack('<ddd',1.0,0.0,0.0)+u32(0,128,offset,0,0)
    assert len(req)==128
    for z in range(3):
        for y in range(3):
            for x in range(3):req+=u32(0x01000000 if (x,y,z)==(0,0,0) else 0)
    req+=u32(384,384,384,512,256,0,0)
    assert len(req)==264
    out=bytearray(b'BGR1'+u32(72,72+12*n,3,3,3,n,1,work,0)+hashlib.sha256(req).digest())
    assert len(out)==72
    for z in range(3):
        for y in range(3):
            for x in range(3):
                if (x,y,z)==(0,0,0):out+=u32(0,0,0)
                else:
                    d2=(x-1)**2+(y-1)**2+(z-1)**2
                    out+=u32((256*(4-d2)+2)//4,128,0)
    return dict(request_bytes=len(req),request_sha256=digest(req),result_bytes=len(out),result_sha256=digest(out),work=work)
if __name__=='__main__':print(json.dumps(build(),sort_keys=True))
