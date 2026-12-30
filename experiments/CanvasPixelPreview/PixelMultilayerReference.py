#!/usr/bin/env python3
"""Independent small layer painter order and integer blend oracle."""
import hashlib,struct,json
S=4294967295
back=[(0,0,8,8,0,0,254,255,S,S,0),(0,0,4,4,254,0,0,128,0,3,0)]
front=[(2,2,6,6,0,255,0,255,S,S,0),(2,2,6,6,0,0,254,128,0,4,1)]
extra=[(4,4,8,8,255,0,255,255,S,S,0)]
def rgb(rows):
    out=bytearray(8*8*3)
    for x0,y0,x1,y1,r,g,b,a,slot,source,blend in rows:
        for y in range(y0,y1):
            for x in range(x0,x1):
                at=(y*8+x)*3
                for c,v in enumerate((r,g,b)):
                    out[at+c]=min(255,(out[at+c]*(255 if blend else 255-a)+v*a+127)//255)
    return bytes(out)
for case,rows,frame,hit in [('tie',back+front+extra,1,2),('sibling',back+extra+front,2,1),('sort',extra+front+back,3,0)]:
    packet=struct.pack('<4s7Iq',b'CMP1',8,8,5,2,3,5,32,frame)+b''.join(struct.pack('<4i4B3I',*r) for r in rows)
    image=rgb(rows)
    print(json.dumps(dict(case=case,frame=frame,hit=hit,packet_sha256=hashlib.sha256(packet).hexdigest(),packet_hex=packet.hex(),rgb_sha256=hashlib.sha256(image).hexdigest(),rgb_hex=image.hex()),sort_keys=True))
