#!/usr/bin/env python3
"""Independent tiny ordered solid/particle RGB and CMP1 wire reference."""
import struct,hashlib,json
S=4294967295
back=(0,0,8,8,0,0,254,255,S,S,0)
front=(2,2,6,6,0,255,0,255,S,S,0)
red=(0,0,4,4,254,0,0,128,0,2,0)
blue=(2,2,6,6,0,0,254,128,0,3,1)
sparse=(0,0,4,4,254,0,0,128,63,2,0)
moved=(0,0,3,4,254,0,0,128,63,2,0)
def pack(records,frame):
    particles=sum(r[8]!=S for r in records)
    runs=0;prior=None
    for r in records:
        key=None if r[8]==S else (r[9],r[10])
        if key is None or key!=prior:runs+=1
        prior=key
    return struct.pack("<4s7Iq",b"CMP1",8,8,len(records),particles,len(records)-particles,runs,32,frame)+b"".join(struct.pack("<4i4B3I",*r) for r in records)
def rgb(records):
    out=bytearray(8*8*3)
    for x0,y0,x1,y1,r,g,b,a,slot,source,blend in records:
        keep=255 if blend else 255-a
        for y in range(y0,y1):
            for x in range(x0,x1):
                at=(y*8+x)*3
                for c,v in enumerate((r,g,b)):out[at+c]=min(255,(out[at+c]*keep+v*a+127)//255)
    return bytes(out)
cases=[("mixed-front",[back,red,front,blue],1,1,2,2),("mixed-back",[front,blue,back,red],2,0,2,2),("sparse-front",[back,sparse,front],1,1,96,1),("sparse-moved-back",[front,back,moved],2,0,96,1)]
def expected():
    for name,records,frame,hit,scans,emitted in cases:
        packet=pack(records,frame);image=rgb(records)
        yield dict(case=name,frame=frame,hit=hit,scans=scans,emitted=emitted,plan_hex=packet.hex(),rgb_hex=image.hex(),plan_sha256=hashlib.sha256(packet).hexdigest(),rgb_sha256=hashlib.sha256(image).hexdigest())
if __name__=="__main__":
    for row in expected():print(json.dumps(row,sort_keys=True))
