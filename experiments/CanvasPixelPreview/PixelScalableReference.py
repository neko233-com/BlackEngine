#!/usr/bin/env python3
"""Independent integer rectangle/slot/layer oracle; no engine source."""
import hashlib,json,struct
S=4294967295
def solid(x,y,xx,yy,r,g,b):
    return (x,y,xx,yy,r,g,b,255,S,S,0)
def particles(ox,oy,clip,source,blend,color):
    rows=[]
    # Pool64 pushes slots 63..1; painter scans ascending stable slot.
    for slot in range(1,64):
        i=63-slot
        x=ox+2+(i%9)*5-2; y=oy+2+(i//9)*5-2
        x1=x+4;y1=y+4
        x=max(x,clip[0]);y=max(y,clip[1]);x1=min(x1,clip[2]);y1=min(y1,clip[3])
        assert x<x1 and y<y1
        rows.append((x,y,x1,y1,*color,128,slot,source,blend))
    return rows
def packet(w,h,rows,frame,particles,ordinary,runs):
    assert len(rows)==particles+ordinary
    return struct.pack('<4s7Iq',b'CMP1',w,h,len(rows),particles,ordinary,runs,32,frame)+b''.join(struct.pack('<4i4B3I',*v) for v in rows)
def rgb(w,h,rows):
    out=bytearray(w*h*3)
    for x,y,x1,y1,r,g,b,a,slot,source,blend in rows:
        for yy in range(y,y1):
            for xx in range(x,x1):
                at=(yy*w+xx)*3
                for j,v in enumerate((r,g,b)):
                    out[at+j]=min(255,(out[at+j]*(255 if blend else 255-a)+v*a+127)//255)
    return bytes(out)
def digest(b):return hashlib.sha256(b).hexdigest()
back=[solid(0,0,128,64,0,0,254)]+particles(0,0,(0,0,128,64),2,0,(254,0,0))
front=[solid(32,0,128,64,0,255,0)]+particles(32,0,(32,0,128,64),3,1,(0,0,254))
for n,rows,frame,hit in [('front',back+front,1,1),('back',front+back,2,0)]:
    b=packet(128,64,rows,frame,126,2,4);image=rgb(128,64,rows)
    print(json.dumps(dict(case=n,bytes=len(b),rgb_bytes=len(image),packet_sha256=digest(b),rgb_sha256=digest(image),hit=hit)))
# Virtual 1920x1080 packet. No image allocation or rendering.
rows=[solid(1918,1078,1920,1080,0,255,0),(1918,1078,1920,1080,254,0,0,128,0,1,0)]
b=packet(1920,1080,rows,1,1,1,2)
print(json.dumps(dict(case='virtual',bytes=len(b),packet_sha256=digest(b),packet_hex=b.hex())))
