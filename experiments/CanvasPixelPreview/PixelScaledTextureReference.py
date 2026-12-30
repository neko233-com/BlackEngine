#!/usr/bin/env python3
"""Independent exact scaled/clipped image Q8 center and premultiplied oracle."""
import struct,json,hashlib
S=4294967295
pixels=bytes.fromhex('ff0000ff00ff00000000ff80' 'ffff0080000000ffff00ff00')
assert len(pixels)==24
back=(0,0,8,8,0,0,254,255,S,S,0,0,S,0,0,0,0,0,0)
particle=(0,0,4,4,254,0,0,128,0,2,0,1,S,0,0,0,0,0,0)
image=(0,1,4,5,255,255,255,255,S,1,0,2,0,1,0,-1,1,5,4)
def sample(at,src,dst):
    if src==dst:return at*256
    return max(0,min((src-1)*256,((2*at+1)*src*128+dst//2)//dst-128))
def pack(rows,frame):
    header=struct.pack('<4s8IqI',b'CPT2',8,8,3,1,1,1,3,64,frame,24)
    records=b''.join(struct.pack('<4i4B7I2i2I',*r) for r in rows)
    return header+records+struct.pack('<4I',3,2,0,24)+pixels
def tex(x,y):return pixels[(y*3+x)*4:(y*3+x+1)*4]
def rgb(rows):
    out=bytearray(192);exact=interpolated=zero=0
    for x0,y0,x1,y1,r,g,b,a,slot,source,blend,kind,texture,sx,sy,fx,fy,fw,fh in rows:
        for y in range(y0,y1):
            for x in range(x0,x1):
                at=(y*8+x)*3
                if kind!=2:
                    for c,v in enumerate((r,g,b)):out[at+c]=min(255,(out[at+c]*(255 if blend else 255-a)+v*a+127)//255)
                    continue
                u=sample(x-fx,3,fw);v=sample(y-fy,2,fh);ix,dx=divmod(u,256);iy,dy=divmod(v,256)
                if dx==0 and dy==0:
                    exact+=1;t=tex(ix,iy);a=t[3]
                    if not a:zero+=1;continue
                    for c in range(3):out[at+c]=(t[c]*a+out[at+c]*(255-a))//255
                else:
                    interpolated+=1
                    taps=[tex(ix,iy),tex(min(ix+1,2),iy),tex(ix,min(iy+1,1)),tex(min(ix+1,2),min(iy+1,1))]
                    weights=[(256-dx)*(256-dy),dx*(256-dy),(256-dx)*dy,dx*dy]
                    aw=[w*t[3] for w,t in zip(weights,taps)];a=sum(aw)
                    if not a:zero+=1;continue
                    for c in range(3):out[at+c]=(sum(w*t[c] for w,t in zip(aw,taps))+(16711680-a)*out[at+c]+8355840)//16711680
    return bytes(out),(exact,interpolated,zero)
for case,rows,frame,hit in [('image-top',[back,particle,image],1,1),('back-top',[image,back,particle],2,0)]:
    p=pack(rows,frame);im,counts=rgb(rows)
    assert counts[0]>0 and counts[1]>0 and counts[2]>0
    print(json.dumps(dict(case=case,frame=frame,hit=hit,packet_hex=p.hex(),packet_sha256=hashlib.sha256(p).hexdigest(),rgb_hex=im.hex(),rgb_sha256=hashlib.sha256(im).hexdigest(),sample_counts=counts),sort_keys=True))
