#!/usr/bin/env python3
"""Independent exact synthetic CPT3 packet and scalar RGB oracle.
Scaled sample/premult equations retain the previously qualified independent
PixelScaledTextureReference.py model (public Git blob abf78c1d...). No engine imports.
"""
import struct,json,hashlib
W,H=16,12;S=0xffffffff
pixels=bytes.fromhex('ff0000ff00ff00000000ff80ffff0080000000ffff00ff00')
MASK=bytes(sum(((c>>y)&1)<<(4-x) for x,c in enumerate((127,73,73,73,54))) for y in range(7))
back=(0,0,W,H,16,32,48,255,S,S,0,0,S,0,0,0,0,0,0)
particle=(4,2,8,6,254,0,0,128,0,4,0,1,S,0,0,0,0,0,0)
image=(3,1,7,5,255,255,255,255,S,3,0,2,0,1,0,2,1,5,4)
glyph=struct.pack('<4I4B5I7sB',4,2,9,9,224,192,64,255,0,1,0,3,34,MASK,0)+bytes(16)
def rec(token):
    if token=='glyph':return glyph
    return struct.pack('<4i4B7I2i2I',*{'back':back,'particle':particle,'image':image}[token])
def sample(at,src,dst):
    if src==dst:return at*256
    return max(0,min((src-1)*256,((2*at+1)*src*128+dst//2)//dst-128))
def tex(x,y):return pixels[(y*3+x)*4:(y*3+x+1)*4]
def pack(order,frame):
    header=struct.pack('<4s9IqII',b'CPT3',W,H,4,1,1,1,1,4,64,frame,24,0)
    return header+b''.join(rec(t) for t in order)+struct.pack('<4I',3,2,0,24)+pixels
def rgb(order):
    out=bytearray(W*H*3);exact=interpolated=zero=0
    for token in order:
        if token=='glyph':
            for y,row in enumerate(MASK):
                for x in range(5):
                    if row&(1<<(4-x)):
                        at=((y+2)*W+x+4)*3;out[at:at+3]=bytes((224,192,64))
            continue
        x0,y0,x1,y1,r,g,b,a,slot,source,blend,kind,texture,sx,sy,fx,fy,fw,fh={'back':back,'particle':particle,'image':image}[token]
        for y in range(y0,y1):
            for x in range(x0,x1):
                at=(y*W+x)*3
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
for frame,order,hit,below in [(1,('back','glyph','image','particle'),3,1),(2,('back','particle','image','glyph'),1,3)]:
    p=pack(order,frame);im,counts=rgb(order)
    assert len(p)==352 and len(im)==576 and all(c>0 for c in counts)
    print(json.dumps(dict(frame=frame,hit=hit,below=below,packet_hex=p.hex(),packet_sha256=hashlib.sha256(p).hexdigest(),rgb_hex=im.hex(),rgb_sha256=hashlib.sha256(im).hexdigest(),sample_counts=counts),sort_keys=True))
