#!/usr/bin/env python3
"""Independent exact one-to-one cropped RGBA8 mixed painter oracle."""
import struct,json,hashlib
S=4294967295
pixels=bytes.fromhex('ff0000ff00ff00ff0000ff80ffffff00' '000000ff80ff0080ff00ffff00ffffff' 'ff800000102030ff80402080abcdef00')
assert len(pixels)==48
back=(0,0,8,8,0,0,254,255,S,S,0,0,S,0,0)
particle=(0,0,4,4,254,0,0,128,0,2,0,1,S,0,0)
image=(0,2,3,5,255,255,255,255,S,1,0,2,0,1,0)
def pack(rows,frame):
    header=struct.pack('<4s8IqI',b'CPT1',8,8,3,1,1,1,3,48,frame,48)
    records=b''.join(struct.pack('<4i4B7I',*r) for r in rows)
    return header+records+struct.pack('<4I',4,3,0,48)+pixels
def rgb(rows):
    out=bytearray(192)
    for x0,y0,x1,y1,r,g,b,a,slot,source,blend,kind,texture,sx,sy in rows:
        for y in range(y0,y1):
            for x in range(x0,x1):
                if kind==2:
                    k=((y-y0+sy)*4+x-x0+sx)*4
                    r,g,b,a=pixels[k:k+4]
                at=(y*8+x)*3
                for c,v in enumerate((r,g,b)):
                    out[at+c]=min(255,(out[at+c]*(255 if blend else 255-a)+v*a+(0 if kind==2 else 127))//255)
    return bytes(out)
for case,rows,frame,hit in [('image-top',[back,particle,image],1,1),('back-top',[image,back,particle],2,0)]:
    p=pack(rows,frame);im=rgb(rows)
    print(json.dumps(dict(case=case,frame=frame,hit=hit,packet_hex=p.hex(),packet_sha256=hashlib.sha256(p).hexdigest(),rgb_hex=im.hex(),rgb_sha256=hashlib.sha256(im).hexdigest()),sort_keys=True))
