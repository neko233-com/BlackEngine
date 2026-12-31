#!/usr/bin/env python3
"""Independent exact tiny nested clip/painter CMP1 and full RGB reference."""
import hashlib,json
from PixelAdmissionReference import pack,rgb
S=4294967295
def solid(x,y,r,b,color):
    return (x,y,r,b,(color>>16)&255,(color>>8)&255,color&255,255,S,S,0)
def rows():
    back=solid(0,0,8,8,0x0000fe)
    sibling=solid(5,4,7,6,0xffff00)
    front=solid(6,0,8,2,0x00ffff)
    bottom=solid(0,6,2,8,0xff00ff)
    # Explicit closed parent/child rectangles and half-open intersections.
    for frame,red,green,hits in [
        (1,solid(1,1,4,4,0xfe0000),solid(2,2,4,4,0x00ff00),[4,0,5]),
        (2,solid(4,3,7,6,0xfe0000),solid(5,4,7,6,0x00ff00),[0,3,5])]:
        r=[back,red,green,sibling,front,bottom]
        packet=pack(r,frame);image=rgb(r)
        yield dict(frame=frame,hits=hits,packet_bytes=len(packet),rgb_bytes=len(image),packet_sha256=hashlib.sha256(packet).hexdigest(),rgb_sha256=hashlib.sha256(image).hexdigest(),packet_hex=packet.hex(),rgb_hex=image.hex())
if __name__=="__main__":
    for row in rows():print(json.dumps(row,sort_keys=True))
